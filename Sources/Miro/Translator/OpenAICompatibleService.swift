import Foundation

final class OpenAICompatibleService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        return URLSession(configuration: config)
    }()

    func streamTranslate(
        text: String,
        source: TargetLanguage = .auto,
        target: TargetLanguage,
        config: CustomModelConfig,
        onDelta: @escaping @MainActor (String, [DictionaryEntry]) -> Void
    ) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.emptyInput }

        let endpoint = try resolveChatCompletionsURL(from: config.baseURL)
        let isLocalhost = endpoint.host == "127.0.0.1" || endpoint.host == "localhost"
        if config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isLocalhost {
            throw TranslationError.missingAPIKey(config.name)
        }

        let pair = LanguageDetector.resolveLanguagePair(
            for: trimmed,
            preferredSource: source,
            preferredTarget: target
        )
        let resolvedTarget = pair.target
        let isWordLike = !trimmed.contains("\n") && trimmed.count <= 32 && trimmed.split(separator: " ").count <= 3

        var prompt = config.systemPrompt
            .replacingOccurrences(of: "{{target_lang}}", with: resolvedTarget.promptLanguageName)
        if source != .auto {
            prompt += "\n源文本语言为：\(source.displayName)。"
        }
        if isWordLike {
            prompt += """
            
            [STRICT OUTPUT FORMAT] Single word or short phrase query:
            - Line 1: ONLY the single best primary translation in \(resolvedTarget.promptLanguageName) (no quotes, no punctuation, no labels).
            - Lines 2-3 (MANDATORY): Provide 1 to 2 concise dictionary lines using standard English part-of-speech abbreviations (n., v., adj., adv., int., prep., conj., pron., phr.) formatted strictly as "pos: meaning1; meaning2; meaning3" (2-4 concise meanings per line). Never omit the part-of-speech lines for a single word.
            """
        } else {
            prompt += "\n[STRICT OUTPUT FORMAT] Sentence or paragraph translation: output ONLY the natural translation. No explanations, no part-of-speech tags, no Markdown fences, and no surrounding quotes."
        }

        let body: [String: Any] = [
            "model": config.model.trimmingCharacters(in: .whitespacesAndNewlines),
            "temperature": config.temperature,
            "stream": true,
            "messages": [
                ["role": "system", "content": prompt],
                ["role": "user", "content": trimmed]
            ]
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            request.setValue("Bearer \(config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let startedAt = Date()
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.networkError("无有效 HTTP 响应")
        }

        if !(200...299).contains(http.statusCode) {
            var errorBody = ""
            for try await line in bytes.lines {
                errorBody += line
                if errorBody.count > 400 { break }
            }
            throw TranslationError.httpError(http.statusCode, errorBody.isEmpty ? "请检查模型名和接口配置" : errorBody)
        }

        var accumulated = ""
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleaned.hasPrefix("data:") else { continue }

            let payload = cleaned.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let jsonData = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let first = choices.first else {
                continue
            }

            var piece: String?
            if let delta = first["delta"] as? [String: Any],
               let content = delta["content"] as? String,
               !content.isEmpty {
                piece = content
            } else if let message = first["message"] as? [String: Any],
                      let content = message["content"] as? String,
                      !content.isEmpty {
                piece = content
            }

            if let piece {
                accumulated += piece
                let parsed = Self.parseStructuredOutput(accumulated, isWordLike: isWordLike)
                await onDelta(parsed.primaryText, parsed.entries)
            }
        }

        let finalRaw = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !finalRaw.isEmpty else {
            throw TranslationError.parseError("模型未返回文本内容")
        }

        let finalParsed = Self.parseStructuredOutput(finalRaw, isWordLike: isWordLike)
        let latency = Int(Date().timeIntervalSince(startedAt) * 1000)

        return TranslationResult(
            translatedText: finalParsed.primaryText,
            detectedSourceLanguage: pair.source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: finalParsed.entries,
            engineLabel: "\(config.name) · \(config.model)",
            latencyMs: latency
        )
    }

    func testConnection(config: CustomModelConfig) async throws -> String {
        var collected = ""
        let result = try await streamTranslate(
            text: "Hello",
            target: .zhCN,
            config: config
        ) { chunk, _ in
            collected = chunk
        }
        return result.translatedText.isEmpty ? collected : result.translatedText
    }

    // MARK: - AI 返回内容结构化清洗与词性提取

    static func parseStructuredOutput(_ raw: String, isWordLike: Bool) -> (primaryText: String, entries: [DictionaryEntry]) {
        // 去除首尾可能误带的 Markdown 代码围栏或多余引号
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            if lines.count >= 2 {
                let inner = lines.dropFirst().drop(while: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
                let stripped = inner.last?.trimmingCharacters(in: .whitespaces) == "```" ? Array(inner.dropLast()) : Array(inner)
                cleaned = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        guard isWordLike else {
            return (cleaned, [])
        }

        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let firstLine = lines.first else {
            return (cleaned, [])
        }

        // 第一行去掉多余的引号、加粗符号或序号
        let primary = firstLine
            .replacingOccurrences(of: "**", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’「」 "))

        guard lines.count > 1 else {
            return (primary, [])
        }

        var entries: [DictionaryEntry] = []
        var leftoverLines: [String] = []

        for line in lines.dropFirst() {
            if let entry = parseDictionaryLine(line) {
                entries.append(entry)
            } else {
                leftoverLines.append(line)
            }
        }

        if entries.isEmpty && !leftoverLines.isEmpty {
            // 如果后续行并非词性格式，保留整段避免丢信息
            return (([primary] + leftoverLines).joined(separator: "\n"), [])
        }

        return (primary, entries)
    }

    private static func parseDictionaryLine(_ rawLine: String) -> DictionaryEntry? {
        // 清理开头的列表符号如 "- " "• " "1. "
        var line = rawLine
            .replacingOccurrences(of: "**", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while line.hasPrefix("-") || line.hasPrefix("•") || line.hasPrefix("*") {
            line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        // 匹配「词性: 释义」或「词性：释义」或「n. 释义」（兼容中英日韩德法西词性前缀）
        let patterns: [(regex: String, posGroup: Int, bodyGroup: Int)] = [
            (#"^([a-zA-Z]{1,6}\.?|名词|名詞|动词|動詞|形容词|形容詞|副词|副詞|感叹词|感嘆詞|叹词|嘆詞|介词|介詞|连词|連詞|代词|代詞|数词|數詞|冠词|冠詞|短语|短語|词组|詞組|缩写|縮寫|感動詞|前置詞|接続詞|代名詞|명사|동사|형용사|부사|감탄사)\s*[:：]\s*(.+)$"#, 1, 2),
            (#"^([a-zA-Z]{1,6}\.)\s+(.+)$"#, 1, 2)
        ]

        for p in patterns {
            guard let regex = try? NSRegularExpression(pattern: p.regex),
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let posRange = Range(match.range(at: p.posGroup), in: line),
                  let bodyRange = Range(match.range(at: p.bodyGroup), in: line) else {
                continue
            }

            let rawPos = String(line[posRange]).trimmingCharacters(in: .whitespaces)
            let body = String(line[bodyRange]).trimmingCharacters(in: .whitespaces)
            let meanings = body
                .components(separatedBy: CharacterSet(charactersIn: "；;、"))
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " 。.，,")) }
                .filter { !$0.isEmpty }

            guard !meanings.isEmpty else { continue }
            return DictionaryEntry(
                partOfSpeech: PartOfSpeechNormalizer.normalize(rawPos),
                meanings: Array(meanings.prefix(5))
            )
        }

        return nil
    }

    private func resolveChatCompletionsURL(from raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else {
            throw TranslationError.invalidEndpoint(raw)
        }

        let finalString: String
        if trimmed.hasSuffix("/chat/completions") {
            finalString = trimmed
        } else {
            finalString = "\(trimmed)/chat/completions"
        }

        guard let url = URL(string: finalString), url.scheme != nil, url.host != nil else {
            throw TranslationError.invalidEndpoint(raw)
        }
        return url
    }
}
