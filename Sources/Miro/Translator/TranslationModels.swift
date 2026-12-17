import Foundation
import NaturalLanguage

struct DictionaryEntry: Identifiable, Equatable {
    let id = UUID()
    let partOfSpeech: String
    let meanings: [String]
}

struct TranslationResult: Equatable {
    var translatedText: String
    var detectedSourceLanguage: String?
    var resolvedTargetLanguage: TargetLanguage
    var dictionaryEntries: [DictionaryEntry] = []
    var engineLabel: String
    var latencyMs: Int?
}

enum TranslationError: LocalizedError {
    case emptyInput
    case invalidEndpoint(String)
    case missingAPIKey(String)
    case httpError(Int, String)
    case networkError(String)
    case parseError(String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "请输入或选中需要翻译的文本"
        case .invalidEndpoint(let url):
            return "接口地址格式无效：\(url)"
        case .missingAPIKey(let name):
            return "模型「\(name)」尚未填写 API Key，请前往设置补全"
        case .httpError(let code, let detail):
            if code == 401 {
                return "鉴权失败 (401)，请检查 API Key 是否正确"
            } else if code == 429 {
                return "请求频率受限或额度不足 (429)"
            }
            return "请求失败 (\(code))：\(detail)"
        case .networkError(let msg):
            return "网络连接失败：\(msg)"
        case .parseError(let msg):
            return "解析翻译结果失败：\(msg)"
        }
    }
}

