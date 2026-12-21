import CoreServices
import Foundation
import NaturalLanguage

struct PhoneticInfo: Equatable, Sendable {
    var uk: String?
    var us: String?
    var general: String?

    var isEmpty: Bool {
        (uk?.isEmpty ?? true) && (us?.isEmpty ?? true) && (general?.isEmpty ?? true)
    }
}

/// 零延迟本地词典音标查询（基于 macOS 内置 Oxford / Apple 词典，离线 <1ms，兼容免费与所有第三方 AI 引擎）
enum LocalPhoneticLookup {
    private static let trimPunctuation = CharacterSet(charactersIn: " \t\n\r\"'“”‘’.,!?;:()[]{}<>《》【】")
    private static let cacheLock = NSLock()
    private static nonisolated(unsafe) var cache: [String: PhoneticInfo?] = [:]
    private static let maxCacheEntries = 256

    static func lookup(_ rawText: String) -> PhoneticInfo? {
        let cleaned = rawText.trimmingCharacters(in: trimPunctuation)
        guard isEligibleEnglishWord(cleaned) else { return nil }

        let cacheKey = cleaned.lowercased()
        cacheLock.lock()
        if let cached = cache[cacheKey] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let resolved: PhoneticInfo?
        if let info = querySystemDictionary(cleaned) {
            resolved = info
        } else if cacheKey != cleaned, let info = querySystemDictionary(cacheKey) {
            resolved = info
        } else {
            resolved = nil
        }

        cacheLock.lock()
        if cache.count >= maxCacheEntries {
            cache.removeAll(keepingCapacity: true)
        }
        cache[cacheKey] = resolved
        cacheLock.unlock()
        return resolved
    }

    static func isEligibleEnglishWord(_ text: String) -> Bool {
        guard text.count >= 2, text.count <= 36 else { return false }
        var hasLetter = false
        for scalar in text.unicodeScalars {
            if CharacterSet.letters.contains(scalar), scalar.isASCII {
                hasLetter = true
            } else if scalar == "-" || scalar == "'" || scalar == "’" {
                continue
            } else {
                return false
            }
        }
        return hasLetter
    }

    private static func querySystemDictionary(_ word: String) -> PhoneticInfo? {
        let cfWord = word as CFString
        let range = CFRangeMake(0, CFStringGetLength(cfWord))
        guard let definition = DCSCopyTextDefinition(nil, cfWord, range)?.takeRetainedValue() as String? else {
            return nil
        }
        return parseAppleDictionaryPhonetic(from: definition)
    }

    /// 解析 macOS 词典返回的头行音标区间：
    /// 1) 双语牛津格式：`serendipity | BrE ˌsɛr(ə)nˈdɪpɪti, AmE ˌsɛrənˈdɪpədi | ...`
    /// 2) 单语牛津美式格式：`hello | həˈloʊ | ...`
    static func parseAppleDictionaryPhonetic(from definition: String) -> PhoneticInfo? {
        let headerWindow = String(definition.prefix(160))
        guard let firstPipe = headerWindow.firstIndex(of: "|") else { return nil }
        let afterFirst = headerWindow.index(after: firstPipe)
        guard let secondPipe = headerWindow[afterFirst...].firstIndex(of: "|") else { return nil }

        let rawBlock = String(headerWindow[afterFirst..<secondPipe])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawBlock.isEmpty, rawBlock.count <= 100 else { return nil }

        // 格式 1：同时包含 BrE / AmE 标记
        if rawBlock.contains("BrE") || rawBlock.contains("AmE") {
            let uk = extractTaggedVariant(prefix: "BrE", nextMarkers: ["AmE", "US"], in: rawBlock)
            let us = extractTaggedVariant(prefix: "AmE", nextMarkers: ["BrE", "UK"], in: rawBlock)
            let info = PhoneticInfo(uk: uk, us: us, general: nil)
            return info.isEmpty ? nil : info
        }

        // 格式 2：单音标块（取第一个标准读音）
        guard let single = sanitizeSinglePhonetic(rawBlock) else { return nil }
        return PhoneticInfo(uk: nil, us: nil, general: single)
    }

