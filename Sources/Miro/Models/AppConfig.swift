import AppKit
import Carbon
import Foundation
import SwiftUI

enum TargetLanguage: String, CaseIterable, Codable, Identifiable {
    case auto = "auto", zhCN = "zh-Hans", zhTW = "zh-Hant", en = "en"
    case ja = "ja", ko = "ko", fr = "fr", de = "de", es = "es"
    case pt = "pt", ru = "ru", it = "it", ar = "ar"

    var id: String { rawValue }

    private struct Metadata {
        let displayName: String
        let shortLabel: String
        let googleCode: String
        let promptLanguageName: String
    }

    private static let metadata: [TargetLanguage: Metadata] = [
        .zhCN: .init(displayName: "简体中文", shortLabel: "ZH", googleCode: "zh-CN", promptLanguageName: "Simplified Chinese (简体中文)"),
        .zhTW: .init(displayName: "繁體中文", shortLabel: "TW", googleCode: "zh-TW", promptLanguageName: "Traditional Chinese (繁體中文)"),
        .en: .init(displayName: "English", shortLabel: "EN", googleCode: "en", promptLanguageName: "natural idiomatic English"),
        .ja: .init(displayName: "日本語", shortLabel: "JA", googleCode: "ja", promptLanguageName: "natural idiomatic Japanese (日本語)"),
        .ko: .init(displayName: "한국어", shortLabel: "KO", googleCode: "ko", promptLanguageName: "natural idiomatic Korean (한국어)"),
        .fr: .init(displayName: "Français", shortLabel: "FR", googleCode: "fr", promptLanguageName: "natural idiomatic French (Français)"),
        .de: .init(displayName: "Deutsch", shortLabel: "DE", googleCode: "de", promptLanguageName: "natural idiomatic German (Deutsch)"),
        .es: .init(displayName: "Español", shortLabel: "ES", googleCode: "es", promptLanguageName: "natural idiomatic Spanish (Español)"),
        .pt: .init(displayName: "Português", shortLabel: "PT", googleCode: "pt", promptLanguageName: "natural idiomatic Portuguese (Português)"),
        .ru: .init(displayName: "Русский", shortLabel: "RU", googleCode: "ru", promptLanguageName: "natural idiomatic Russian (Русский)"),
        .it: .init(displayName: "Italiano", shortLabel: "IT", googleCode: "it", promptLanguageName: "natural idiomatic Italian (Italiano)"),
        .ar: .init(displayName: "العربية", shortLabel: "AR", googleCode: "ar", promptLanguageName: "natural idiomatic Arabic (العربية)")
    ]

    private static let localePrefixes: [(String, TargetLanguage)] = [
        ("zh-hant", .zhTW), ("zh-tw", .zhTW), ("zh-hk", .zhTW), ("zh-mo", .zhTW),
        ("zh", .zhCN), ("en", .en), ("ja", .ja), ("ko", .ko), ("fr", .fr),
        ("de", .de), ("es", .es), ("pt", .pt), ("ru", .ru), ("it", .it), ("ar", .ar)
    ]

    /// 根据本地系统首选语言映射默认目标语言
    static func systemPreferred(from preferredLanguages: [String] = Locale.preferredLanguages) -> TargetLanguage {
        for raw in preferredLanguages {
            let lower = raw.lowercased()
            if let match = localePrefixes.first(where: { lower.hasPrefix($0.0) }) {
                return match.1
            }
        }
        return .en
    }

    /// 供「目标语言」下拉选择器使用（排除 auto，聚焦明确目标语种）
    static var concreteLanguages: [TargetLanguage] {
        allCases.filter { $0 != .auto }
    }

    var displayName: String {
        Self.metadata[self]?.displayName ?? L10n.text(.autoDetect, language: AppLanguage.resolvedSystemLanguage)
    }

    @MainActor
    var localizedDisplayName: String {
        self == .auto ? L10n.t(.autoDetect) : displayName
    }

    @MainActor
    var localizedNativeOptionName: String {
        self == .auto ? L10n.t(.followSystem) : displayName
    }

    var shortLabel: String {
        Self.metadata[self]?.shortLabel ?? "AUTO"
    }

    var googleCode: String {
        Self.metadata[self]?.googleCode ?? Self.systemPreferred().googleCode
    }

    var promptLanguageName: String {
        Self.metadata[self]?.promptLanguageName ?? Self.systemPreferred().promptLanguageName
    }
}

enum FreeProviderPreference: String, CaseIterable, Codable, Identifiable {
    case auto = "auto", google = "google", myMemory = "myMemory"
    var id: String { rawValue }

