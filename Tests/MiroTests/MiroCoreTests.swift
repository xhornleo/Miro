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
        XCTAssertEqual(AppLanguage.concreteLanguages.count, 8)
        for language in AppLanguage.concreteLanguages {
            let missing = L10n.missingKeys(for: language)
            XCTAssertTrue(
                missing.isEmpty,
                "Language \(language.rawValue) is missing keys: \(missing.map(\.rawValue))"
            )
            for key in L10nKey.allCases {
                let value = L10n.text(key, language: language).trimmingCharacters(in: .whitespacesAndNewlines)
                XCTAssertFalse(
                    value.isEmpty,
                    "Empty localization value for \(language.rawValue).\(key.rawValue)"
                )
            }
        }
        // 确认不同语种真实加载自独立 JSON 资源，而非全部回退到英文或 rawValue
        let zhFree = L10n.text(.freeTranslate, language: .zhHans)
        let enFree = L10n.text(.freeTranslate, language: .en)
        let jaFree = L10n.text(.freeTranslate, language: .ja)
        XCTAssertNotEqual(zhFree, enFree)
        XCTAssertNotEqual(jaFree, enFree)
        XCTAssertNotEqual(enFree, L10nKey.freeTranslate.rawValue)
    }

    // MARK: - 翻译 LRU 缓存命中、容量限制与淘汰测试

    func testTranslationLRUCacheRespectsCapacityAndEvictsLeastRecentlyUsed() {
        var cache = TranslationLRUCache(capacity: 3)
        let k1 = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "alpha")
        let k2 = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "beta")
        let k3 = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "gamma")
        let k4 = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "delta")

        func makeResult(_ text: String, latency: Int = 120) -> TranslationResult {
            TranslationResult(
                translatedText: text,
                detectedSourceLanguage: "EN",
                resolvedTargetLanguage: .zhCN,
                dictionaryEntries: [DictionaryEntry(partOfSpeech: "n.", meanings: [text])],
                engineLabel: "Google 翻译",
                latencyMs: latency
            )
        }

        cache.insert(makeResult("阿尔法"), for: k1)
        cache.insert(makeResult("贝塔"), for: k2)
        cache.insert(makeResult("伽马"), for: k3)
        XCTAssertEqual(cache.count, 3)

        // 命中 k1 将其提升为最近使用，此时 k2 成为最久未使用
        XCTAssertEqual(cache.value(for: k1)?.translatedText, "阿尔法")

        // 插入 k4 应淘汰 k2，保留 k1 / k3 / k4
        cache.insert(makeResult("德尔塔"), for: k4)
        XCTAssertEqual(cache.count, 3)
        XCTAssertNil(cache.value(for: k2))
        XCTAssertEqual(cache.value(for: k1)?.translatedText, "阿尔法")
        XCTAssertEqual(cache.value(for: k3)?.translatedText, "伽马")
        XCTAssertEqual(cache.value(for: k4)?.translatedText, "德尔塔")

        // Key 自动裁剪首尾空白，相同规范化文本可直接命中
        let paddedK1 = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "  alpha \n ")
        XCTAssertEqual(cache.value(for: paddedK1)?.translatedText, "阿尔法")

        // 覆写已有 key 不增加条目数
        cache.insert(makeResult("伽马-更新"), for: k3)
        XCTAssertEqual(cache.count, 3)
        XCTAssertEqual(cache.value(for: k3)?.translatedText, "伽马-更新")

        cache.removeAll()
        XCTAssertEqual(cache.count, 0)
    }

    @MainActor
    func testTranslationViewModelCacheHitPopulatesImmediatelyWithZeroLatency() {
        let vm = TranslationViewModel()
        vm.clearCache()

        let query = "Serendipity"
        let pair = LanguageDetector.resolveLanguagePair(
            for: query,
            preferredSource: vm.settings.sourceLanguage,
            preferredTarget: vm.settings.targetLanguage
        )
        let seeded = TranslationResult(
            translatedText: "机缘巧合",
            detectedSourceLanguage: pair.source.shortLabel,
            resolvedTargetLanguage: pair.target,
            dictionaryEntries: [DictionaryEntry(partOfSpeech: "n.", meanings: ["意外发现珍奇事物的运气", "机缘巧合"])],
            engineLabel: "Google 翻译",
            latencyMs: 185
        )
        vm.cacheTranslation(seeded, for: query, sourceLanguage: pair.source, targetLanguage: pair.target)

        vm.translate(text: "  \(query)  ", respectExplicitSource: true)

        XCTAssertFalse(vm.isTranslating)
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.translatedText, "机缘巧合")
        XCTAssertEqual(vm.latencyMs, 0)
        XCTAssertEqual(vm.dictionaryEntries.count, 1)
        XCTAssertEqual(vm.dictionaryEntries.first?.partOfSpeech, "n.")
        XCTAssertEqual(vm.engineLabel, "Google 翻译")
        XCTAssertEqual(vm.resolvedTargetLanguage, pair.target)
    }

    // MARK: - 预编译正则结构化输出边界与微基准测试

    func testPrecompiledRegexStructuredOutputEdgeCases() {
        let raw = """
        **奔跑**
        - v. 奔跑；冲刺；运转；经营；持续；多余项应截断
        • 名詞：跑步、赛跑
        * **부사**：迅速地
        """
        let parsed = OpenAICompatibleService.parseStructuredOutput(raw, isWordLike: true)
        XCTAssertEqual(parsed.primaryText, "奔跑")
        XCTAssertEqual(parsed.entries.count, 3)
        XCTAssertEqual(parsed.entries[0].partOfSpeech, "v.")
        XCTAssertEqual(parsed.entries[0].meanings.count, 5)
        XCTAssertEqual(parsed.entries[1].partOfSpeech, "n.")
        XCTAssertEqual(parsed.entries[1].meanings, ["跑步", "赛跑"])
        XCTAssertEqual(parsed.entries[2].partOfSpeech, "adv.")
        XCTAssertEqual(parsed.entries[2].meanings, ["迅速地"])

        // 非词典多行文本应保留全文而非丢弃后续行
        let nonDict = "第一行译文\n第二行补充句"
        let fallback = OpenAICompatibleService.parseStructuredOutput(nonDict, isWordLike: true)
        XCTAssertEqual(fallback.primaryText, "第一行译文\n第二行补充句")
        XCTAssertTrue(fallback.entries.isEmpty)
    }

    func testPerformanceMicroBenchmarkCacheHitAndRegexParsing() {
        var cache = TranslationLRUCache(capacity: 200)
        let key = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "Liquid Glass")
        let result = TranslationResult(
            translatedText: "液态玻璃",
            detectedSourceLanguage: "EN",
            resolvedTargetLanguage: .zhCN,
            dictionaryEntries: [DictionaryEntry(partOfSpeech: "n.", meanings: ["液态玻璃"])],
            engineLabel: "Google 翻译",
            latencyMs: 90
        )
        for i in 0..<200 {
            let k = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "word-\(i)")
            cache.insert(result, for: k)
        }
        cache.insert(result, for: key)

        let clock = ContinuousClock()
        let cacheStart = clock.now
        var hits = 0
        for _ in 0..<10_000 {
            if cache.value(for: key) != nil { hits += 1 }
        }
        let cacheElapsed = cacheStart.duration(to: clock.now)
        let cacheMs = Double(cacheElapsed.components.seconds) * 1000.0
            + Double(cacheElapsed.components.attoseconds) / 1e15
        XCTAssertEqual(hits, 10_000)
        XCTAssertLessThan(cacheMs, 250.0)

        let sample = """
        你好
        感叹词：你好！；喂！
        n.: 问候；打招呼；致意
        """
        let parseStart = clock.now
        var parsedCount = 0
        for _ in 0..<1_000 {
            let out = OpenAICompatibleService.parseStructuredOutput(sample, isWordLike: true)
            if out.entries.count == 2 { parsedCount += 1 }
        }
        let parseElapsed = parseStart.duration(to: clock.now)
        let parseMs = Double(parseElapsed.components.seconds) * 1000.0
            + Double(parseElapsed.components.attoseconds) / 1e15
        XCTAssertEqual(parsedCount, 1_000)
        XCTAssertLessThan(parseMs, 500.0)

        print(String(
            format: "[MiroBench] LRU 10,000 hits: %.2f ms (%.3f us/hit) | Regex 1,000 parses: %.2f ms (%.3f us/parse)",
            cacheMs, (cacheMs * 1000.0) / 10_000.0,
            parseMs, (parseMs * 1000.0) / 1_000.0
        ))
    }

    // MARK: - 设置窗口唤醒优先级与关闭恢复主面板路由测试

    func testWindowRouterRestoresMainPanelOnceWhenOpenedFromMainPanel() {
        var router = WindowPresentationRouter()

        router.openSettings(fromMainPanel: true, isSettingsVisible: false)
        XCTAssertTrue(router.shouldRestoreMainPanelOnSettingsClose)
        XCTAssertEqual(router.wakeTarget(isSettingsVisible: true), .focusSettings)
        XCTAssertEqual(router.reopenTarget(isSettingsVisible: true), .focusSettings)

        XCTAssertTrue(router.settingsDidClose())
        XCTAssertFalse(router.shouldRestoreMainPanelOnSettingsClose)
        XCTAssertFalse(router.settingsDidClose())
    }

    func testWindowRouterDoesNotRestoreMainPanelWhenOpenedFromMenuWhilePanelHidden() {
        var router = WindowPresentationRouter()

        router.openSettings(fromMainPanel: false, isSettingsVisible: false)
        XCTAssertFalse(router.shouldRestoreMainPanelOnSettingsClose)
        XCTAssertEqual(router.wakeTarget(isSettingsVisible: true), .focusSettings)
        XCTAssertEqual(router.reopenTarget(isSettingsVisible: true), .focusSettings)

        XCTAssertFalse(router.settingsDidClose())
    }

    func testWindowRouterPreservesRestoreFlagWhenReopeningAlreadyVisibleSettings() {
        var router = WindowPresentationRouter()

        router.openSettings(fromMainPanel: true, isSettingsVisible: false)
        // 设置窗口已显示时再次触发 ⌘,，主面板已隐藏但仍应保留恢复标记
        router.openSettings(fromMainPanel: false, isSettingsVisible: true)
        XCTAssertTrue(router.shouldRestoreMainPanelOnSettingsClose)
        XCTAssertEqual(router.wakeTarget(isSettingsVisible: true), .focusSettings)

        XCTAssertTrue(router.settingsDidClose())
        XCTAssertFalse(router.settingsDidClose())
    }

    func testWindowRouterRoutesWakeAndReopenToMainPanelWhenSettingsClosed() {
        let router = WindowPresentationRouter()

        XCTAssertEqual(router.wakeTarget(isSettingsVisible: false), .toggleMainPanel)
        XCTAssertEqual(router.reopenTarget(isSettingsVisible: false), .showMainPanel)
        XCTAssertEqual(router.wakeTarget(isSettingsVisible: true), .focusSettings)
        XCTAssertEqual(router.reopenTarget(isSettingsVisible: true), .focusSettings)
    }
}