    private static func extractTaggedVariant(prefix: String, nextMarkers: [String], in block: String) -> String? {
        guard let startRange = block.range(of: prefix) else { return nil }
        var tail = block[startRange.upperBound...]
        for marker in nextMarkers {
            if let endRange = tail.range(of: marker) {
                tail = tail[..<endRange.lowerBound]
            }
        }
        return sanitizeSinglePhonetic(String(tail))
    }

    private static func sanitizeSinglePhonetic(_ raw: String) -> String? {
        // 多个变体以逗号或分号分隔，只取首个主流读音保持卡片清爽
        let firstPart = raw
            .components(separatedBy: CharacterSet(charactersIn: ",;"))
            .first?
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r/[]")) ?? ""
        guard !firstPart.isEmpty, firstPart.count <= 40 else { return nil }
        return firstPart
    }
}

struct DictionaryEntry: Identifiable, Equatable, Sendable {
    let id = UUID()
    let partOfSpeech: String
    let meanings: [String]
}

struct TranslationResult: Equatable, Sendable {
    var translatedText: String
    var detectedSourceLanguage: String?
    var resolvedTargetLanguage: TargetLanguage
    var sourcePhonetic: PhoneticInfo? = nil
    var targetPhonetic: PhoneticInfo? = nil
    var dictionaryEntries: [DictionaryEntry] = []
    var engineLabel: String
    var latencyMs: Int?
    var isFallback: Bool = false
}

enum TranslationError: LocalizedError {
    case emptyInput, invalidEndpoint(String), missingAPIKey(String)
    case httpError(Int, String), networkError(String), parseError(String)

    var errorDescription: String? {
        switch self {
        case .emptyInput: return "请输入或选中需要翻译的文本"
        case .invalidEndpoint(let url): return "接口地址格式无效：\(url)"
        case .missingAPIKey(let name): return "模型「\(name)」尚未填写 API Key，请前往设置补全"
        case .httpError(401, _): return "鉴权失败 (401)，请检查 API Key 是否正确"
        case .httpError(429, _): return "请求频率受限或额度不足 (429)"
        case .httpError(let code, let detail): return "请求失败 (\(code))：\(detail)"
        case .networkError(let msg): return "网络连接失败：\(msg)"
        case .parseError(let msg): return "解析翻译结果失败：\(msg)"
        }
    }
}

enum TranslatorSessionFactory {
    static func makePersistentSession(requestTimeout: TimeInterval, resourceTimeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpMaximumConnectionsPerHost = 6
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        return URLSession(configuration: config)
    }
}

/// 统一词性缩写规范器（供免费词典源与所有第三方 AI 模型共用，天然适配多语言）
enum PartOfSpeechNormalizer {
    private static let trimSet = CharacterSet(charactersIn: "[]()（）【】.:：")
    private static let aliasMap: [String: String] = {
        let groups: [(String, [String])] = [
            ("n.", ["n", "noun", "名词", "名詞", "명사", "nom", "substantiv", "sustantivo", "sostantivo", "существительное"]),
            ("v.", ["v", "vt", "vi", "verb", "动词", "動詞", "동사", "verbe", "verbo", "глагол"]),
            ("adj.", ["adj", "adjective", "形容词", "形容詞", "형용사", "adjectif", "adjektiv", "adjetivo", "aggettivo", "прилагательное"]),
            ("adv.", ["adv", "adverb", "副词", "副詞", "부사", "adverbe", "adverbio", "avverbio", "наречие"]),
            ("int.", ["int", "interj", "interjection", "exclamation", "感叹词", "感嘆詞", "叹词", "嘆詞", "感動詞", "감탄사", "interjección", "ausruf"]),
            ("prep.", ["prep", "preposition", "介词", "介詞", "前置詞", "전치사", "préposition", "präposition", "preposición"]),
            ("conj.", ["conj", "conjunction", "连词", "連詞", "接続詞", "접속사", "conjonction", "konjunktion", "conjunción"]),
            ("pron.", ["pron", "pronoun", "代词", "代詞", "代名詞", "대명사", "pronom", "pronomen", "pronombre"]),
            ("num.", ["num", "numeral", "number", "数词", "數詞", "数詞", "수사"]),
            ("art.", ["art", "article", "冠词", "冠詞", "관사"]),
            ("aux.", ["aux", "auxiliary", "auxiliary verb", "助动词", "助動詞"]),
            ("phr.", ["phr", "phrase", "idiom", "短语", "短語", "词组", "詞組", "惯用语", "慣用語", "熟語", "관용구"]),
            ("abbr.", ["abbr", "abbreviation", "缩写", "縮寫", "略語", "약어"])
        ]
        var dict = Dictionary<String, String>(minimumCapacity: 120)
        for (canonical, aliases) in groups {
            for alias in aliases { dict[alias] = canonical }
        }
        return dict
    }()