/// 统一词性缩写规范器（供免费词典源与所有第三方 AI 模型共用，天然适配多语言）
enum PartOfSpeechNormalizer {
    static func normalize(_ raw: String) -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]()（）【】.:："))
            .lowercased()

        switch cleaned {
        case "n", "noun", "名词", "名詞", "명사", "nom", "substantiv", "sustantivo", "sostantivo", "существительное":
            return "n."
        case "v", "vt", "vi", "verb", "动词", "動詞", "동사", "verbe", "verbo", "глагол":
            return "v."
        case "adj", "adjective", "形容词", "形容詞", "형용사", "adjectif", "adjektiv", "adjetivo", "aggettivo", "прилагательное":
            return "adj."
        case "adv", "adverb", "副词", "副詞", "부사", "adverbe", "adverbio", "avverbio", "наречие":
            return "adv."
        case "int", "interj", "interjection", "exclamation", "感叹词", "感嘆詞", "叹词", "嘆詞", "感動詞", "감탄사", "interjección", "ausruf":
            return "int."
        case "prep", "preposition", "介词", "介詞", "前置詞", "전치사", "préposition", "präposition", "preposición":
            return "prep."
        case "conj", "conjunction", "连词", "連詞", "接続詞", "접속사", "conjonction", "konjunktion", "conjunción":
            return "conj."
        case "pron", "pronoun", "代词", "代詞", "代名詞", "대명사", "pronom", "pronomen", "pronombre":
            return "pron."
        case "num", "numeral", "number", "数词", "數詞", "数詞", "수사":
            return "num."
        case "art", "article", "冠词", "冠詞", "관사":
            return "art."
        case "aux", "auxiliary", "auxiliary verb", "助动词", "助動詞":
            return "aux."
        case "phr", "phrase", "idiom", "短语", "短語", "词组", "詞組", "惯用语", "慣用語", "熟語", "관용구":
            return "phr."
        case "abbr", "abbreviation", "缩写", "縮寫", "略語", "약어":
            return "abbr."
        default:
            if cleaned.count <= 5 && cleaned.allSatisfy({ $0.isASCII && $0.isLetter }) {
                return "\(cleaned)."
            }
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

enum LanguageDetector {
    /// 精准识别全球常用多语种（Unicode 脚本硬特征 + 中英混排加权 + NLLanguageRecognizer 拉丁语系细分）
    static func detectLanguage(for text: String) -> TargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .en }

        var cjkCount = 0
        var kanaCount = 0
        var hangulCount = 0
        var cyrillicCount = 0
        var arabicCount = 0
        var latinWordCount = 0
        var inLatinWord = false

        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) {
                kanaCount += 1
                inLatinWord = false
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) {
                hangulCount += 1
                inLatinWord = false
            } else if (0x0400...0x04FF).contains(v) {
                cyrillicCount += 1
                inLatinWord = false
            } else if (0x0600...0x06FF).contains(v) || (0x0750...0x077F).contains(v) {
                arabicCount += 1
                inLatinWord = false
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
                inLatinWord = false
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) || (0x00C0...0x024F).contains(v) {
                if !inLatinWord {
                    latinWordCount += 1
                    inLatinWord = true
                }
            } else {
                inLatinWord = false
            }
        }

        // 1. 独特脚本优先判定
        if kanaCount >= 1 && (kanaCount >= 2 || kanaCount + cjkCount >= latinWordCount) {
            return .ja
        }
        if hangulCount >= 1 && hangulCount >= latinWordCount {
            return .ko
        }
        if cyrillicCount >= 2 && cyrillicCount >= latinWordCount {
            return .ru
        }
        if arabicCount >= 2 && arabicCount >= latinWordCount {
            return .ar
        }

        // 2. 中英混排权重判定 + 简繁体区分
        if cjkCount > 0 {
            let cjkDominant = latinWordCount == 0 || (Double(cjkCount) * 1.15 >= Double(latinWordCount))
            if cjkDominant {
                let recognizer = NLLanguageRecognizer()
                recognizer.languageConstraints = [.simplifiedChinese, .traditionalChinese]
                recognizer.processString(trimmed)
                if recognizer.dominantLanguage == .traditionalChinese {
                    return .zhTW
                }
                return .zhCN
            }
        }

        // 3. 拉丁字母多语种细分（英 / 法 / 德 / 西 / 葡 / 意）
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [
            .english, .french, .german, .spanish, .portuguese, .italian,
            .russian, .arabic, .simplifiedChinese, .traditionalChinese, .japanese, .korean
        ]
        recognizer.processString(trimmed)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)

        if let (topLang, confidence) = hypotheses.max(by: { $0.value < $1.value }) {
            switch topLang {
            case .french where confidence >= 0.62: return .fr
            case .german where confidence >= 0.62: return .de
            case .spanish where confidence >= 0.62: return .es
            case .portuguese where confidence >= 0.62: return .pt
            case .italian where confidence >= 0.62: return .it
            case .russian where cyrillicCount > 0: return .ru
            case .arabic where arabicCount > 0: return .ar
            case .japanese where kanaCount > 0: return .ja
            case .korean where hangulCount > 0: return .ko
            case .traditionalChinese where cjkCount > 0: return .zhTW
            case .simplifiedChinese where cjkCount > 0: return .zhCN
            default: return .en
            }
        }

        return .en
    }

    static func isPrimarilyChinese(_ text: String) -> Bool {
        let lang = detectLanguage(for: text)
        return lang == .zhCN || lang == .zhTW
    }

    /// 智能解析源语种与目标语种：
    /// 1. 源语种为 auto 时自动精准识别；
    /// 2. 目标语种为 auto 时默认使用系统语言；
    /// 3. 若源语种与目标语种相同（撞车），自动避让：非英语 → 译英文；英语 → 译系统语言（若系统也是英语则译简体中文）。
    static func resolveLanguagePair(
        for text: String,
        preferredSource: TargetLanguage,
        preferredTarget: TargetLanguage,
        systemLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    ) -> (source: TargetLanguage, target: TargetLanguage) {
        let resolvedSource = (preferredSource == .auto) ? detectLanguage(for: text) : preferredSource
        let baseSystem = (systemLanguage == .auto) ? .en : systemLanguage

        var resolvedTarget: TargetLanguage = (preferredTarget == .auto) ? baseSystem : preferredTarget

        if resolvedTarget == resolvedSource {
            if resolvedSource != .en {
                resolvedTarget = .en
            } else {
                resolvedTarget = (baseSystem != .en) ? baseSystem : .zhCN
            }
        }

        return (resolvedSource, resolvedTarget)
    }

    static func resolveTargetLanguage(
        for text: String,
        source: TargetLanguage = .auto,
        preferred: TargetLanguage,
        systemLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    ) -> TargetLanguage {
        resolveLanguagePair(
            for: text,
            preferredSource: source,
            preferredTarget: preferred,
            systemLanguage: systemLanguage
        ).target
    }

    static func inferTargetLanguageEnum(from label: String?, fallbackText: String) -> TargetLanguage {
        if let label {
            let l = label.lowercased()
            if l == "tw" || l.contains("繁") || l.hasPrefix("zh-tw") || l.hasPrefix("zh-hant") { return .zhTW }
            if l == "zh" || l == "中" || l.contains("中") || l.hasPrefix("zh") { return .zhCN }
            if l == "en" || l.contains("english") || l.contains("英") { return .en }
            if l == "ja" || l == "日" || l.contains("日") || l.hasPrefix("ja") { return .ja }
            if l == "ko" || l == "韩" || l.contains("韩") || l.contains("한") || l.hasPrefix("ko") { return .ko }
            if l == "fr" || l.contains("français") || l.contains("法") { return .fr }
            if l == "de" || l.contains("deutsch") || l.contains("德") { return .de }
            if l == "es" || l.contains("español") || l.contains("西") { return .es }
            if l == "pt" || l.contains("português") || l.contains("葡") { return .pt }
            if l == "ru" || l.contains("русский") || l.contains("俄") { return .ru }
            if l == "it" || l.contains("italiano") || l.contains("意") { return .it }
            if l == "ar" || l.contains("العربية") || l.contains("阿") { return .ar }
        }
        return detectLanguage(for: fallbackText)
    }

    static func detectLanguageLabel(for text: String) -> String {
        detectLanguage(for: text).shortLabel
    }

    static func speechVoiceLanguage(for text: String) -> String {
        switch detectLanguage(for: text) {
        case .zhCN: return "zh-CN"
        case .zhTW: return "zh-TW"
        case .en, .auto: return "en-US"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .fr: return "fr-FR"
        case .de: return "de-DE"
        case .es: return "es-ES"
        case .pt: return "pt-BR"
        case .ru: return "ru-RU"
        case .it: return "it-IT"
        case .ar: return "ar-SA"
        }
    }
}
