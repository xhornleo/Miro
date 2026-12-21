import Foundation

final class OpenAICompatibleService {
    private static let streamThrottleInterval: Duration = .milliseconds(33)
    private static let primaryTrimSet = CharacterSet(charactersIn: "\"'“”‘’「」 ")
    private static let meaningSeparatorSet = CharacterSet(charactersIn: "；;、")
    private static let meaningTrimSet = CharacterSet(charactersIn: " 。.，,")
    private static let slashTrimSet = CharacterSet(charactersIn: "/")
    private static let dictionaryPatterns: [NSRegularExpression] = [
        #"^([a-zA-Z]{1,6}\.?|名词|名詞|动词|動詞|形容词|形容詞|副词|副詞|感叹词|感嘆詞|叹词|嘆詞|介词|介詞|连词|連詞|代词|代詞|数词|數詞|冠词|冠詞|短语|短語|词组|詞組|缩写|縮寫|感動詞|前置詞|接続詞|代名詞|명사|동사|형용사|부사|감탄사)\s*[:：]\s*(.+)$"#,
        #"^([a-zA-Z]{1,6}\.)\s+(.+)$"#
    ].map { try! NSRegularExpression(pattern: $0) }

    private static let maxErrorBodyLength = 500
    private let session = TranslatorSessionFactory.makePersistentSession(requestTimeout: 30, resourceTimeout: 120)

    deinit {
        session.invalidateAndCancel()
    }