    static func normalize(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: trimSet).lowercased()
        if let normalized = aliasMap[cleaned] { return normalized }
        if cleaned.count <= 5 && cleaned.allSatisfy({ $0.isASCII && $0.isLetter }) { return "\(cleaned)." }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum LanguageDetector {
    private static let maxDetectionSampleLength = 512
    private static let cjkLock = NSLock()
    private static let multiLock = NSLock()
    private static let cjkConstraints: [NLLanguage] = [.simplifiedChinese, .traditionalChinese]
    private static let multiConstraints: [NLLanguage] = [
        .english, .french, .german, .spanish, .portuguese, .italian,
        .russian, .arabic, .simplifiedChinese, .traditionalChinese, .japanese, .korean
    ]
    private static let cjkRecognizer = makeRecognizer(constraints: cjkConstraints)
    private static let multiRecognizer = makeRecognizer(constraints: multiConstraints)

    private static let latinLangMap: [NLLanguage: TargetLanguage] = [
        .french: .fr, .german: .de, .spanish: .es, .portuguese: .pt, .italian: .it
    ]
    private static let voiceLanguageMap: [TargetLanguage: String] = [
        .zhCN: "zh-CN", .zhTW: "zh-TW", .en: "en-US", .auto: "en-US",
        .ja: "ja-JP", .ko: "ko-KR", .fr: "fr-FR", .de: "de-DE",
        .es: "es-ES", .pt: "pt-BR", .ru: "ru-RU", .it: "it-IT", .ar: "ar-SA"
    ]
    private static let labelRules: [(lang: TargetLanguage, exact: [String], prefixes: [String], contains: [String])] = [
        (.zhTW, ["tw"], ["zh-tw", "zh-hant"], ["繁"]),
        (.zhCN, ["zh", "中"], ["zh"], ["中"]),
        (.en, ["en"], [], ["english", "英"]),
        (.ja, ["ja", "日"], ["ja"], ["日"]),
        (.ko, ["ko", "韩"], ["ko"], ["韩", "한"]),
        (.fr, ["fr"], [], ["français", "法"]),
        (.de, ["de"], [], ["deutsch", "德"]),
        (.es, ["es"], [], ["español", "西"]),
        (.pt, ["pt"], [], ["português", "葡"]),
        (.ru, ["ru"], [], ["русский", "俄"]),
        (.it, ["it"], [], ["italiano", "意"]),
        (.ar, ["ar"], [], ["العربية", "阿"])
    ]

    private static func makeRecognizer(constraints: [NLLanguage]) -> NLLanguageRecognizer {
        let r = NLLanguageRecognizer()
        r.languageConstraints = constraints
        return r
    }

    private static func withRecognizer<T>(
        _ recognizer: NLLanguageRecognizer,
        lock: NSLock,
        constraints: [NLLanguage],
        text: String,
        body: (NLLanguageRecognizer) -> T
    ) -> T {
        lock.withLock {
            recognizer.reset()
            if recognizer.languageConstraints.isEmpty { recognizer.languageConstraints = constraints }
            recognizer.processString(text)
            return body(recognizer)
        }
    }

    /// 精准识别全球常用多语种（Unicode 脚本硬特征 + 中英混排加权 + 复用 NLLanguageRecognizer 拉丁语系细分）
    static func detectLanguage(for text: String) -> TargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .en }
        let sample = trimmed.count > maxDetectionSampleLength
            ? String(trimmed.prefix(maxDetectionSampleLength))
            : trimmed

