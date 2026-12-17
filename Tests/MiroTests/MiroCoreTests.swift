import XCTest
@testable import Miro

final class MiroCoreTests: XCTestCase {

    // MARK: - 全球常用多语种识别与防撞车测试

    func testLanguageDetectionAcrossCommonLanguages() {
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "声波图标"), .zhCN)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Serendipity"), .en)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "こんにちは世界"), .ja)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "안녕하세요 반갑습니다"), .ko)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Bonjour tout le monde, comment allez-vous aujourd'hui ?"), .fr)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Guten Morgen, wie geht es Ihnen heute?"), .de)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Hola, ¿cómo estás hoy? Me alegro mucho de verte."), .es)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Olá, tudo bem com você hoje? Obrigado pela ajuda."), .pt)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Привет, как твои дела сегодня?"), .ru)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Buongiorno, come stai oggi? Grazie mille per tutto."), .it)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "مرحبا بكم في عالم التصميم الحديث"), .ar)
    }

    func testMixedChineseEnglishTechnicalTextDetectsAsChinese() {
        let text = "本轮 5 个 commit 共改动 44 个文件、测试增至 261 passed, 5 skipped，整体工程完成度提升至 90%。"
        XCTAssertEqual(LanguageDetector.detectLanguage(for: text), .zhCN)
    }

    func testSystemPreferredTargetLanguageMapping() {
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["zh-Hans-CN"]), .zhCN)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["zh-Hant-TW"]), .zhTW)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["en-US"]), .en)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["ja-JP"]), .ja)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["ko-KR"]), .ko)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["es-ES"]), .es)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["fr-FR"]), .fr)
        XCTAssertEqual(TargetLanguage.systemPreferred(from: ["de-DE"]), .de)
    }

    func testSameLanguageCollisionAvoidanceWithSystemLanguage() {
        // 中文系统：目标为中文，输入中文时自动避让为英文
        let pairZh = LanguageDetector.resolveLanguagePair(
            for: "声波图标",
            preferredSource: .auto,
            preferredTarget: .zhCN,
            systemLanguage: .zhCN
        )
        XCTAssertEqual(pairZh.source, .zhCN)
        XCTAssertEqual(pairZh.target, .en)

        // 中文系统：目标为英文，输入英文时自动避让为系统语言（中文）
        let pairEn = LanguageDetector.resolveLanguagePair(
            for: "Liquid Glass",
            preferredSource: .auto,
            preferredTarget: .en,
            systemLanguage: .zhCN
        )
        XCTAssertEqual(pairEn.source, .en)
        XCTAssertEqual(pairEn.target, .zhCN)

        // 日文系统：目标为日语，输入日文时自动避让为英文
        let pairJa = LanguageDetector.resolveLanguagePair(
            for: "おはようございます",
            preferredSource: .auto,
            preferredTarget: .ja,
            systemLanguage: .ja
        )
        XCTAssertEqual(pairJa.source, .ja)
        XCTAssertEqual(pairJa.target, .en)
    }

    // MARK: - 统一词性缩写规范测试

    func testPartOfSpeechAbbreviationNormalization() {
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("感叹词"), "int.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("interjection"), "int.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("名词"), "n.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("動詞"), "v.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("adjective"), "adj.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("부사"), "adv.")
        XCTAssertEqual(PartOfSpeechNormalizer.normalize("phrase"), "phr.")
    }

    // MARK: - 长文本 UTF-8 语义分块器测试

    func testChunkerRespectsUTF8ByteLimitWithoutDroppingContent() {
        let sentence = "本轮 5 个 commit 共改动 44 个文件、测试增至 261 passed，整体工程完成度显著提升。"
        let longText = Array(repeating: sentence, count: 12).joined(separator: "\n")

        let chunks = FreeTranslateService.splitTextByMaxLength(longText, maxCharacters: 380, maxUTF8Bytes: 420)
        XCTAssertGreaterThan(chunks.count, 1)

        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, 380)
            XCTAssertLessThanOrEqual(chunk.utf8.count, 420)
            XCTAssertFalse(chunk.isEmpty)
        }

        let rejoined = chunks.joined(separator: "\n")
        XCTAssertEqual(rejoined.count, longText.count)
    }

    // MARK: - AI 结构化输出清洗与词性解析测试

    func testStructuredWordOutputNormalizesMultilingualPartOfSpeech() {
        let raw = """
        你好
        感叹词：你好！；喂！
        n.: 问候；打招呼
        """
        let parsed = OpenAICompatibleService.parseStructuredOutput(raw, isWordLike: true)
        XCTAssertEqual(parsed.primaryText, "你好")
        XCTAssertEqual(parsed.entries.count, 2)
        XCTAssertEqual(parsed.entries[0].partOfSpeech, "int.")
        XCTAssertEqual(parsed.entries[0].meanings, ["你好！", "喂！"])
        XCTAssertEqual(parsed.entries[1].partOfSpeech, "n.")
        XCTAssertEqual(parsed.entries[1].meanings, ["问候", "打招呼"])
    }

    func testStructuredSentenceStripsMarkdownFence() {
        let raw = """
        ```
        This round updated 44 files across 5 commits.
        ```
        """
        let parsed = OpenAICompatibleService.parseStructuredOutput(raw, isWordLike: false)
        XCTAssertEqual(parsed.primaryText, "This round updated 44 files across 5 commits.")
        XCTAssertTrue(parsed.entries.isEmpty)
    }

    // MARK: - 8 门 UI 语言 100% 全键位覆盖测试（杜绝漏翻回退英文）

    func testAllAppLanguagesCoverEveryLocalizationKey() {
        for language in AppLanguage.concreteLanguages {
            let missing = L10n.missingKeys(for: language)
            XCTAssertTrue(
                missing.isEmpty,
                "Language \(language.rawValue) is missing keys: \(missing.map(\.rawValue))"
            )
        }
    }
}