    @MainActor
    var localizedName: String {
        switch self {
        case .auto: return L10n.t(.freeRouteAuto)
        case .google: return L10n.t(.freeRouteGoogle)
        case .myMemory: return L10n.t(.freeRouteMyMemory)
        }
    }
}

enum GlassAppearance: String, CaseIterable, Codable, Identifiable {
    case regular = "regular", clear = "clear"
    var id: String { rawValue }

    @MainActor
    var localizedName: String {
        self == .regular ? L10n.t(.glassRegular) : L10n.t(.glassClear)
    }

    var swiftUIGlass: Glass {
        self == .regular ? .regular : .clear
    }
}

enum AppColorMode: String, CaseIterable, Codable, Identifiable {
    case system = "system", light = "light", dark = "dark"
    var id: String { rawValue }

    @MainActor
    var localizedName: String {
        switch self {
        case .system: return L10n.t(.followSystem)
        case .light: return L10n.t(.modeLight)
        case .dark: return L10n.t(.modeDark)
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum PrismAccentTheme: String, CaseIterable, Codable, Identifiable {
    case glacier = "glacier", aurora = "aurora", amber = "amber", monochrome = "monochrome"
    var id: String { rawValue }

    private var spec: (nameKey: L10nKey, primary: Color, secondary: Color, spectrum: [Color]) {
        switch self {
        case .glacier:
            let s = Color(red: 0.16, green: 0.66, blue: 0.98)
            return (.themeGlacier, Color(red: 0.16, green: 0.62, blue: 0.96), Color(red: 0.26, green: 0.84, blue: 0.86),
                    [s, Color(red: 0.28, green: 0.88, blue: 0.88), Color(red: 0.42, green: 0.52, blue: 0.98), s])
        case .aurora:
            let s = Color(red: 0.52, green: 0.42, blue: 0.98)
            return (.themeAurora, Color(red: 0.54, green: 0.40, blue: 0.96), Color(red: 0.92, green: 0.38, blue: 0.68),
                    [s, Color(red: 0.92, green: 0.38, blue: 0.72), Color(red: 0.22, green: 0.78, blue: 0.96), s])
        case .amber:
            let s = Color(red: 0.96, green: 0.58, blue: 0.20)
            return (.themeAmber, Color(red: 0.92, green: 0.54, blue: 0.20), Color(red: 0.94, green: 0.36, blue: 0.48),
                    [s, Color(red: 0.94, green: 0.36, blue: 0.48), Color(red: 0.92, green: 0.78, blue: 0.32), s])
        case .monochrome:
            let s = Color.primary.opacity(0.45)
            return (.themeMonochrome, Color.primary.opacity(0.62), Color.secondary.opacity(0.42),
                    [s, Color.secondary.opacity(0.25), Color.primary.opacity(0.55), s])
        }
    }

    @MainActor var localizedName: String { L10n.t(spec.nameKey) }
    var primaryColor: Color { spec.primary }
    var secondaryColor: Color { spec.secondary }
    var spectrumColors: [Color] { spec.spectrum }
}

enum PanelPositionMode: String, CaseIterable, Codable, Identifiable {
    case nearCursor = "nearCursor", screenCenter = "screenCenter"
    var id: String { rawValue }

    @MainActor
    var localizedName: String {
        self == .nearCursor ? L10n.t(.posNearCursor) : L10n.t(.posScreenCenter)
    }
}

struct HotKeyShortcut: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let defaultTogglePanel = HotKeyShortcut(keyCode: UInt32(kVK_Space), carbonModifiers: UInt32(optionKey))
    static let defaultSelectionTranslate = HotKeyShortcut(keyCode: UInt32(kVK_ANSI_D), carbonModifiers: UInt32(optionKey))

    var keycaps: [String] {
        var result: [String] = []
        if carbonModifiers & UInt32(controlKey) != 0 { result.append("⌃") }
        if carbonModifiers & UInt32(optionKey) != 0 { result.append("⌥") }
        if carbonModifiers & UInt32(shiftKey) != 0 { result.append("⇧") }
        if carbonModifiers & UInt32(cmdKey) != 0 { result.append("⌘") }
        result.append(Self.keyName(for: keyCode))
        return result
    }

    var compactLabel: String { keycaps.joined(separator: " ") }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        return mods
    }

    private static let keyNames: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "Esc",
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
        kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
        kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
        kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
        kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
        kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
        kVK_ANSI_Slash: "/", kVK_ANSI_Grave: "`",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"
    ]

    static func keyName(for keyCode: UInt32) -> String {
        keyNames[Int(keyCode)] ?? "Key\(keyCode)"
    }
}