        var cjk = 0, kana = 0, hangul = 0, cyrillic = 0, arabic = 0, latinWords = 0
        var inLatin = false

        for scalar in sample.unicodeScalars {
            switch scalar.value {
            case 0x3040...0x309F, 0x30A0...0x30FF, 0x31F0...0x31FF: kana += 1; inLatin = false
            case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: hangul += 1; inLatin = false
            case 0x0400...0x04FF: cyrillic += 1; inLatin = false
            case 0x0600...0x06FF, 0x0750...0x077F: arabic += 1; inLatin = false
            case 0x4E00...0x9FFF, 0x3400...0x4DBF: cjk += 1; inLatin = false
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x024F:
                if !inLatin { latinWords += 1; inLatin = true }
            default: inLatin = false
            }
        }

        if kana >= 1 && (kana >= 2 || kana + cjk >= latinWords) { return .ja }
        if hangul >= 1 && hangul >= latinWords { return .ko }
        if cyrillic >= 2 && cyrillic >= latinWords { return .ru }
        if arabic >= 2 && arabic >= latinWords { return .ar }

        if cjk > 0 && (latinWords == 0 || Double(cjk) * 1.15 >= Double(latinWords)) {
            let dom = withRecognizer(cjkRecognizer, lock: cjkLock, constraints: cjkConstraints, text: sample) { $0.dominantLanguage }
            return dom == .traditionalChinese ? .zhTW : .zhCN
        }

        let hypotheses = withRecognizer(multiRecognizer, lock: multiLock, constraints: multiConstraints, text: sample) {
            $0.languageHypotheses(withMaximum: 2)
        }
        if let (topLang, confidence) = hypotheses.max(by: { $0.value < $1.value }) {
            if let mapped = latinLangMap[topLang], confidence >= 0.62 { return mapped }
            switch topLang {
            case .russian where cyrillic > 0: return .ru
            case .arabic where arabic > 0: return .ar
            case .japanese where kana > 0: return .ja
            case .korean where hangul > 0: return .ko
            case .traditionalChinese where cjk > 0: return .zhTW
            case .simplifiedChinese where cjk > 0: return .zhCN
            default: return .en
            }
        }
        return .en
    }

    static func isPrimarilyChinese(_ text: String) -> Bool {
        let lang = detectLanguage(for: text)
        return lang == .zhCN || lang == .zhTW
    }

    /// 智能解析源语种与目标语种（支持同语种自动避让）
    static func resolveLanguagePair(
        for text: String,
        preferredSource: TargetLanguage,
        preferredTarget: TargetLanguage,
        systemLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    ) -> (source: TargetLanguage, target: TargetLanguage) {
        let resolvedSource = (preferredSource == .auto) ? detectLanguage(for: text) : preferredSource
        let baseSystem = (systemLanguage == .auto) ? .en : systemLanguage
        var resolvedTarget = (preferredTarget == .auto) ? baseSystem : preferredTarget
        if resolvedTarget == resolvedSource {
            resolvedTarget = (resolvedSource != .en) ? .en : (baseSystem != .en ? baseSystem : .zhCN)
        }
        return (resolvedSource, resolvedTarget)
    }

    static func resolveTargetLanguage(
        for text: String,
        source: TargetLanguage = .auto,
        preferred: TargetLanguage,
        systemLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    ) -> TargetLanguage {
        resolveLanguagePair(for: text, preferredSource: source, preferredTarget: preferred, systemLanguage: systemLanguage).target
    }

    static func inferTargetLanguageEnum(from label: String?, fallbackText: String) -> TargetLanguage {
        if let lower = label?.lowercased() {
            for rule in labelRules where rule.exact.contains(lower)
                || rule.prefixes.contains(where: lower.hasPrefix)
                || rule.contains.contains(where: lower.contains) {
                return rule.lang
            }
        }
        return detectLanguage(for: fallbackText)
    }

    static func detectLanguageLabel(for text: String) -> String { detectLanguage(for: text).shortLabel }

    static func speechVoiceLanguage(for text: String) -> String {
        voiceLanguage(for: detectLanguage(for: text))
    }

    static func voiceLanguage(for language: TargetLanguage) -> String {
        voiceLanguageMap[language] ?? "en-US"
    }
}
