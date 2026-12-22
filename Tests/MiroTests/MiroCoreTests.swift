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

        // 确认 .system 及全部 8 种具体语言通过安全 resourceBundle 加载均无缺失键，且所有 tooltip 键均已真实本地化
        XCTAssertTrue(L10n.missingKeys(for: .system).isEmpty)
        let tooltipKeys: [L10nKey] = [
            .tooltipPin, .tooltipUnpin, .tooltipSettings, .tooltipClose,
            .tooltipSwitchEngine, .tooltipSwitchSource, .tooltipSwitchTarget, .tooltipSwapLanguages,
            .tooltipClickEdit, .tooltipCopySource, .tooltipCopyTarget, .tooltipSpeakSource, .tooltipSpeakTarget
        ]
        for language in AppLanguage.concreteLanguages {
            for key in tooltipKeys {
                let value = L10n.text(key, language: language)
                XCTAssertNotEqual(
                    value,
                    key.rawValue,
                    "Tooltip key \(key.rawValue) fell back to rawValue for \(language.rawValue)"
                )
            }
        }
    }

    // MARK: - 翻译 LRU 缓存大小上限与边界测试

    func testTranslationLRUCacheEnforcesSizeCeilingAndEvictsNormally() {
        var cache = TranslationLRUCache(capacity: 2)

        func makeResult(_ text: String) -> TranslationResult {
            TranslationResult(
                translatedText: text,
                detectedSourceLanguage: "EN",
                resolvedTargetLanguage: .zhCN,
                dictionaryEntries: [],
                engineLabel: "Google 翻译",
                latencyMs: 60
            )
        }

        // 恰好命中上限（4000 原文字符 / 8000 译文字符）允许写入缓存
        let exactSourceKey = TranslationCacheKey(
            engine: .free,
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            sourceText: String(repeating: "a", count: TranslationLRUCache.maxSourceTextLength)
        )
        let exactTranslatedResult = makeResult(String(repeating: "译", count: TranslationLRUCache.maxTranslatedTextLength))
        cache.insert(exactTranslatedResult, for: exactSourceKey)
        XCTAssertEqual(cache.count, 1)
        XCTAssertEqual(cache.value(for: exactSourceKey)?.translatedText.count, TranslationLRUCache.maxTranslatedTextLength)

        // 原文超过 4000 字符应直接跳过，不写入也不触发淘汰
        let oversizedSourceKey = TranslationCacheKey(
            engine: .free,
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            sourceText: String(repeating: "b", count: TranslationLRUCache.maxSourceTextLength + 1)
        )
        cache.insert(makeResult("短译文"), for: oversizedSourceKey)
        XCTAssertEqual(cache.count, 1)
        XCTAssertNil(cache.value(for: oversizedSourceKey))

        // 译文超过 8000 字符应直接跳过，不写入也不触发淘汰
        let normalKey = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "normal")
        let oversizedTargetResult = makeResult(String(repeating: "长", count: TranslationLRUCache.maxTranslatedTextLength + 1))
        cache.insert(oversizedTargetResult, for: normalKey)
        XCTAssertEqual(cache.count, 1)
        XCTAssertNil(cache.value(for: normalKey))

        // 正常条目仍按容量上限与 LRU 策略缓存与淘汰
        cache.insert(makeResult("正常译文"), for: normalKey)
        XCTAssertEqual(cache.count, 2)
        // 访问 exactSourceKey 使其成为最新，再插入第三个正常条目时应淘汰 normalKey
        XCTAssertNotNil(cache.value(for: exactSourceKey))
        let thirdKey = TranslationCacheKey(engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, sourceText: "third")
        cache.insert(makeResult("第三条"), for: thirdKey)
        XCTAssertEqual(cache.count, 2)
        XCTAssertNil(cache.value(for: normalKey))
        XCTAssertNotNil(cache.value(for: exactSourceKey))
        XCTAssertEqual(cache.value(for: thirdKey)?.translatedText, "第三条")
    }

    // MARK: - TranslationViewModel 缓存键隔离、状态复位与语种标签回归测试

    @MainActor
    func testTranslationViewModelCacheKeyDistinguishesSourceModeAndCustomModelMetadata() {
        let settings = AppSettings.shared
        let configURL = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("Miro/config.json")
        let originalConfigData = try? Data(contentsOf: configURL)
        let savedEngine = settings.selectedEngine
        let savedFreeProvider = settings.freeProvider
        let savedSource = settings.sourceLanguage
        let savedTarget = settings.targetLanguage
        let savedCustomized = settings.hasUserCustomizedTargetLanguage
        let savedModels = settings.customModels
        defer {
            settings.customModels = savedModels
            settings.selectedEngine = savedEngine
            settings.freeProvider = savedFreeProvider
            settings.sourceLanguage = savedSource
            settings.targetLanguage = savedTarget
            settings.hasUserCustomizedTargetLanguage = savedCustomized
            if let originalConfigData {
                try? originalConfigData.write(to: configURL, options: .atomic)
            }
        }

        let vm = TranslationViewModel(settings: settings)
        vm.clearCache()

        // 1. .auto 与显式源语种必须生成不同缓存键
        let autoKey = vm.makeCacheKey(
            for: "Hello",
            engine: .free,
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        let explicitKey = vm.makeCacheKey(
            for: "Hello",
            engine: .free,
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .en
        )
        XCTAssertNotEqual(autoKey, explicitKey)
        XCTAssertNotEqual(autoKey.variant, explicitKey.variant)

        // 2. .custom(id) 按 UUID 查找目标模型（而非误读 activeCustomModel）
        let modelA = CustomModelConfig(
            name: "Model Alpha",
            baseURL: "https://alpha.example.com/v1",
            apiKey: "key-a",
            model: "alpha-1",
            systemPrompt: "Prompt A",
            temperature: 0.2
        )
        let modelB = CustomModelConfig(
            name: "Model Beta",
            baseURL: "https://beta.example.com/v1",
            apiKey: "key-b",
            model: "beta-2",
            systemPrompt: "Prompt B",
            temperature: 0.5
        )
        settings.customModels = [modelA, modelB]
        settings.selectedEngine = .custom(modelA.id) // activeCustomModel == modelA

        let keyA = vm.makeCacheKey(
            for: "Serendipity",
            engine: .custom(modelA.id),
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        let keyB = vm.makeCacheKey(
            for: "Serendipity",
            engine: .custom(modelB.id),
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        XCTAssertNotEqual(keyA, keyB)
        XCTAssertTrue(keyB.variant.contains("Model Beta"))
        XCTAssertTrue(keyB.variant.contains("beta-2"))
        XCTAssertTrue(keyB.variant.contains("Prompt B"))
        XCTAssertFalse(keyB.variant.contains("Model Alpha"))

        let missingKey = vm.makeCacheKey(
            for: "Serendipity",
            engine: .custom(UUID()),
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        XCTAssertTrue(missingKey.variant.contains("custom-missing:"))
        XCTAssertFalse(missingKey.variant.contains("Model Alpha"))

        // 3. 修改 systemPrompt 或 name 后缓存键必须变化
        var promptUpdatedB = modelB
        promptUpdatedB.systemPrompt = "Strict technical translator"
        settings.updateModel(promptUpdatedB)
        let keyBAfterPrompt = vm.makeCacheKey(
            for: "Serendipity",
            engine: .custom(modelB.id),
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        XCTAssertNotEqual(keyBAfterPrompt, keyB)

        var nameUpdatedB = promptUpdatedB
        nameUpdatedB.name = "Model Beta Pro"
        settings.updateModel(nameUpdatedB)
        let keyBAfterName = vm.makeCacheKey(
            for: "Serendipity",
            engine: .custom(modelB.id),
            sourceLanguage: .en,
            targetLanguage: .zhCN,
            requestedSource: .auto
        )
        XCTAssertNotEqual(keyBAfterName, keyBAfterPrompt)

        // 4. freeProvider == .auto 下，降级结果（isFallback == true）不应污染缓存
        settings.selectedEngine = .free
        settings.freeProvider = .auto
        let fallbackResult = TranslationResult(
            translatedText: "降级译文",
            detectedSourceLanguage: "EN",
            resolvedTargetLanguage: .zhCN,
            dictionaryEntries: [],
            engineLabel: "MyMemory",
            latencyMs: 210,
            isFallback: true
        )
        vm.cacheTranslation(fallbackResult, for: "fallback-probe", engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, requestedSource: .auto)
        XCTAssertNil(vm.cachedTranslation(for: "fallback-probe", engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, requestedSource: .auto))
    }

    @MainActor
    func testTranslationViewModelClearResetsLastTranslatedSourceAndSpeechLabelRespectsExplicitSource() {
        let settings = AppSettings.shared
        let configURL = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("Miro/config.json")
        let originalConfigData = try? Data(contentsOf: configURL)
        let savedEngine = settings.selectedEngine
        let savedSource = settings.sourceLanguage
        let savedTarget = settings.targetLanguage
        let savedCustomized = settings.hasUserCustomizedTargetLanguage
        defer {
            settings.selectedEngine = savedEngine
            settings.sourceLanguage = savedSource
            settings.targetLanguage = savedTarget
            settings.hasUserCustomizedTargetLanguage = savedCustomized
            if let originalConfigData {
                try? originalConfigData.write(to: configURL, options: .atomic)
            }
        }

        settings.selectedEngine = .free
        settings.sourceLanguage = .auto
        settings.targetLanguage = .zhCN
        settings.hasUserCustomizedTargetLanguage = true

        let vm = TranslationViewModel(settings: settings)
        vm.clearCache()

        let seeded = TranslationResult(
            translatedText: "机缘巧合",
            detectedSourceLanguage: "EN",
            resolvedTargetLanguage: .zhCN,
            dictionaryEntries: [],
            engineLabel: "Google 翻译",
            latencyMs: 95
        )
        vm.cacheTranslation(seeded, for: "Serendipity", engine: .free, sourceLanguage: .en, targetLanguage: .zhCN, requestedSource: .auto)

        vm.translate(text: "Serendipity", respectExplicitSource: true)
        XCTAssertEqual(vm.lastTranslatedSourceText, "Serendipity")
        XCTAssertEqual(vm.translatedText, "机缘巧合")

        // clear() 必须清空 lastTranslatedSourceText 与输出状态
        vm.clear()
        XCTAssertEqual(vm.lastTranslatedSourceText, "")
        XCTAssertEqual(vm.sourceText, "")
        XCTAssertEqual(vm.translatedText, "")
        XCTAssertNil(vm.latencyMs)

        // speechShortLabel(for: .source) 在显式指定 sourceLanguage 时必须优先遵循 settings.sourceLanguage
        vm.sourceText = "Serendipity"
        vm.detectedSourceLanguage = "EN"
        settings.sourceLanguage = .auto
        XCTAssertEqual(vm.speechShortLabel(for: .source), TargetLanguage.en.shortLabel)

        settings.sourceLanguage = .fr
        XCTAssertEqual(vm.speechShortLabel(for: .source), TargetLanguage.fr.shortLabel)

        settings.sourceLanguage = .ja
        XCTAssertEqual(vm.speechShortLabel(for: .source), TargetLanguage.ja.shortLabel)

        // 当 respectExplicitSource == false 且输入新文本时，自动将遗留显式源语言复位为 .auto 并命中缓存
        vm.translate(text: "Serendipity", respectExplicitSource: false)
        XCTAssertEqual(settings.sourceLanguage, .auto)
        XCTAssertEqual(vm.translatedText, "机缘巧合")
        XCTAssertEqual(vm.latencyMs, 0)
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

    // MARK: - 自动更新版本比较、资产挑选与 SHA-256 校验测试

    func testUpdateVersionComparatorHandlesSemVerAndPrerelease() {
        XCTAssertEqual(UpdateVersionComparator.normalize(" v1.2.3 "), "1.2.3")
        XCTAssertTrue(UpdateVersionComparator.isNewer("v1.0.1", than: "1.0.0"))
        XCTAssertTrue(UpdateVersionComparator.isNewer("v1.0.10", than: "1.0.2"))
        XCTAssertTrue(UpdateVersionComparator.isNewer("2.0.0", than: "1.9.9"))
        XCTAssertTrue(UpdateVersionComparator.isNewer("1.1", than: "1.0.9"))
        XCTAssertFalse(UpdateVersionComparator.isNewer("v1.0.0", than: "1.0.0"))
        XCTAssertFalse(UpdateVersionComparator.isNewer("1.0.0", than: "1.0.1"))
        XCTAssertTrue(UpdateVersionComparator.isNewer("1.0.0", than: "1.0.0-beta.1"))
        XCTAssertFalse(UpdateVersionComparator.isNewer("1.0.0-beta.1", than: "1.0.0"))
    }

    func testUpdateCandidateSelectsPreferredArm64ZipAndChecksumManifest() {
        let release = GitHubReleasePayload(
            tagName: "v1.1.0",
            name: "Miro 1.1.0",
            body: "  - Added auto updater  ",
            htmlURL: URL(string: "https://github.com/xhornleo/Miro/releases/tag/v1.1.0")!,
            draft: false,
            prerelease: false,
            assets: [
                GitHubReleaseAsset(
                    name: "Miro-1.1.0-macOS-arm64.dmg",
                    browserDownloadURL: URL(string: "https://example.com/Miro.dmg")!,
                    size: 2_400_000
                ),
                GitHubReleaseAsset(
                    name: "Miro-1.1.0-macOS-arm64.zip",
                    browserDownloadURL: URL(string: "https://example.com/Miro.zip")!,
                    size: 2_100_000
                ),
                GitHubReleaseAsset(
                    name: "SHA256SUMS.txt",
                    browserDownloadURL: URL(string: "https://example.com/SHA256SUMS.txt")!,
                    size: 186
                )
            ]
        )

        let candidate = UpdateCandidate.from(release: release)
        XCTAssertNotNil(candidate)
        XCTAssertEqual(candidate?.version, "1.1.0")
        XCTAssertEqual(candidate?.zipAsset.name, "Miro-1.1.0-macOS-arm64.zip")
        XCTAssertEqual(candidate?.checksumAsset?.name, "SHA256SUMS.txt")
        XCTAssertEqual(candidate?.releaseNotes, "- Added auto updater")

        let draftRelease = GitHubReleasePayload(
            tagName: "v1.2.0",
            name: nil,
            body: nil,
            htmlURL: URL(string: "https://github.com/xhornleo/Miro/releases/tag/v1.2.0")!,
            draft: true,
            prerelease: false,
            assets: release.assets
        )
        XCTAssertNil(UpdateCandidate.from(release: draftRelease))
    }

    func testUpdateChecksumVerifierParsesManifestAndComputesFileSHA256() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("miro-sha256-test-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try Data("miro-update-payload".utf8).write(to: tempURL)
        let actualHash = try UpdateChecksumVerifier.sha256Hex(ofFileAt: tempURL)
        XCTAssertEqual(actualHash.count, 64)

        let manifest = """
        aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  Miro-1.1.0-macOS-arm64.dmg
        \(actualHash.uppercased()) *Miro-1.1.0-macOS-arm64.zip
        """
        let parsed = UpdateChecksumVerifier.expectedSHA256(
            forFileName: "Miro-1.1.0-macOS-arm64.zip",
            in: manifest
        )
        XCTAssertEqual(parsed, actualHash)
        XCTAssertNil(UpdateChecksumVerifier.expectedSHA256(forFileName: "missing.zip", in: manifest))
    }

    func testAccessibilityReconcilerTurnsOffOrbAndPromptsAfterUpdateWhenPermissionReset() {
        // 场景 1：更新前开启了划词浮标，更新后系统重置辅助功能权限 -> 强制关闭开关 + 显示重授权提醒 + 自动打开快捷键设置页
        let afterUpdateReset = AccessibilityPermissionReconciler.reconcile(
            hasAccessibility: false,
            currentSelectionOrbEnabled: true,
            pendingPostUpdateCheck: true,
            existingNotice: false
        )
        XCTAssertEqual(afterUpdateReset, AccessibilityReconcileResult(
            nextSelectionOrbEnabled: false,
            nextNeedsReenableNotice: true,
            shouldOpenShortcutsSettings: true
        ))

        // 场景 2：常规启动且未授权（含首次安装或手动撤销）-> 强制关闭开关，不弹更新提醒弹窗
        let coldLaunchNoAX = AccessibilityPermissionReconciler.reconcile(
            hasAccessibility: false,
            currentSelectionOrbEnabled: true,
            pendingPostUpdateCheck: false,
            existingNotice: false
        )
        XCTAssertEqual(coldLaunchNoAX, AccessibilityReconcileResult(
            nextSelectionOrbEnabled: false,
            nextNeedsReenableNotice: false,
            shouldOpenShortcutsSettings: false
        ))

        // 场景 3：用户重新在系统设置勾选 Miro 辅助功能后 -> 清除提醒，保留用户当前开关状态
        let restoredAX = AccessibilityPermissionReconciler.reconcile(
            hasAccessibility: true,
            currentSelectionOrbEnabled: false,
            pendingPostUpdateCheck: true,
            existingNotice: true
        )
        XCTAssertEqual(restoredAX, AccessibilityReconcileResult(
            nextSelectionOrbEnabled: false,
            nextNeedsReenableNotice: false,
            shouldOpenShortcutsSettings: false
        ))

        // 场景 4：权限正常且原本开启 -> 原样保持开启
        let healthy = AccessibilityPermissionReconciler.reconcile(
            hasAccessibility: true,
            currentSelectionOrbEnabled: true,
            pendingPostUpdateCheck: false,
            existingNotice: false
        )
        XCTAssertEqual(healthy, AccessibilityReconcileResult(
            nextSelectionOrbEnabled: true,
            nextNeedsReenableNotice: false,
            shouldOpenShortcutsSettings: false
        ))
    }

    func testSelectionGestureEvaluatorSupportsMultiClickLongDragShiftClickAndScrollNoiseFilter() {
        // 双击 / 三击均识别为 multiClick
        XCTAssertEqual(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 2, dragDistance: 0, duration: 0.02, hasDisallowedModifiers: false, hasShiftModifier: false),
            .multiClick
        )
        XCTAssertEqual(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 3, dragDistance: 1, duration: 0.02, hasDisallowedModifiers: false, hasShiftModifier: false),
            .multiClick
        )
        // 短词快划（8pt / 20ms）与慢速长句划选（8s）均应放行
        XCTAssertEqual(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 1, dragDistance: 8, duration: 0.02, hasDisallowedModifiers: false, hasShiftModifier: false),
            .drag
        )
        XCTAssertEqual(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 1, dragDistance: 160, duration: 8.5, hasDisallowedModifiers: false, hasShiftModifier: false),
            .drag
        )
        // Shift+单击扩展选区放行；普通单击与带 Cmd 修饰键拦截
        XCTAssertEqual(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 1, dragDistance: 0, duration: 0.01, hasDisallowedModifiers: false, hasShiftModifier: true),
            .shiftRangeClick
        )
        XCTAssertNil(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 1, dragDistance: 2, duration: 0.1, hasDisallowedModifiers: false, hasShiftModifier: false)
        )
        XCTAssertNil(
            SelectionGestureEvaluator.classifyMouseUp(clickCount: 1, dragDistance: 40, duration: 0.3, hasDisallowedModifiers: true, hasShiftModifier: false)
        )

        // 验真期间忽略触控板微抖动与惯性微滚，仅在明确主动滚动时取消
        XCTAssertFalse(SelectionGestureEvaluator.shouldDismissOnScroll(deltaX: 0, deltaY: 2.5, isOrbVisible: false, isMomentumPhase: false))
        XCTAssertFalse(SelectionGestureEvaluator.shouldDismissOnScroll(deltaX: 0, deltaY: 20, isOrbVisible: false, isMomentumPhase: true))
        XCTAssertTrue(SelectionGestureEvaluator.shouldDismissOnScroll(deltaX: 0, deltaY: 16, isOrbVisible: false, isMomentumPhase: false))
        // 浮标显示中，微小 1~3px 抖动不误关，明显滚动关闭
        XCTAssertFalse(SelectionGestureEvaluator.shouldDismissOnScroll(deltaX: 1, deltaY: 2, isOrbVisible: true, isMomentumPhase: false))
        XCTAssertTrue(SelectionGestureEvaluator.shouldDismissOnScroll(deltaX: 0, deltaY: 6, isOrbVisible: true, isMomentumPhase: false))

        // 双击需预留三击窗口（260~380ms），避免打断连续三击选整句；三击与拖拽保持即时响应
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .drag, clickCount: 1, doubleClickInterval: 0.5), 25)
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .shiftRangeClick, clickCount: 1, doubleClickInterval: 0.5), 25)
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .multiClick, clickCount: 2, doubleClickInterval: 0.5), 340)
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .multiClick, clickCount: 2, doubleClickInterval: 0.2), 260)
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .multiClick, clickCount: 2, doubleClickInterval: 1.0), 380)
        XCTAssertEqual(SelectionGestureEvaluator.verificationDelayMilliseconds(for: .multiClick, clickCount: 3, doubleClickInterval: 0.5), 35)
    }

    // MARK: - 本地词典音标解析与单词过滤测试

    func testLocalPhoneticLookupParsesBilingualAndSingleIPADefinitions() {
        let bilingual = "serendipity | BrE ˌsɛr(ə)nˈdɪpɪti, AmE ˌsɛrənˈdɪpədi | noun formal 机缘凑巧"
        XCTAssertEqual(
            LocalPhoneticLookup.parseAppleDictionaryPhonetic(from: bilingual),
            PhoneticInfo(uk: "ˌsɛr(ə)nˈdɪpɪti", us: "ˌsɛrənˈdɪpədi", general: nil)
        )

        let multiVariant = "schedule | BrE ˈʃɛdjuːl, ˈskɛdjuːl, AmE ˈskɛˌdʒul, ˈskɛdʒəl | A. noun"
        XCTAssertEqual(
            LocalPhoneticLookup.parseAppleDictionaryPhonetic(from: multiVariant),
            PhoneticInfo(uk: "ˈʃɛdjuːl", us: "ˈskɛˌdʒul", general: nil)
        )

        let singleIPA = "hello | həˈloʊ | exclamation used as a greeting"
        XCTAssertEqual(
            LocalPhoneticLookup.parseAppleDictionaryPhonetic(from: singleIPA),
            PhoneticInfo(uk: nil, us: nil, general: "həˈloʊ")
        )

        XCTAssertNil(LocalPhoneticLookup.parseAppleDictionaryPhonetic(from: "Bonjour An Apple technology without pipes"))

        // 合法英语单词 / 连字符复合词放行，句子与数字拦截
        XCTAssertTrue(LocalPhoneticLookup.isEligibleEnglishWord("Serendipity"))
        XCTAssertTrue(LocalPhoneticLookup.isEligibleEnglishWord("well-known"))
        XCTAssertFalse(LocalPhoneticLookup.isEligibleEnglishWord("hello world"))
        XCTAssertFalse(LocalPhoneticLookup.isEligibleEnglishWord("12345"))
        XCTAssertFalse(LocalPhoneticLookup.isEligibleEnglishWord("你好"))
    }

    func testGoogleTransliterationExtractsBothSourceAndTargetAndSkipsLongSentences() {
        let rows: [Any] = [
            ["幽灵", "ghost", NSNull(), NSNull(), 10],
            [NSNull(), NSNull(), "Yōulíng", "ɡōst"]
        ]
        XCTAssertEqual(
            FreeTranslateService.extractGoogleTransliteration(from: rows, column: 2, original: "幽灵"),
            "Yōulíng"
        )
        XCTAssertEqual(
            FreeTranslateService.extractGoogleTransliteration(from: rows, column: 3, original: "ghost"),
            "ɡōst"
        )
        // 与原文相同或超过 16 字/带句末标点的整句不展示注音
        let identicalRows: [Any] = [[NSNull(), NSNull(), "bonjour", "bonjour"]]
        XCTAssertNil(FreeTranslateService.extractGoogleTransliteration(from: identicalRows, column: 2, original: "bonjour"))
        XCTAssertNil(FreeTranslateService.extractGoogleTransliteration(from: rows, column: 2, original: "今天天气很好，我们出去散步吧。"))
    }

    @MainActor
    func testNativeLanguageDrivesPrimarySpeechSideForGlobalUsers() {
        let vm = TranslationViewModel()
        let settings = vm.settings
        let savedNative = settings.nativeLanguage
        let savedSource = settings.sourceLanguage
        let savedTarget = settings.targetLanguage
        let savedCustomized = settings.hasUserCustomizedTargetLanguage
        defer {
            settings.nativeLanguage = savedNative
            settings.sourceLanguage = savedSource
            if savedCustomized {
                settings.setUserTargetLanguage(savedTarget)
            } else {
                settings.setUserTargetLanguage(.auto)
            }
        }

        settings.sourceLanguage = .auto
        vm.sourceText = "ghost"
        vm.detectedSourceLanguage = "EN"
        vm.resolvedTargetLanguage = .zhCN

        // 中文母语用户：ghost(EN) -> 幽灵(ZH) 优先外语源文侧（英文音标/朗读）
        settings.nativeLanguage = .zhCN
        XCTAssertEqual(vm.primarySpeechSide, .source)

        // 英文母语用户：ghost(EN) -> 幽灵(ZH) 优先外语译文侧（中文拼音/朗读）
        settings.nativeLanguage = .en
        XCTAssertEqual(vm.primarySpeechSide, .target)

        // 日语母语用户：ありがとう(JA) -> 谢谢(ZH) 优先外语译文侧
        settings.nativeLanguage = .ja
        vm.sourceText = "ありがとう"
        vm.detectedSourceLanguage = "JA"
        vm.resolvedTargetLanguage = .zhCN
        XCTAssertEqual(vm.primarySpeechSide, .target)
    }

    func testEnhancedAccessibilityDetectionCoversAntigravityAndArbitraryElectronOrCEFApps() {
        XCTAssertTrue(AXHelper.isLikelyChromiumOrElectronBundle(bundleID: "com.google.antigravity"))
        XCTAssertTrue(AXHelper.isLikelyChromiumOrElectronBundle(bundleID: "com.google.Chrome"))
        XCTAssertFalse(AXHelper.isLikelyChromiumOrElectronBundle(bundleID: "com.apple.Safari"))
        XCTAssertTrue(AXHelper.isLikelyChromiumOrElectronBundle(
            bundleID: "com.acme.custom-desktop-app",
            frameworkNames: ["Electron Framework.framework", "Mantle.framework"]
        ))
        XCTAssertTrue(AXHelper.isLikelyChromiumOrElectronBundle(
            bundleID: "com.acme.cef-reader",
            frameworkNames: ["Chromium Embedded Framework.framework"]
        ))
        XCTAssertTrue(AXHelper.isLikelyChromiumOrElectronBundle(
            bundleID: "com.acme.webview-app",
            frameworkNames: ["Acme Helper (Renderer).app"]
        ))
        XCTAssertFalse(AXHelper.isLikelyChromiumOrElectronBundle(
            bundleID: "com.apple.Notes",
            frameworkNames: ["AppKit.framework"]
        ))
        XCTAssertFalse(AXHelper.isLikelyChromiumOrElectronBundle(bundleID: "com.apple.finder"))
    }

    func testSelectionVerificationWaitAllowsInactiveWindowActivationAndRejectsMidWaitAppSwitch() {
        let ignored: Set<String> = ["com.apple.finder"]
        let ownPID: pid_t = 100
        let agyPID: pid_t = 200
        let safariPID: pid_t = 300

        // 从 Miro 或其他非激活窗口直接双击 Antigravity：点击瞬时前台仍是 Miro，等待后已切到 AGY -> 放行
        XCTAssertTrue(SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
            isMiroActive: false,
            ownPID: ownPID,
            clickedWindowPID: agyPID,
            initialFrontPID: ownPID,
            currentFrontPID: agyPID,
            currentFrontBundleID: "com.google.antigravity",
            ignoredBundleIDs: ignored
        ))

        // 从 Safari 直接双击非激活的 Antigravity 窗口：clickedWindowPID == agyPID，等待后前台为 AGY -> 放行
        XCTAssertTrue(SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
            isMiroActive: false,
            ownPID: ownPID,
            clickedWindowPID: agyPID,
            initialFrontPID: safariPID,
            currentFrontPID: agyPID,
            currentFrontBundleID: "com.google.antigravity",
            ignoredBundleIDs: ignored
        ))

        // 双击 Antigravity 后在防抖等待期内切到了 Safari -> 取消
        XCTAssertFalse(SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
            isMiroActive: false,
            ownPID: ownPID,
            clickedWindowPID: agyPID,
            initialFrontPID: agyPID,
            currentFrontPID: safariPID,
            currentFrontBundleID: "com.apple.Safari",
            ignoredBundleIDs: ignored
        ))

        // 等待期内 Miro 自己变活跃或切到了 Finder -> 取消
        XCTAssertFalse(SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
            isMiroActive: true,
            ownPID: ownPID,
            clickedWindowPID: agyPID,
            initialFrontPID: agyPID,
            currentFrontPID: agyPID,
            currentFrontBundleID: "com.google.antigravity",
            ignoredBundleIDs: ignored
        ))
        XCTAssertFalse(SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
            isMiroActive: false,
            ownPID: ownPID,
            clickedWindowPID: 400,
            initialFrontPID: 400,
            currentFrontPID: 400,
            currentFrontBundleID: "com.apple.finder",
            ignoredBundleIDs: ignored
        ))
    }
}
