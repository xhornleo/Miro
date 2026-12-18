import AVFoundation
import AppKit
import Foundation
import SwiftUI

struct TranslationCacheKey: Hashable, Sendable {
    let engine: SelectedEngine
    let sourceLanguage: TargetLanguage
    let targetLanguage: TargetLanguage
    let sourceText: String
    let variant: String

    init(engine: SelectedEngine, sourceLanguage: TargetLanguage, targetLanguage: TargetLanguage, sourceText: String, variant: String = "") {
        self.engine = engine
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.sourceText = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.variant = variant
    }
}

struct TranslationLRUCache {
    let capacity: Int
    private var storage: [TranslationCacheKey: TranslationResult] = [:]
    private var accessOrder: [TranslationCacheKey] = []

    init(capacity: Int = 200) { self.capacity = max(0, capacity) }
    var count: Int { storage.count }

    mutating func value(for key: TranslationCacheKey) -> TranslationResult? {
        guard let result = storage[key] else { return nil }
        touch(key)
        return result
    }

    mutating func insert(_ result: TranslationResult, for key: TranslationCacheKey) {
        guard capacity > 0 else { return }
        if storage[key] != nil {
            storage[key] = result
            touch(key)
            return
        }
        while accessOrder.count >= capacity {
            storage.removeValue(forKey: accessOrder.removeFirst())
        }
        storage[key] = result
        accessOrder.append(key)
    }

    mutating func removeAll() {
        storage.removeAll()
        accessOrder.removeAll()
    }

    private mutating func touch(_ key: TranslationCacheKey) {
        guard accessOrder.last != key, let idx = accessOrder.firstIndex(of: key) else { return }
        accessOrder.remove(at: idx)
        accessOrder.append(key)
    }
}

private final class SpeechDelegateProxy: NSObject, AVSpeechSynthesizerDelegate {
    var onFinished: (() -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.onFinished?() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.onFinished?() }
    }
}

@MainActor
final class TranslationViewModel: ObservableObject {
    enum SpeechSide: Equatable { case source, target }

    @Published var sourceText: String = ""
    @Published var translatedText: String = ""
    @Published var dictionaryEntries: [DictionaryEntry] = []
    @Published var detectedSourceLanguage: String?
    @Published var resolvedTargetLanguage: TargetLanguage = .zhCN
    @Published var engineLabel: String = ""
    @Published var latencyMs: Int?
    @Published var isTranslating: Bool = false
    @Published var errorMessage: String?
    @Published var copiedSide: SpeechSide? = nil
    @Published var copiedToast: String?
    @Published var speakingSide: SpeechSide? = nil
    @Published var accessibilityHintVisible: Bool = false

    let settings: AppSettings
    var translationCache = TranslationLRUCache(capacity: 200)

    private let freeService = FreeTranslateService()
    private let openAIService = OpenAICompatibleService()
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechDelegate = SpeechDelegateProxy()
    private var currentTask: Task<Void, Never>?
    private var copyFeedbackTask: Task<Void, Never>?
    private var lastTranslatedSourceText: String = ""

