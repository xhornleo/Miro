import Foundation

actor FreeTranslateService {
    private static let maxChunkConcurrency = 2
    private static let googleUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    private static let sentenceSeparators: Set<Character> = ["。", "！", "？", ".", "!", "?", "；", ";", "，", ","]
    private static let twoLetterLangPrefixes: Set<String> = [
        "zh", "en", "ja", "ko", "fr", "de", "es", "pt", "ru", "it", "ar"
    ]

    private let session = TranslatorSessionFactory.makePersistentSession(requestTimeout: 10, resourceTimeout: 25)

    deinit {
        session.invalidateAndCancel()
    }

    func translate(
        text: String,
        source: TargetLanguage = .auto,
        target: TargetLanguage,
        preference: FreeProviderPreference,
        nativeLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    ) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TranslationError.emptyInput }

        let resolvedTarget = LanguageDetector.resolveTargetLanguage(
            for: trimmed,
            source: source,
            preferred: target,
            systemLanguage: nativeLanguage
        )
        let startedAt = Date()

        switch preference {
        case .google:
            return try await translateWithGoogleChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt)
        case .myMemory:
            return try await translateWithMyMemoryChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt)
        case .auto:
            do {
                return try await translateWithGoogleChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt, timeout: 5.0)
            } catch {
                if error is CancellationError || Task.isCancelled || (error as? URLError)?.code == .cancelled {
                    throw error
                }
                var fallback = try await translateWithMyMemoryChunked(text: trimmed, source: source, resolvedTarget: resolvedTarget, startedAt: startedAt)
                fallback.isFallback = true
                return fallback
            }
        }
    }

    // MARK: - 共享请求 & 有界并发分块执行（保持严格原始顺序）

    private func fetchJSON(
        url: URL,
        timeout: TimeInterval,
        userAgent: String? = nil,
        networkError: String,
        httpError: String,
        parseError: String
    ) async throws -> Any {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = timeout
        if let userAgent { req.setValue(userAgent, forHTTPHeaderField: "User-Agent") }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.networkError(networkError)
        }
        guard (200...299).contains(http.statusCode) else {
            throw TranslationError.httpError(http.statusCode, httpError)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            throw TranslationError.parseError(parseError)
        }
        return json
    }

    private func mapChunksConcurrently<T: Sendable>(
        _ chunks: [String],
        maxConcurrency: Int = maxChunkConcurrency,
        transform: @escaping @Sendable (String) async throws -> T
    ) async throws -> [T] {
        if chunks.count == 1 {
            try Task.checkCancellation()
            return [try await transform(chunks[0])]
        }

        return try await withThrowingTaskGroup(of: (Int, T).self) { group in
            var results = [T?](repeating: nil, count: chunks.count)
            var nextIndex = 0

            func enqueueNext() {
                guard nextIndex < chunks.count else { return }
                let (idx, chunk) = (nextIndex, chunks[nextIndex])
                nextIndex += 1
                group.addTask {
                    try Task.checkCancellation()
                    return (idx, try await transform(chunk))
                }
            }

            for _ in 0..<min(maxConcurrency, chunks.count) { enqueueNext() }
            while let (idx, value) = try await group.next() {
                results[idx] = value
                enqueueNext()
            }
            return results.compactMap { $0 }
        }
    }

    // MARK: - Google Free Translate

    private func translateWithGoogleChunked(
        text: String,
        source: TargetLanguage,
        resolvedTarget: TargetLanguage,
        startedAt: Date,
        timeout: TimeInterval = 8
    ) async throws -> TranslationResult {
        let chunks = Self.splitTextByMaxLength(text, maxCharacters: 900, maxUTF8Bytes: 1800)
        let includeDictionary = chunks.count == 1 && !text.contains("\n") && text.count <= 40

        let pieces = try await mapChunksConcurrently(chunks) { chunk in
            try await self.requestGoogleSingleChunk(
                chunk: chunk, source: source, resolvedTarget: resolvedTarget,
                includeDictionary: includeDictionary, timeout: timeout
            )
        }

        let detectedLabel = pieces.compactMap(\.detectedSourceLanguage).first
        let dictEntries = pieces.first(where: { !$0.dictionaryEntries.isEmpty })?.dictionaryEntries ?? []
        let sourcePhonetic = pieces.compactMap(\.sourcePhonetic).first
        let targetPhonetic = pieces.compactMap(\.targetPhonetic).first
        return TranslationResult(
            translatedText: pieces.map(\.translatedText).joined(separator: "\n"),
            detectedSourceLanguage: source == .auto ? (detectedLabel ?? LanguageDetector.detectLanguageLabel(for: text)) : source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            sourcePhonetic: sourcePhonetic,
            targetPhonetic: targetPhonetic,
            dictionaryEntries: dictEntries,
            engineLabel: "免费翻译 · Google",
            latencyMs: Int(Date().timeIntervalSince(startedAt) * 1000)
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
        var items = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: source == .auto ? "auto" : source.googleCode),
            URLQueryItem(name: "tl", value: resolvedTarget.googleCode),
            URLQueryItem(name: "dt", value: "t")
        ]
        if includeDictionary {
            items.append(URLQueryItem(name: "dt", value: "bd"))
            items.append(URLQueryItem(name: "dt", value: "rm"))
        }
        items.append(URLQueryItem(name: "q", value: chunk))
        components.queryItems = items

        guard let url = components.url else { throw TranslationError.invalidEndpoint("translate.googleapis.com") }

        let rawJSON = try await fetchJSON(
            url: url, timeout: timeout, userAgent: Self.googleUserAgent,
            networkError: "无有效 HTTP 响应", httpError: "Google 翻译暂时受限", parseError: "Google 返回格式异常"
        )
        guard let root = rawJSON as? [Any] else { throw TranslationError.parseError("Google 返回格式异常") }

        let translationRows = (root.first as? [Any]) ?? []
        let translated = translationRows.compactMap { ($0 as? [Any])?.first as? String }.joined()
        guard !translated.isEmpty else { throw TranslationError.parseError("Google 译文为空") }

        var sourcePhonetic: PhoneticInfo?
        var targetPhonetic: PhoneticInfo?
        if includeDictionary {
            if let local = LocalPhoneticLookup.lookup(chunk) {
                sourcePhonetic = local
            } else if let translit = Self.extractGoogleTransliteration(from: translationRows, column: 3, original: chunk) {
                sourcePhonetic = PhoneticInfo(general: translit)
            }
            if let localTarget = LocalPhoneticLookup.lookup(translated) {
                targetPhonetic = localTarget
            } else if let targetTranslit = Self.extractGoogleTransliteration(from: translationRows, column: 2, original: translated) {
                targetPhonetic = PhoneticInfo(general: targetTranslit)
            }
        }

        var dictEntries: [DictionaryEntry] = []
        if includeDictionary, root.count > 1, let dictBlocks = root[1] as? [Any] {
            for block in dictBlocks {
                guard let arr = block as? [Any], let rawPos = arr.first as? String,
                      arr.count > 1, let words = arr[1] as? [String], !words.isEmpty else { continue }
                dictEntries.append(DictionaryEntry(
                    partOfSpeech: PartOfSpeechNormalizer.normalize(rawPos),
                    meanings: Array(words.prefix(5))
                ))
            }
        }

        return TranslationResult(
            translatedText: translated,
            detectedSourceLanguage: formatLangCode(root.count > 2 ? (root[2] as? String) : nil),
            resolvedTargetLanguage: resolvedTarget,
            sourcePhonetic: sourcePhonetic,
            targetPhonetic: targetPhonetic,
            dictionaryEntries: dictEntries,
            engineLabel: "免费翻译 · Google",
            latencyMs: nil
        )
    }

    /// 从 Google `dt=rm` 返回的注音行提取源文（列 3）或译文（列 2）注音（拼音 / 罗马音等）
    static func extractGoogleTransliteration(from rows: [Any], column: Int, original: String) -> String? {
        // 仅对短词/短语显示注音（如中文拼音、日语罗马音），避免整句显示冗长拼音
        guard original.count <= 16,
              original.rangeOfCharacter(from: CharacterSet(charactersIn: "。！？.!?，,；;:\n")) == nil else {
            return nil
        }
        for case let row as [Any] in rows {
            guard row.count > column, row[0] is NSNull, let raw = row[column] as? String else { continue }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed.count <= 48, trimmed.lowercased() != original.lowercased() {
                return trimmed
            }
        }
        return nil
    }

    // MARK: - MyMemory Free Translate

    private func translateWithMyMemoryChunked(
        text: String,
        source: TargetLanguage,
        resolvedTarget: TargetLanguage,
        startedAt: Date
    ) async throws -> TranslationResult {
        let sourceCode = (source != .auto ? source : LanguageDetector.detectLanguage(for: text)).googleCode
        let targetCode = resolvedTarget.googleCode
        let pair = sourceCode == targetCode ? "autodetect|\(targetCode)" : "\(sourceCode)|\(targetCode)"

        let chunks = Self.splitTextByMaxLength(text, maxCharacters: 380, maxUTF8Bytes: 420)
        let outputs = try await mapChunksConcurrently(chunks) { chunk in
            try await self.requestMyMemorySingleChunk(chunk: chunk, langPair: pair)
        }

        return TranslationResult(
            translatedText: outputs.joined(separator: "\n"),
            detectedSourceLanguage: source == .auto ? LanguageDetector.detectLanguageLabel(for: text) : source.shortLabel,
            resolvedTargetLanguage: resolvedTarget,
            dictionaryEntries: [],
            engineLabel: "免费翻译 · MyMemory",
            latencyMs: Int(Date().timeIntervalSince(startedAt) * 1000)
        )
    }

    private func requestMyMemorySingleChunk(chunk: String, langPair: String) async throws -> String {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [URLQueryItem(name: "q", value: chunk), URLQueryItem(name: "langpair", value: langPair)]
        guard let url = components.url else { throw TranslationError.invalidEndpoint("api.mymemory.translated.net") }

        let rawJSON = try await fetchJSON(
            url: url, timeout: 10,
            networkError: "备用免费翻译无响应", httpError: "备用免费翻译暂时不可用", parseError: "免费翻译返回格式无法识别"
        )
        guard let obj = rawJSON as? [String: Any] else { throw TranslationError.parseError("免费翻译返回格式无法识别") }

        let statusInt = (obj["responseStatus"] as? Int) ?? (obj["responseStatus"] as? String).flatMap(Int.init)
        if let statusInt, statusInt != 200 {
            throw TranslationError.httpError(statusInt, (obj["responseDetails"] as? String) ?? "免费翻译额度受限，建议切换到第三方 AI 模型")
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
        if text.count <= maxCharacters && text.utf8.count <= maxUTF8Bytes { return [text] }

        var chunks: [String] = []
        var current = ""

        func flushCurrent() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { chunks.append(trimmed) }
            current = ""
        }

        for paragraph in text.components(separatedBy: .newlines) {
            let piece = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }

            let candidate = current.isEmpty ? piece : "\(current)\n\(piece)"
            if candidate.count <= maxCharacters && candidate.utf8.count <= maxUTF8Bytes {
                current = candidate
                continue
            }

            if !current.isEmpty { flushCurrent() }
            if piece.count <= maxCharacters && piece.utf8.count <= maxUTF8Bytes {
                current = piece
            } else {
                chunks.append(contentsOf: splitOversizedParagraph(piece, maxCharacters: maxCharacters, maxUTF8Bytes: maxUTF8Bytes))
            }
        }
        flushCurrent()
        return chunks.isEmpty ? [text] : chunks
    }

    private nonisolated static func splitOversizedParagraph(_ paragraph: String, maxCharacters: Int, maxUTF8Bytes: Int) -> [String] {
        let charThreshold = Int(Double(maxCharacters) * 0.72)
        let byteThreshold = Int(Double(maxUTF8Bytes) * 0.72)
        var result: [String] = []
        var buffer = "", bufferChars = 0, bufferBytes = 0

        func flushBuffer() {
            let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result.append(trimmed) }
            buffer = ""; bufferChars = 0; bufferBytes = 0
        }

        for ch in paragraph {
            let chBytes = ch.utf8.count
            if bufferChars + 1 > maxCharacters || bufferBytes + chBytes > maxUTF8Bytes {
                flushBuffer()
                buffer = String(ch); bufferChars = 1; bufferBytes = chBytes
            } else {
                buffer.append(ch); bufferChars += 1; bufferBytes += chBytes
                if sentenceSeparators.contains(ch) && (bufferChars >= charThreshold || bufferBytes >= byteThreshold) {
                    flushBuffer()
                }
            }
        }
        flushBuffer()
        return result
    }

    private func formatLangCode(_ code: String?) -> String? {
        guard let code = code?.lowercased(), !code.isEmpty else { return nil }
        if code.hasPrefix("zh-tw") || code.hasPrefix("zh-hant") { return "TW" }
        let prefix = String(code.prefix(2))
        return Self.twoLetterLangPrefixes.contains(prefix) ? prefix.uppercased() : code.uppercased()
    }
}