enum SelectedEngine: Codable, Equatable, Hashable {
    case free
    case custom(UUID)
}

typealias TranslationEngine = SelectedEngine

struct CustomModelConfig: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var baseURL: String
    var apiKey: String
    var model: String
    var systemPrompt: String
    var temperature: Double = 0.2

    static let legacyDefaultPrompt = """
    你是一位专业、克制的翻译助手。请将用户提供的文本准确、自然地翻译为{{target_lang}}。
    规则：
    1. 仅输出译文，不要附加解释、客套话或引号。
    2. 如果输入是单个单词或短语，第一行给出最常用的译文，第二行可附 1 到 2 个常见词性简释。
    3. 保留原有换行、代码标识符与专有名词。
    """

    static let defaultPrompt = """
    You are a minimal, high-precision translation engine. Translate the user's input into {{target_lang}} and strictly follow these rules:
    1. If the input is a single word or short phrase (<= 3 words):
       - Line 1: Output ONLY the single best translation, with no quotes, punctuation, pronunciation, or labels.
       - Lines 2–3 (REQUIRED): Output 1 to 2 concise dictionary lines using standard English part-of-speech abbreviations (n., v., adj., adv., int., prep., conj., pron., phr.), strictly formatted as "pos: meaning1; meaning2; meaning3" (e.g. "int.: 你好; 喂" or "n.: good fortune; happy chance").
    2. If the input is a sentence or paragraph:
       - Output ONLY the clean, natural translation. No explanations, no Markdown fences, no quotes, and no part-of-speech notes.
    3. Preserve code identifiers, numbers, and proper nouns.
    """

    static let presets: [(label: String, name: String, baseURL: String, model: String)] = [
        ("DeepSeek", "DeepSeek Chat", "https://api.deepseek.com/v1", "deepseek-chat"),
        ("OpenRouter", "OpenRouter", "https://openrouter.ai/api/v1", "google/gemini-2.5-flash"),
        ("硅基流动", "SiliconFlow", "https://api.siliconflow.cn/v1", "Qwen/Qwen2.5-7B-Instruct"),
        ("Gemini", "Gemini Flash", "https://generativelanguage.googleapis.com/v1beta/openai", "gemini-2.5-flash"),
        ("Ollama 本地", "Ollama Local", "http://127.0.0.1:11434/v1", "qwen2.5:7b")
    ]
}