    private var trimmedSourceText: String { sourceText.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isSpeaking: Bool { speakingSide != nil }

    /// 智能判定默认优先朗读哪一侧：优先朗读外语（非系统母语）那一侧
    var primarySpeechSide: SpeechSide {
        let trimmed = trimmedSourceText
        guard !trimmed.isEmpty else { return .target }
        let systemLang = TargetLanguage.systemPreferred()
        return (LanguageDetector.detectLanguage(for: trimmed) == systemLang && resolvedTargetLanguage != systemLang) ? .target : .source
    }

    var secondarySpeechSide: SpeechSide { primarySpeechSide == .source ? .target : .source }

    var alternateEngineHint: String? {
        switch settings.selectedEngine {
        case .free: return settings.customModels.first?.name
        case .custom: return "免费翻译"
        }
    }

    init(settings: AppSettings? = nil) {
        self.settings = settings ?? AppSettings.shared
        self.speechSynthesizer.delegate = speechDelegate
        self.speechDelegate.onFinished = { [weak self] in self?.speakingSide = nil }
    }

    func speechShortLabel(for side: SpeechSide) -> String {
        switch side {
        case .source: return LanguageDetector.inferTargetLanguageEnum(from: detectedSourceLanguage, fallbackText: sourceText).shortLabel
        case .target: return resolvedTargetLanguage.shortLabel
        }
    }

    func makeCacheKey(for text: String, engine: SelectedEngine? = nil, sourceLanguage: TargetLanguage, targetLanguage: TargetLanguage) -> TranslationCacheKey {
        let activeEngine = engine ?? settings.selectedEngine
        let variant: String
        if case .custom = activeEngine, let model = settings.activeCustomModel {
            variant = "\(model.model)|\(model.baseURL)|\(model.temperature)"
        } else {
            variant = "free:\(settings.freeProvider.rawValue)"
        }
        return TranslationCacheKey(engine: activeEngine, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage, sourceText: text, variant: variant)
    }

    func cacheTranslation(_ result: TranslationResult, for text: String, engine: SelectedEngine? = nil, sourceLanguage: TargetLanguage, targetLanguage: TargetLanguage) {
        translationCache.insert(result, for: makeCacheKey(for: text, engine: engine, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage))
    }

    func cachedTranslation(for text: String, engine: SelectedEngine? = nil, sourceLanguage: TargetLanguage, targetLanguage: TargetLanguage) -> TranslationResult? {
        translationCache.value(for: makeCacheKey(for: text, engine: engine, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage))
    }

    func clearCache() { translationCache.removeAll() }

    private func resetOutputState(clearLatency: Bool = false) {
        translatedText = ""
        dictionaryEntries = []
        detectedSourceLanguage = nil
        errorMessage = nil
        isTranslating = false
        if clearLatency { latencyMs = nil }
    }

    private func applyResult(_ result: TranslationResult, fallbackDetected: String? = nil, latencyOverride: Int? = nil) {
        translatedText = result.translatedText
        dictionaryEntries = result.dictionaryEntries
        detectedSourceLanguage = result.detectedSourceLanguage ?? fallbackDetected
        resolvedTargetLanguage = result.resolvedTargetLanguage
        engineLabel = result.engineLabel
        latencyMs = latencyOverride ?? result.latencyMs
        errorMessage = nil
        isTranslating = false
    }

    func translate(text: String? = nil, respectExplicitSource: Bool = false) {
        if let incoming = text { sourceText = incoming }

        let trimmed = trimmedSourceText
        currentTask?.cancel()

        guard !trimmed.isEmpty else {
            resetOutputState()
            lastTranslatedSourceText = ""
            return
        }

        // 新文本自动恢复源语种为「自动识别」，避免上次手动锁定或交换残留干扰
        if !respectExplicitSource && trimmed != lastTranslatedSourceText && settings.sourceLanguage != .auto {
            settings.sourceLanguage = .auto
        }
        lastTranslatedSourceText = trimmed

        let pair = LanguageDetector.resolveLanguagePair(for: trimmed, preferredSource: settings.sourceLanguage, preferredTarget: settings.targetLanguage)
        let engine = settings.selectedEngine
        let source = settings.sourceLanguage
        let target = pair.target
        let freePref = settings.freeProvider
        let customModel = settings.activeCustomModel
        let cacheKey = makeCacheKey(for: trimmed, engine: engine, sourceLanguage: pair.source, targetLanguage: target)

        if let cached = translationCache.value(for: cacheKey) {
            applyResult(cached, fallbackDetected: pair.source.shortLabel, latencyOverride: 0)
            return
        }

        isTranslating = true
        errorMessage = nil
        translatedText = ""
        dictionaryEntries = []
        latencyMs = nil
        detectedSourceLanguage = pair.source.shortLabel
        resolvedTargetLanguage = pair.target

        currentTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result: TranslationResult
                if case .custom = engine, let modelConfig = customModel {
                    result = try await self.openAIService.streamTranslate(
                        text: trimmed,
                        source: source == .auto ? pair.source : source,
                        target: target,
                        config: modelConfig
                    ) { [weak self] partialText, partialEntries in
                        guard let self, !Task.isCancelled else { return }
                        self.translatedText = partialText
                        if !partialEntries.isEmpty { self.dictionaryEntries = partialEntries }
                        self.engineLabel = "\(modelConfig.name) · \(modelConfig.model)"
                    }
                } else {
                    result = try await self.freeService.translate(text: trimmed, source: source, target: target, preference: freePref)
                }

                guard !Task.isCancelled else { return }
                if !result.translatedText.isEmpty { self.translationCache.insert(result, for: cacheKey) }
                self.applyResult(result)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.isTranslating = false
                self.errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func selectEngine(_ engine: SelectedEngine) {
        settings.selectedEngine = engine
        if !trimmedSourceText.isEmpty { translate() }
    }

    func selectSourceLanguage(_ source: TargetLanguage) {
        settings.sourceLanguage = source
        if source != .auto && settings.targetLanguage == source {
            settings.setUserTargetLanguage(source != .en ? .en : .zhCN)
        }
        if !trimmedSourceText.isEmpty { translate(respectExplicitSource: true) }
    }

    func selectTargetLanguage(_ target: TargetLanguage) {
        settings.setUserTargetLanguage(target)
        if target != .auto && settings.sourceLanguage == target { settings.sourceLanguage = .auto }
        if !trimmedSourceText.isEmpty { translate(respectExplicitSource: true) }
    }

    /// 快速交换源语言与目标语言；若已有译文，同步将译文切至原文执行一键反向互译
    func swapLanguages() {
        let currentSource: TargetLanguage = settings.sourceLanguage != .auto
            ? settings.sourceLanguage
            : LanguageDetector.inferTargetLanguageEnum(from: detectedSourceLanguage, fallbackText: sourceText)
        let currentTarget: TargetLanguage = resolvedTargetLanguage != .auto
            ? resolvedTargetLanguage
            : (currentSource != .en ? .en : TargetLanguage.systemPreferred())

        settings.sourceLanguage = currentTarget
        settings.setUserTargetLanguage(currentSource)

        let trimmedTranslated = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTranslated.isEmpty && errorMessage == nil {
            translate(text: trimmedTranslated, respectExplicitSource: true)
        } else if !trimmedSourceText.isEmpty {
            translate(respectExplicitSource: true)
        }
    }

    func clear() {
        currentTask?.cancel()
        sourceText = ""
        resetOutputState(clearLatency: true)
    }

    func copySource() { copySnippet(sourceText, side: .source) }
    func copyTranslation() { copySnippet(translatedText, side: .target) }

    func copySnippet(_ text: String, side: SpeechSide? = nil, toast: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)

        copiedSide = side
        copiedToast = toast
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.35))
            guard !Task.isCancelled else { return }
            self?.copiedSide = nil
            self?.copiedToast = nil
        }
    }

    /// 快捷切换下一个可用模型（免费 <-> 第三方模型）
    func switchToAlternateEngineIfAvailable() {
        switch settings.selectedEngine {
        case .free:
            if let firstCustom = settings.customModels.first { selectEngine(.custom(firstCustom.id)) } else { translate() }
        case .custom(let currentID):
            if let idx = settings.customModels.firstIndex(where: { $0.id == currentID }), idx + 1 < settings.customModels.count {
                selectEngine(.custom(settings.customModels[idx + 1].id))
            } else {
                selectEngine(.free)
            }
        }
    }

    func speak(side: SpeechSide) {
        let text = (side == .source ? sourceText : translatedText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        if speechSynthesizer.isSpeaking {
            let wasSameSide = (speakingSide == side)
            speechSynthesizer.stopSpeaking(at: .immediate)
            speakingSide = nil
            if wasSameSide { return }
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: LanguageDetector.speechVoiceLanguage(for: text))
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        speakingSide = side
        speechSynthesizer.speak(utterance)
    }

    func speakSource() { speak(side: .source) }
    func speakTranslation() { speak(side: .target) }
}