    func streamTranslate(
        text: String,
        source: TargetLanguage = .auto,
        target: TargetLanguage,
        config: CustomModelConfig,
        nativeLanguage: TargetLanguage = TargetLanguage.systemPreferred(),
        onDelta: @escaping @MainActor (String, [DictionaryEntry]) -> Void
    ) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.emptyInput }

        let endpoint = try resolveChatCompletionsURL(from: config.baseURL)
        let apiKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLocalhost = endpoint.host == "127.0.0.1" || endpoint.host == "localhost"
        if apiKey.isEmpty && !isLocalhost { throw TranslationError.missingAPIKey(config.name) }

        let pair = LanguageDetector.resolveLanguagePair(
            for: trimmed,
            preferredSource: source,
            preferredTarget: target,
            systemLanguage: nativeLanguage
        )
        let resolvedTarget = pair.target
        let isWordLike = !trimmed.contains("\n") && trimmed.count <= 32 && trimmed.split(separator: " ").count <= 3

        var prompt = config.systemPrompt.replacingOccurrences(of: "{{target_lang}}", with: resolvedTarget.promptLanguageName)
        if source != .auto { prompt += "\n源文本语言为：\(source.displayName)。" }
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
            "messages": [["role": "system", "content": prompt], ["role": "user", "content": trimmed]]
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let startedAt = Date()
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw TranslationError.networkError("无有效 HTTP 响应") }

        if !(200...299).contains(http.statusCode) {
            var errorBody = ""
            for try await line in bytes.lines {
                errorBody += line
                if errorBody.count >= Self.maxErrorBodyLength { break }
            }
            let truncated = errorBody.count > Self.maxErrorBodyLength
                ? String(errorBody.prefix(Self.maxErrorBodyLength))
                : errorBody
            let detail = Self.extractJSONErrorMessage(from: truncated) ?? truncated
            throw TranslationError.httpError(http.statusCode, detail.isEmpty ? "请检查模型名和接口配置" : detail)
        }

        let clock = ContinuousClock()
        var lastEmitAt: ContinuousClock.Instant?
        var hasPendingDelta = false
        var accumulated = ""
        var nonSSEBody = ""
        var sawSSEData = false

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleaned.isEmpty { continue }
            guard cleaned.hasPrefix("data:") else {
                if !sawSSEData && nonSSEBody.count < 4096 {
                    nonSSEBody += cleaned
                }
                continue
            }
            sawSSEData = true

            let payload = cleaned.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let jsonData = payload.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { continue }

            if let sseError = Self.extractJSONErrorMessage(from: obj) {
                throw TranslationError.httpError(http.statusCode, sseError)
            }

            guard let first = (obj["choices"] as? [[String: Any]])?.first else { continue }

            let piece = ((first["delta"] as? [String: Any])?["content"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? ((first["message"] as? [String: Any])?["content"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            guard let piece else { continue }

            accumulated += piece
            let hasVisibleContent = !accumulated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let now = clock.now
            if hasVisibleContent && (lastEmitAt == nil || lastEmitAt!.duration(to: now) >= Self.streamThrottleInterval) {
                let parsed = Self.parseStructuredOutput(accumulated, isWordLike: isWordLike)
                await onDelta(parsed.primaryText, parsed.entries)
                lastEmitAt = now
                hasPendingDelta = false
            } else if hasVisibleContent {
                hasPendingDelta = true
            }
        }

        try Task.checkCancellation()

        var finalRaw = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalRaw.isEmpty && !nonSSEBody.isEmpty {
            if let errorMsg = Self.extractJSONErrorMessage(from: nonSSEBody) {
                throw TranslationError.httpError(http.statusCode, errorMsg)
            }
            if let nonStreamText = Self.extractNonStreamContent(from: nonSSEBody) {
                finalRaw = nonStreamText
                hasPendingDelta = true
            }
        }
        guard !finalRaw.isEmpty else { throw TranslationError.parseError("模型未返回文本内容") }

        let finalParsed = Self.parseStructuredOutput(finalRaw, isWordLike: isWordLike)
        if hasPendingDelta || finalRaw != accumulated {
            try Task.checkCancellation()
            await onDelta(finalParsed.primaryText, finalParsed.entries)
        }

        return TranslationResult(
            translatedText: finalParsed.primaryText,
            detectedSourceLanguage: pair.source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: finalParsed.entries,
            engineLabel: "\(config.name) · \(config.model)",
            latencyMs: Int(Date().timeIntervalSince(startedAt) * 1000)
        )
    }

    func testConnection(config: CustomModelConfig) async throws -> String {
        let result = try await streamTranslate(text: "Hello", target: .zhCN, config: config) { _, _ in }
        return result.translatedText
    }

    static func extractJSONErrorMessage(from raw: String) -> String? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return extractJSONErrorMessage(from: obj)
    }

    private static func extractJSONErrorMessage(from obj: [String: Any]) -> String? {
        let rawMessage: String?
        if let errorObj = obj["error"] as? [String: Any] {
            rawMessage = (errorObj["message"] as? String) ?? (errorObj["detail"] as? String)
        } else if let errorString = obj["error"] as? String {
            rawMessage = errorString
        } else {
            rawMessage = nil
        }
        guard let trimmed = rawMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed.count > maxErrorBodyLength ? String(trimmed.prefix(maxErrorBodyLength)) : trimmed
    }

    private static func extractNonStreamContent(from raw: String) -> String? {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (obj["choices"] as? [[String: Any]])?.first,
              let content = (first["message"] as? [String: Any])?["content"] as? String else {
            return nil
        }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - AI 返回内容结构化清洗与词性提取

    static func parseStructuredOutput(_ raw: String, isWordLike: Bool) -> (primaryText: String, entries: [DictionaryEntry]) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            if lines.count >= 2 {
                let inner = lines.dropFirst().drop(while: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
                let stripped = inner.last?.trimmingCharacters(in: .whitespaces) == "```" ? Array(inner.dropLast()) : Array(inner)
                cleaned = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        guard isWordLike else { return (cleaned, []) }

        let lines = cleaned.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let firstLine = lines.first else { return (cleaned, []) }

        let primary = firstLine.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: primaryTrimSet)
        guard lines.count > 1 else { return (primary, []) }

        var entries: [DictionaryEntry] = []
        var leftoverLines: [String] = []
        for line in lines.dropFirst() {
            if let entry = parseDictionaryLine(line) { entries.append(entry) } else { leftoverLines.append(line) }
        }
        if entries.isEmpty && !leftoverLines.isEmpty {
            return (([primary] + leftoverLines).joined(separator: "\n"), [])
        }
        return (primary, entries)
    }

    private static func parseDictionaryLine(_ rawLine: String) -> DictionaryEntry? {
        var line = rawLine.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        while line.hasPrefix("-") || line.hasPrefix("•") || line.hasPrefix("*") {
            line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        let nsRange = NSRange(line.startIndex..., in: line)
        for regex in dictionaryPatterns {
            guard let match = regex.firstMatch(in: line, range: nsRange),
                  let posRange = Range(match.range(at: 1), in: line),
                  let bodyRange = Range(match.range(at: 2), in: line) else { continue }

            let rawPos = String(line[posRange]).trimmingCharacters(in: .whitespaces)
            let meanings = String(line[bodyRange]).trimmingCharacters(in: .whitespaces)
                .components(separatedBy: meaningSeparatorSet)
                .map { $0.trimmingCharacters(in: meaningTrimSet) }
                .filter { !$0.isEmpty }

            guard !meanings.isEmpty else { continue }
            return DictionaryEntry(partOfSpeech: PartOfSpeechNormalizer.normalize(rawPos), meanings: Array(meanings.prefix(5)))
        }
        return nil
    }

    private func resolveChatCompletionsURL(from raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: Self.slashTrimSet)
        guard !trimmed.isEmpty else { throw TranslationError.invalidEndpoint(raw) }
        let finalString = trimmed.hasSuffix("/chat/completions") ? trimmed : "\(trimmed)/chat/completions"
        guard let url = URL(string: finalString), url.scheme != nil, url.host != nil else {
            throw TranslationError.invalidEndpoint(raw)
        }
        return url
    }
}
