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

enum LanguageDetector {
    /// 精准识别多语种（优先 Unicode 脚本特征 + 中英混排加权 + NLLanguageRecognizer 拉丁语系细分）
    static func detectLanguage(for text: String) -> TargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .en }

        var cjkCount = 0
        var kanaCount = 0
        var hangulCount = 0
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

        // 1. 含日语假名，直接识别为日语（避免日文汉字被误判为中文）
        if kanaCount >= 1 && (kanaCount >= 2 || kanaCount + cjkCount >= latinWordCount) {
            return .ja
        }

        // 2. 含韩文谚文，直接识别为韩语
        if hangulCount >= 1 && hangulCount >= latinWordCount {
            return .ko
        }

        // 3. 中英混排合理权重判断：1 个汉字信息量约等于 1 个英文词，技术文档如“本轮 5 个 commit 改动 44 个文件”稳判中文
        if cjkCount > 0 {
            if latinWordCount == 0 {
                return .zhCN
            }
            let cjkScore = Double(cjkCount) * 1.15
            let latinScore = Double(latinWordCount)
            if cjkScore >= latinScore {
                return .zhCN
            }
        }

        // 4. 拉丁字母语系细分（英 / 法 / 德）
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.english, .french, .german, .simplifiedChinese, .japanese, .korean]
        recognizer.processString(trimmed)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 2)

        if let (topLang, confidence) = hypotheses.max(by: { $0.value < $1.value }) {
            switch topLang {
            case .french where confidence >= 0.65:
                return .fr
            case .german where confidence >= 0.65:
                return .de
            case .japanese where kanaCount > 0:
                return .ja
            case .korean where hangulCount > 0:
                return .ko
            case .simplifiedChinese where cjkCount > 0:
                return .zhCN
            default:
                return .en
            }
        }

        return .en
    }

    static func isPrimarilyChinese(_ text: String) -> Bool {
        detectLanguage(for: text) == .zhCN
    }

    /// 智能解析源语种与目标语种：
    /// 1. 源语种为 auto 时自动精准识别；
    /// 2. 目标语种为 auto 时：中文 → 英文，所有外语 → 简体中文；
    /// 3. 若出现「源语种 == 目标语种」撞车（例如目标停留在中文但输入了中文），自动避让：中文 → 英文，外语 → 简体中文。
    static func resolveLanguagePair(
        for text: String,
        preferredSource: TargetLanguage,
        preferredTarget: TargetLanguage
    ) -> (source: TargetLanguage, target: TargetLanguage) {
        let resolvedSource = (preferredSource == .auto) ? detectLanguage(for: text) : preferredSource

        var resolvedTarget: TargetLanguage
        if preferredTarget == .auto {
            resolvedTarget = (resolvedSource == .zhCN) ? .en : .zhCN
        } else {
            resolvedTarget = preferredTarget
        }

        // 严格防撞车：绝不把中文翻成中文，也不把英文翻成英文
        if resolvedTarget == resolvedSource {
            resolvedTarget = (resolvedSource == .zhCN) ? .en : .zhCN
        }

        return (resolvedSource, resolvedTarget)
    }

    static func resolveTargetLanguage(
        for text: String,
        source: TargetLanguage = .auto,
        preferred: TargetLanguage
    ) -> TargetLanguage {
        resolveLanguagePair(for: text, preferredSource: source, preferredTarget: preferred).target
    }

    static func inferTargetLanguageEnum(from label: String?, fallbackText: String) -> TargetLanguage {
        if let label {
            let l = label.lowercased()
            if l == "中" || l.contains("中") || l.hasPrefix("zh") { return .zhCN }
            if l == "en" || l.contains("english") || l.contains("英") { return .en }
            if l == "日" || l.contains("日") || l.hasPrefix("ja") { return .ja }
            if l == "韩" || l.contains("韩") || l.contains("한") || l.hasPrefix("ko") { return .ko }
            if l == "fr" || l.contains("français") || l.contains("法") { return .fr }
            if l == "de" || l.contains("deutsch") || l.contains("德") { return .de }
        }
        return detectLanguage(for: fallbackText)
    }

    static func detectLanguageLabel(for text: String) -> String {
        detectLanguage(for: text).shortLabel
    }

    static func speechVoiceLanguage(for text: String) -> String {
        switch detectLanguage(for: text) {
        case .zhCN: return "zh-CN"
        case .en, .auto: return "en-US"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .fr: return "fr-FR"
        case .de: return "de-DE"
        }
    }
}
