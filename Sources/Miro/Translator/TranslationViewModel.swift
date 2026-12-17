import AVFoundation
import AppKit
import Foundation
import SwiftUI

private final class SpeechDelegateProxy: NSObject, AVSpeechSynthesizerDelegate {
    var onFinished: (() -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            self?.onFinished?()
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            self?.onFinished?()
        }
    }
}

@MainActor
final class TranslationViewModel: ObservableObject {
    @Published var sourceText: String = ""
    @Published var translatedText: String = ""
    @Published var dictionaryEntries: [DictionaryEntry] = []
    @Published var detectedSourceLanguage: String?
    @Published var resolvedTargetLanguage: TargetLanguage = .zhCN
    @Published var engineLabel: String = ""
    @Published var latencyMs: Int?
    enum SpeechSide: Equatable {
        case source
        case target
    }

    @Published var isTranslating: Bool = false
    @Published var errorMessage: String?
    @Published var copiedSide: SpeechSide? = nil
    @Published var copiedToast: String?
    @Published var speakingSide: SpeechSide? = nil
    @Published var accessibilityHintVisible: Bool = false

    var isSpeaking: Bool { speakingSide != nil }

    /// 智能判定默认优先朗读哪一侧：优先朗读外语那一侧（英译中读原文，中译英读译文）
    var primarySpeechSide: SpeechSide {
        let srcTrimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !srcTrimmed.isEmpty else { return .target }
        if LanguageDetector.isPrimarilyChinese(srcTrimmed) && resolvedTargetLanguage != .zhCN {
            return .target
        }
        return .source
    }

    var secondarySpeechSide: SpeechSide {
        primarySpeechSide == .source ? .target : .source
    }

    func speechShortLabel(for side: SpeechSide) -> String {
        switch side {
        case .source:
            let label = detectedSourceLanguage ?? LanguageDetector.detectLanguageLabel(for: sourceText)
            switch label {
            case "EN", "English": return "EN"
            case "中", "中文": return "中"
            case "日", "日本語": return "日"
            case "韩", "한국어": return "韩"
            case "FR", "Français": return "FR"
            case "DE", "Deutsch": return "DE"
            default:
                return LanguageDetector.detectLanguage(for: sourceText).shortLabel
            }
        case .target:
            return resolvedTargetLanguage.shortLabel
        }
    }

    let settings: AppSettings

    private let freeService = FreeTranslateService()
    private let openAIService = OpenAICompatibleService()
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechDelegate = SpeechDelegateProxy()
    private var currentTask: Task<Void, Never>?
    private var copyFeedbackTask: Task<Void, Never>?
    private var lastTranslatedSourceText: String = ""

    init(settings: AppSettings? = nil) {
        self.settings = settings ?? AppSettings.shared
        self.speechSynthesizer.delegate = speechDelegate
        self.speechDelegate.onFinished = { [weak self] in
            self?.speakingSide = nil
        }
    }

