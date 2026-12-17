import Foundation

actor FreeTranslateService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config)
    }()

    func translate(
        text: String,
        source: TargetLanguage = .auto,
        target: TargetLanguage,
        preference: FreeProviderPreference
    ) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.emptyInput }

        let resolvedTarget = LanguageDetector.resolveTargetLanguage(for: trimmed, source: source, preferred: target)
        let startedAt = Date()

        switch preference {
        case .google:
            return try await translateWithGoogleChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt)
        case .myMemory:
            return try await translateWithMyMemoryChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt)
        case .auto:
            do {
                return try await translateWithGoogleChunked(
                    text: trimmed,
                    source: source,
                    resolvedTarget: resolvedTarget,
                    startedAt: startedAt,
                    timeout: 5.0
                )
            } catch {
                return try await translateWithMyMemoryChunked(
                    text: trimmed,
                    source: source,
                    resolvedTarget: resolvedTarget,
                    startedAt: startedAt
                )
            }
        }
    }

    // MARK: - Google Free Translate（自动长文本分段 + 宽容校验）

    private func translateWithGoogleChunked(
        text: String,
        source: TargetLanguage,
        resolvedTarget: TargetLanguage,
        startedAt: Date,
        timeout: TimeInterval = 8
    ) async throws -> TranslationResult {
        let chunks = Self.splitTextByMaxLength(text, maxCharacters: 900, maxUTF8Bytes: 1800)
        var outputs: [String] = []
        var dictEntries: [DictionaryEntry] = []
        var detectedLabel: String?

        let includeDictionary = chunks.count == 1 && !text.contains("\n") && text.count <= 40

        for chunk in chunks {
            try Task.checkCancellation()
            let piece = try await requestGoogleSingleChunk(
                chunk: chunk,
                source: source,
                resolvedTarget: resolvedTarget,
                includeDictionary: includeDictionary,
                timeout: timeout
            )
            outputs.append(piece.translatedText)
            if detectedLabel == nil {
                detectedLabel = piece.detectedSourceLanguage
            }
            if dictEntries.isEmpty {
                dictEntries = piece.dictionaryEntries
            }
        }

        let latency = Int(Date().timeIntervalSince(startedAt) * 1000)
        return TranslationResult(
            translatedText: outputs.joined(separator: "\n"),
            detectedSourceLanguage: source == .auto
                ? (detectedLabel ?? LanguageDetector.detectLanguageLabel(for: text))
                : source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: dictEntries,
            engineLabel: "免费翻译 · Google",
            latencyMs: latency
        )
    }

    private func requestGoogleSingleChunk(
        chunk: String,
        source: TargetLanguage,
        resolvedTarget: TargetLanguage,
        includeDictionary: Bool,
        timeout: TimeInterval
    ) async throws -> TranslationResult {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: source == .auto ? "auto" : source.googleCode),
            URLQueryItem(name: "tl", value: resolvedTarget.googleCode),
            URLQueryItem(name: "dt", value: "t")
        ]
        if includeDictionary {
            items.append(URLQueryItem(name: "dt", value: "bd"))
        }
        items.append(URLQueryItem(name: "q", value: chunk))
        components.queryItems = items

        guard let url = components.url else {
            throw TranslationError.invalidEndpoint("translate.googleapis.com")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = timeout
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.networkError("无有效 HTTP 响应")
        }
        guard (200...299).contains(http.statusCode) else {
            throw TranslationError.httpError(http.statusCode, "Google 翻译暂时受限")
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw TranslationError.parseError("Google 返回格式异常")
        }

        var translatedChunks: [String] = []
        if let sentences = root.first as? [Any] {
            for item in sentences {
                if let pair = item as? [Any], let piece = pair.first as? String {
                    translatedChunks.append(piece)
                }
            }
        }

        let translated = translatedChunks.joined()
        guard !translated.isEmpty else {
            throw TranslationError.parseError("Google 译文为空")
        }

        var dictEntries: [DictionaryEntry] = []
        if includeDictionary, root.count > 1, let dictBlocks = root[1] as? [Any] {
            for block in dictBlocks {
                if let arr = block as? [Any],
                   let rawPos = arr.first as? String,
                   arr.count > 1,
                   let words = arr[1] as? [String],
                   !words.isEmpty {
                    dictEntries.append(
                        DictionaryEntry(
                            partOfSpeech: PartOfSpeechNormalizer.normalize(rawPos),
                            meanings: Array(words.prefix(5))
                        )
                    )
                }
            }
        }

        let detectedCode = root.count > 2 ? (root[2] as? String) : nil
        return TranslationResult(
            translatedText: translated,
            detectedSourceLanguage: formatLangCode(detectedCode),
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: dictEntries,
            engineLabel: "免费翻译 · Google",
            latencyMs: nil
        )
    }

    // MARK: - MyMemory Free Translate（严格 420 字节语义分块 + 宽容 JSON 解析，永不因长度报错）

    private func translateWithMyMemoryChunked(
        text: String,
        source: TargetLanguage,
        resolvedTarget: TargetLanguage,
        startedAt: Date
    ) async throws -> TranslationResult {
        let sourceCode: String = {
            if source != .auto { return source.googleCode }
            return LanguageDetector.detectLanguage(for: text).googleCode
        }()
        let targetCode = resolvedTarget.googleCode
        let pair = sourceCode == targetCode ? "autodetect|\(targetCode)" : "\(sourceCode)|\(targetCode)"

        // MyMemory 单次接口严格限制 500 字符/字节，按 420 UTF-8 字节安全切块
        let chunks = Self.splitTextByMaxLength(text, maxCharacters: 380, maxUTF8Bytes: 420)
        var outputs: [String] = []

        for chunk in chunks {
            try Task.checkCancellation()
            let translatedPiece = try await requestMyMemorySingleChunk(chunk: chunk, langPair: pair)
            outputs.append(translatedPiece)
        }

        let latency = Int(Date().timeIntervalSince(startedAt) * 1000)
        return TranslationResult(
            translatedText: outputs.joined(separator: "\n"),
            detectedSourceLanguage: source == .auto
                ? LanguageDetector.detectLanguageLabel(for: text)
                : source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: [],
            engineLabel: "免费翻译 · MyMemory",
            latencyMs: latency
        )
    }

    private func requestMyMemorySingleChunk(chunk: String, langPair: String) async throws -> String {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: chunk),
            URLQueryItem(name: "langpair", value: langPair)
        ]

        guard let url = components.url else {
            throw TranslationError.invalidEndpoint("api.mymemory.translated.net")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 10

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.networkError("备用免费翻译无响应")
        }
        guard (200...299).contains(http.statusCode) else {
            throw TranslationError.httpError(http.statusCode, "备用免费翻译暂时不可用")
        }

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TranslationError.parseError("免费翻译返回格式无法识别")
        }

        // 兼容 responseStatus 为 Int 或 String（如 200 或 "200" / "403"）
        let statusInt: Int? = {
            if let num = obj["responseStatus"] as? Int { return num }
            if let str = obj["responseStatus"] as? String { return Int(str) }
            return nil
        }()

        if let statusInt, statusInt != 200 {
            let detail = (obj["responseDetails"] as? String) ?? "免费翻译额度受限，建议切换到第三方 AI 模型"
            throw TranslationError.httpError(statusInt, detail)
        }

        guard let responseData = obj["responseData"] as? [String: Any],
              let translated = (responseData["translatedText"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !translated.isEmpty else {
            throw TranslationError.parseError("免费翻译未返回有效译文")
        }

        return translated
    }

    // MARK: - 语义分段器（优先按段落、句号、逗号切分，绝不截断文字）

    nonisolated static func splitTextByMaxLength(_ text: String, maxCharacters: Int, maxUTF8Bytes: Int) -> [String] {
        if text.count <= maxCharacters && text.utf8.count <= maxUTF8Bytes {
            return [text]
        }

        var chunks: [String] = []
        let paragraphs = text.components(separatedBy: .newlines)

        var current = ""

        func flushCurrent() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                chunks.append(trimmed)
            }
            current = ""
        }

        func appendSegment(_ seg: String) {
            let piece = seg.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { return }

            let candidate = current.isEmpty ? piece : "\(current)\n\(piece)"
            if candidate.count <= maxCharacters && candidate.utf8.count <= maxUTF8Bytes {
                current = candidate
                return
            }

            if !current.isEmpty {
                flushCurrent()
            }

            if piece.count <= maxCharacters && piece.utf8.count <= maxUTF8Bytes {
                current = piece
            } else {
                // 单段落过长时按句子标点进一步切分
                let subPieces = splitOversizedParagraph(piece, maxCharacters: maxCharacters, maxUTF8Bytes: maxUTF8Bytes)
                chunks.append(contentsOf: subPieces)
            }
        }

        for paragraph in paragraphs {
            appendSegment(paragraph)
        }
        flushCurrent()

        return chunks.isEmpty ? [text] : chunks
    }

    private nonisolated static func splitOversizedParagraph(_ paragraph: String, maxCharacters: Int, maxUTF8Bytes: Int) -> [String] {
        let separators: Set<Character> = ["。", "！", "？", ".", "!", "?", "；", ";", "，", ","]
        var result: [String] = []
        var buffer = ""

        for ch in paragraph {
            let next = buffer + String(ch)
            if next.count > maxCharacters || next.utf8.count > maxUTF8Bytes {
                let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    result.append(trimmed)
                }
                buffer = String(ch)
            } else {
                buffer = next
                if separators.contains(ch) && (buffer.count >= Int(Double(maxCharacters) * 0.72) || buffer.utf8.count >= Int(Double(maxUTF8Bytes) * 0.72)) {
                    let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        result.append(trimmed)
                    }
                    buffer = ""
                }
            }
        }

        let tail = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            result.append(tail)
        }
        return result
    }

    private func formatLangCode(_ code: String?) -> String? {
        guard let code = code?.lowercased(), !code.isEmpty else { return nil }
        if code.hasPrefix("zh-tw") || code.hasPrefix("zh-hant") { return "TW" }
        if code.hasPrefix("zh") { return "ZH" }
        if code.hasPrefix("en") { return "EN" }
        if code.hasPrefix("ja") { return "JA" }
        if code.hasPrefix("ko") { return "KO" }
        if code.hasPrefix("fr") { return "FR" }
        if code.hasPrefix("de") { return "DE" }
        if code.hasPrefix("es") { return "ES" }
        if code.hasPrefix("pt") { return "PT" }
        if code.hasPrefix("ru") { return "RU" }
        if code.hasPrefix("it") { return "IT" }
        if code.hasPrefix("ar") { return "AR" }
        return code.uppercased()
    }
}
