import XCTest
@testable import Miro

final class MiroCoreTests: XCTestCase {

    // MARK: - 多语种识别与防撞车测试

    func testLanguageDetectionAcrossScripts() {
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "声波图标"), .zhCN)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Serendipity"), .en)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "こんにちは世界"), .ja)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "안녕하세요 반갑습니다"), .ko)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Bonjour tout le monde, comment allez-vous aujourd'hui ?"), .fr)
        XCTAssertEqual(LanguageDetector.detectLanguage(for: "Guten Morgen, wie geht es Ihnen heute?"), .de)
    }

    func testMixedChineseEnglishTechnicalTextDetectsAsChinese() {
        let text = "本轮 5 个 commit 共改动 44 个文件、测试增至 261 passed, 5 skipped，整体工程完成度提升至 90%。"
        XCTAssertEqual(LanguageDetector.detectLanguage(for: text), .zhCN)
    }

    func testSameLanguageCollisionAvoidance() {
        // 目标停留在中文，新输入中文时必须自动避让为英文
        let pairZh = LanguageDetector.resolveLanguagePair(for: "声波图标", preferredSource: .auto, preferredTarget: .zhCN)
        XCTAssertEqual(pairZh.source, .zhCN)
        XCTAssertEqual(pairZh.target, .en)

        // 目标停留在英文，新输入英文时必须自动避让为中文
        let pairEn = LanguageDetector.resolveLanguagePair(for: "Liquid Glass", preferredSource: .auto, preferredTarget: .en)
        XCTAssertEqual(pairEn.source, .en)
        XCTAssertEqual(pairEn.target, .zhCN)

        // 目标停留在日语，输入日文时自动避让为中文
        let pairJa = LanguageDetector.resolveLanguagePair(for: "おはようございます", preferredSource: .auto, preferredTarget: .ja)
        XCTAssertEqual(pairJa.source, .ja)
        XCTAssertEqual(pairJa.target, .zhCN)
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

    func testStructuredWordOutputNormalizesChinesePartOfSpeech() {
        let raw = """
        机缘巧合
        名词：意外发现美好事物的运气；意外之喜；机缘巧合
        """
        let parsed = OpenAICompatibleService.parseStructuredOutput(raw, isWordLike: true)
        XCTAssertEqual(parsed.primaryText, "机缘巧合")
        XCTAssertEqual(parsed.entries.count, 1)
        XCTAssertEqual(parsed.entries.first?.partOfSpeech, "n.")
        XCTAssertEqual(parsed.entries.first?.meanings, ["意外发现美好事物的运气", "意外之喜", "机缘巧合"])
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
}