    func translate(text: String? = nil, respectExplicitSource: Bool = false) {
        if let incoming = text {
            sourceText = incoming
        }

        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        currentTask?.cancel()

        guard !trimmed.isEmpty else {
            translatedText = ""
            dictionaryEntries = []
            detectedSourceLanguage = nil
            errorMessage = nil
            isTranslating = false
            lastTranslatedSourceText = ""
            return
        }

        // 只要输入或划词了新文本，自动恢复源语种为「自动识别」，避免上次手动锁定或交换残留干扰新内容
        if !respectExplicitSource && trimmed != lastTranslatedSourceText && settings.sourceLanguage != .auto {
            settings.sourceLanguage = .auto
        }
        lastTranslatedSourceText = trimmed

        isTranslating = true
        errorMessage = nil
        translatedText = ""
        dictionaryEntries = []
        latencyMs = nil

        let pair = LanguageDetector.resolveLanguagePair(
            for: trimmed,
            preferredSource: settings.sourceLanguage,
            preferredTarget: settings.targetLanguage
        )
        detectedSourceLanguage = pair.source.shortLabel
        resolvedTargetLanguage = pair.target

        let engine = settings.selectedEngine
        let source = settings.sourceLanguage
        let target = pair.target
        let freePref = settings.freeProvider
        let customModel = settings.activeCustomModel

        currentTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result: TranslationResult
                switch engine {
                case .free:
                    result = try await self.freeService.translate(
                        text: trimmed,
                        source: source,
                        target: target,
                        preference: freePref
                    )
                case .custom:
                    guard let modelConfig = customModel else {
                        result = try await self.freeService.translate(
                            text: trimmed,
                            source: source,
                            target: target,
                            preference: freePref
                        )
                        break
                    }
                    result = try await self.openAIService.streamTranslate(
                        text: trimmed,
                        source: source == .auto ? pair.source : source,
                        target: target,
                        config: modelConfig
                    ) { [weak self] partialText, partialEntries in
                        guard let self, !Task.isCancelled else { return }
                        self.translatedText = partialText
                        if !partialEntries.isEmpty {
                            self.dictionaryEntries = partialEntries
                        }
                        self.engineLabel = "\(modelConfig.name) · \(modelConfig.model)"
                    }
                }

                guard !Task.isCancelled else { return }
                self.translatedText = result.translatedText
                self.dictionaryEntries = result.dictionaryEntries
                self.detectedSourceLanguage = result.detectedSourceLanguage
                self.resolvedTargetLanguage = result.resolvedTargetLanguage
                self.engineLabel = result.engineLabel
                self.latencyMs = result.latencyMs
                self.isTranslating = false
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
        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translate()
        }
    }

    func selectSourceLanguage(_ source: TargetLanguage) {
        settings.sourceLanguage = source
        if source != .auto && settings.targetLanguage == source {
            settings.targetLanguage = (source == .zhCN) ? .en : .zhCN
        }
        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translate(respectExplicitSource: true)
        }
    }

    func selectTargetLanguage(_ target: TargetLanguage) {
        settings.targetLanguage = target
        if target != .auto && settings.sourceLanguage == target {
            settings.sourceLanguage = .auto
        }
        if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translate(respectExplicitSource: true)
        }
    }

    /// 快速交换源语言与目标语言；若已有译文，同步将译文切至原文执行一键反向互译
    func swapLanguages() {
        let currentSource: TargetLanguage = settings.sourceLanguage != .auto
            ? settings.sourceLanguage
            : LanguageDetector.inferTargetLanguageEnum(from: detectedSourceLanguage, fallbackText: sourceText)
        let currentTarget: TargetLanguage = resolvedTargetLanguage != .auto
            ? resolvedTargetLanguage
            : (currentSource == .zhCN ? .en : .zhCN)

        settings.sourceLanguage = currentTarget
        settings.targetLanguage = currentSource

        let trimmedTranslated = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTranslated.isEmpty && errorMessage == nil {
            translate(text: trimmedTranslated, respectExplicitSource: true)
        } else if !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            translate(respectExplicitSource: true)
        }
    }

    func clear() {
        currentTask?.cancel()
        sourceText = ""
        translatedText = ""
        dictionaryEntries = []
        detectedSourceLanguage = nil
        errorMessage = nil
        isTranslating = false
        latencyMs = nil
    }

    func copySource() {
        copySnippet(sourceText, side: .source)
    }

    func copyTranslation() {
        copySnippet(translatedText, side: .target)
    }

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
            if let firstCustom = settings.customModels.first {
                selectEngine(.custom(firstCustom.id))
            } else {
                translate()
            }
        case .custom(let currentID):
            if let idx = settings.customModels.firstIndex(where: { $0.id == currentID }),
               idx + 1 < settings.customModels.count {
                selectEngine(.custom(settings.customModels[idx + 1].id))
            } else {
                selectEngine(.free)
            }
        }
    }

    var alternateEngineHint: String? {
        switch settings.selectedEngine {
        case .free:
            return settings.customModels.first?.name
        case .custom:
            return "免费翻译"
        }
    }

    func speak(side: SpeechSide) {
        let text = (side == .source ? sourceText : translatedText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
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

    func speakSource() {
        speak(side: .source)
    }

    func speakTranslation() {
        speak(side: .target)
    }
}