private extension KeyedDecodingContainer {
    func decode<T: Decodable>(_ key: Key, default fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

private struct PersistedSettings: Codable {
    var selectedEngine: SelectedEngine = .free
    var freeProvider: FreeProviderPreference = .auto
    var sourceLanguage: TargetLanguage = .auto
    var nativeLanguage: TargetLanguage = .auto
    var targetLanguage: TargetLanguage = TargetLanguage.systemPreferred()
    var hasUserCustomizedTargetLanguage: Bool = false
    var appLanguage: AppLanguage = .system
    var glassAppearance: GlassAppearance = .regular
    var colorMode: AppColorMode = .system
    var prismTheme: PrismAccentTheme = .glacier
    var panelPositionMode: PanelPositionMode = .nearCursor
    var selectionOrbEnabled: Bool = false
    var selectionOrbHoverTrigger: Bool = true
    var hasLaunchedBefore: Bool = false
    var autoCheckUpdates: Bool = true
    var skippedUpdateVersion: String? = nil
    var pendingPostUpdatePermissionCheck: Bool = false
    var needsAccessibilityReenableNotice: Bool = false
    var togglePanelShortcut: HotKeyShortcut = .defaultTogglePanel
    var selectionTranslateShortcut: HotKeyShortcut = .defaultSelectionTranslate
    var customModels: [CustomModelConfig] = []
}

private extension PersistedSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selectedEngine = c.decode(.selectedEngine, default: .free)
        freeProvider = c.decode(.freeProvider, default: .auto)
        sourceLanguage = c.decode(.sourceLanguage, default: .auto)
        nativeLanguage = c.decode(.nativeLanguage, default: .auto)
        hasUserCustomizedTargetLanguage = c.decode(.hasUserCustomizedTargetLanguage, default: false)
        let effectiveNative = nativeLanguage == .auto ? TargetLanguage.systemPreferred() : nativeLanguage
        let decodedTarget = c.decode(.targetLanguage, default: TargetLanguage.auto)
        targetLanguage = (hasUserCustomizedTargetLanguage && decodedTarget != .auto)
            ? decodedTarget : effectiveNative
        appLanguage = c.decode(.appLanguage, default: .system)
        glassAppearance = c.decode(.glassAppearance, default: .regular)
        colorMode = c.decode(.colorMode, default: .system)
        prismTheme = c.decode(.prismTheme, default: .glacier)
        panelPositionMode = c.decode(.panelPositionMode, default: .nearCursor)
        selectionOrbEnabled = c.decode(.selectionOrbEnabled, default: false)
        selectionOrbHoverTrigger = c.decode(.selectionOrbHoverTrigger, default: true)
        hasLaunchedBefore = c.decode(.hasLaunchedBefore, default: false)
        autoCheckUpdates = c.decode(.autoCheckUpdates, default: true)
        skippedUpdateVersion = try? c.decodeIfPresent(String.self, forKey: .skippedUpdateVersion)
        pendingPostUpdatePermissionCheck = c.decode(.pendingPostUpdatePermissionCheck, default: false)
        needsAccessibilityReenableNotice = c.decode(.needsAccessibilityReenableNotice, default: false)
        togglePanelShortcut = c.decode(.togglePanelShortcut, default: .defaultTogglePanel)
        selectionTranslateShortcut = c.decode(.selectionTranslateShortcut, default: .defaultSelectionTranslate)
        customModels = c.decode(.customModels, default: [])
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var selectedEngine: SelectedEngine = .free { didSet { save() } }
    @Published var freeProvider: FreeProviderPreference = .auto { didSet { save() } }
    @Published var sourceLanguage: TargetLanguage = .auto { didSet { save() } }
    @Published var nativeLanguage: TargetLanguage = .auto {
        didSet {
            guard !isLoading else { return }
            if !hasUserCustomizedTargetLanguage {
                let effectiveNative = resolvedNativeLanguage
                if targetLanguage != effectiveNative {
                    performBatchUpdate { targetLanguage = effectiveNative }
                    return
                }
            }
            save()
        }
    }
    @Published var targetLanguage: TargetLanguage = TargetLanguage.systemPreferred() { didSet { save() } }
    @Published var hasUserCustomizedTargetLanguage: Bool = false { didSet { save() } }
    @Published var appLanguage: AppLanguage = .system { didSet { save() } }
    @Published var glassAppearance: GlassAppearance = .regular { didSet { save() } }
    @Published var colorMode: AppColorMode = .system {
        didSet {
            NSApp?.appearance = colorMode.nsAppearance
            save()
        }
    }
    @Published var prismTheme: PrismAccentTheme = .glacier { didSet { save() } }
    @Published var panelPositionMode: PanelPositionMode = .nearCursor { didSet { save() } }
    @Published var selectionOrbEnabled: Bool = false { didSet { save() } }
    @Published var selectionOrbHoverTrigger: Bool = true { didSet { save() } }
    @Published var hasLaunchedBefore: Bool = false { didSet { save() } }
    @Published var autoCheckUpdates: Bool = true { didSet { save() } }
    @Published var skippedUpdateVersion: String? = nil { didSet { save() } }
    @Published var pendingPostUpdatePermissionCheck: Bool = false { didSet { save() } }
    @Published var needsAccessibilityReenableNotice: Bool = false { didSet { save() } }
    @Published var togglePanelShortcut: HotKeyShortcut = .defaultTogglePanel { didSet { save() } }
    @Published var selectionTranslateShortcut: HotKeyShortcut = .defaultSelectionTranslate { didSet { save() } }
    @Published var customModels: [CustomModelConfig] = [] {
        didSet {
            if case .custom(let id) = selectedEngine,
               !customModels.contains(where: { $0.id == id }) {
                selectedEngine = .free
            }
            save()
        }
    }

    private var isLoading = false

    private static var appSupportRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
    }

    private var configURL: URL {
        Self.appSupportRoot.appendingPathComponent("Miro/config.json")
    }

    private var candidateConfigURLs: [URL] {
        ["Miro", "Lucid", "GlassDict"].map { Self.appSupportRoot.appendingPathComponent("\($0)/config.json") }
    }

    private init() {
        load()
    }

    var activeEngineDisplayName: String {
        activeCustomModel?.name ?? L10n.t(.freeTranslate)
    }

    /// 用户母语（默认跟随 macOS 系统语言，用于外语侧音标、默认朗读与自动互译方向）
    var resolvedNativeLanguage: TargetLanguage {
        nativeLanguage == .auto ? TargetLanguage.systemPreferred() : nativeLanguage
    }

    /// 用户手动切换目标语言时调用：记忆住用户选择，后续启动不再自动读取系统语言
    func setUserTargetLanguage(_ language: TargetLanguage) {
        performBatchUpdate {
            if language == .auto {
                hasUserCustomizedTargetLanguage = false
                targetLanguage = resolvedNativeLanguage
            } else {
                hasUserCustomizedTargetLanguage = true
                targetLanguage = language
            }
        }
    }

    var activeCustomModel: CustomModelConfig? {
        if case .custom(let id) = selectedEngine {
            return customModels.first(where: { $0.id == id })
        }
        return nil
    }

    func addModel(_ model: CustomModelConfig, selectImmediately: Bool = false) {
        customModels.append(model)
        if selectImmediately { selectedEngine = .custom(model.id) }
    }

    func updateModel(_ model: CustomModelConfig) {
        if let idx = customModels.firstIndex(where: { $0.id == model.id }) {
            customModels[idx] = model
        }
    }

    func deleteModel(id: UUID) {
        customModels.removeAll { $0.id == id }
    }

    func resetHotKeysToDefault() {
        performBatchUpdate {
            togglePanelShortcut = .defaultTogglePanel
            selectionTranslateShortcut = .defaultSelectionTranslate
        }
    }

    private func performBatchUpdate(_ updates: () -> Void) {
        let wasLoading = isLoading
        isLoading = true
        updates()
        isLoading = wasLoading
        save()
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }

        guard let data = candidateConfigURLs.lazy.compactMap({ try? Data(contentsOf: $0) }).first,
              let decoded = try? JSONDecoder().decode(PersistedSettings.self, from: data) else {
            return
        }

        selectedEngine = decoded.selectedEngine
        freeProvider = decoded.freeProvider
        sourceLanguage = decoded.sourceLanguage
        nativeLanguage = decoded.nativeLanguage
        hasUserCustomizedTargetLanguage = decoded.hasUserCustomizedTargetLanguage
        targetLanguage = decoded.hasUserCustomizedTargetLanguage ? decoded.targetLanguage : resolvedNativeLanguage
        appLanguage = decoded.appLanguage
        glassAppearance = decoded.glassAppearance
        colorMode = decoded.colorMode
        prismTheme = decoded.prismTheme
        panelPositionMode = decoded.panelPositionMode
        selectionOrbEnabled = decoded.selectionOrbEnabled
        selectionOrbHoverTrigger = decoded.selectionOrbHoverTrigger
        hasLaunchedBefore = decoded.hasLaunchedBefore
        autoCheckUpdates = decoded.autoCheckUpdates
        skippedUpdateVersion = decoded.skippedUpdateVersion
        pendingPostUpdatePermissionCheck = decoded.pendingPostUpdatePermissionCheck
        needsAccessibilityReenableNotice = decoded.needsAccessibilityReenableNotice
        togglePanelShortcut = decoded.togglePanelShortcut
        selectionTranslateShortcut = decoded.selectionTranslateShortcut

        let legacyTrimmed = CustomModelConfig.legacyDefaultPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        customModels = decoded.customModels.map { model in
            var upgraded = model
            let normalized = model.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if normalized == legacyTrimmed
                || normalized.contains("第二行可附 1 到 2 个常见词性简释")
                || normalized.contains("从第 2 行起，最多输出 2 行简明词典释义") {
                upgraded.systemPrompt = CustomModelConfig.defaultPrompt
            }
            return upgraded
        }

        if case .custom(let id) = selectedEngine, !customModels.contains(where: { $0.id == id }) {
            selectedEngine = .free
        }
    }

    private func save() {
        guard !isLoading else { return }
        do {
            let dir = configURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let payload = PersistedSettings(
                selectedEngine: selectedEngine, freeProvider: freeProvider,
                sourceLanguage: sourceLanguage, nativeLanguage: nativeLanguage, targetLanguage: targetLanguage,
                hasUserCustomizedTargetLanguage: hasUserCustomizedTargetLanguage,
                appLanguage: appLanguage, glassAppearance: glassAppearance, colorMode: colorMode,
                prismTheme: prismTheme, panelPositionMode: panelPositionMode,
                selectionOrbEnabled: selectionOrbEnabled, selectionOrbHoverTrigger: selectionOrbHoverTrigger,
                hasLaunchedBefore: hasLaunchedBefore, autoCheckUpdates: autoCheckUpdates,
                skippedUpdateVersion: skippedUpdateVersion,
                pendingPostUpdatePermissionCheck: pendingPostUpdatePermissionCheck,
                needsAccessibilityReenableNotice: needsAccessibilityReenableNotice,
                togglePanelShortcut: togglePanelShortcut,
                selectionTranslateShortcut: selectionTranslateShortcut, customModels: customModels
            )
            let data = try encoder.encode(payload)
            try data.write(to: configURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
        } catch {
            print("[Miro] Failed to save config: \(error)")
        }
    }
}
