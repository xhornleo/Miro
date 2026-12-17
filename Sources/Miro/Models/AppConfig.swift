import AppKit
import Carbon
import Foundation
import SwiftUI

enum TargetLanguage: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case zhCN = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动识别"
        case .zhCN: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
        }
    }

    var shortLabel: String {
        switch self {
        case .auto: return "自动"
        case .zhCN: return "中"
        case .en: return "EN"
        case .ja: return "日"
        case .ko: return "韩"
        case .fr: return "FR"
        case .de: return "DE"
        }
    }

    var googleCode: String {
        switch self {
        case .auto, .zhCN: return "zh-CN"
        case .en: return "en"
        case .ja: return "ja"
        case .ko: return "ko"
        case .fr: return "fr"
        case .de: return "de"
        }
    }

    var promptLanguageName: String {
        switch self {
        case .auto: return "简体中文或英文"
        case .zhCN: return "简体中文"
        case .en: return "自然地道的英文"
        case .ja: return "自然地道的日语"
        case .ko: return "自然地道的韩语"
        case .fr: return "自然地道的法语"
        case .de: return "自然地道的德语"
        }
    }
}

enum FreeProviderPreference: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case google = "google"
    case myMemory = "myMemory"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "智能切换 · 优先 Google 极速"
        case .google: return "Google 免费翻译 · 含词性释义"
        case .myMemory: return "MyMemory 免费备用线路"
        }
    }
}

enum GlassAppearance: String, CaseIterable, Codable, Identifiable {
    case regular = "regular"
    case clear = "clear"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .regular: return "标准液态玻璃"
        case .clear: return "极清透明玻璃"
        }
    }

    var swiftUIGlass: Glass {
        switch self {
        case .regular: return .regular
        case .clear: return .clear
        }
    }
}

enum AppColorMode: String, CaseIterable, Codable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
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
    case glacier = "glacier"
    case aurora = "aurora"
    case amber = "amber"
    case monochrome = "monochrome"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .glacier: return "冰川折射"
        case .aurora: return "极光棱镜"
        case .amber: return "晨曦暖光"
        case .monochrome: return "纯净无色"
        }
    }

    var primaryColor: Color {
        switch self {
        case .glacier: return Color(red: 0.16, green: 0.62, blue: 0.96)
        case .aurora: return Color(red: 0.54, green: 0.40, blue: 0.96)
        case .amber: return Color(red: 0.92, green: 0.54, blue: 0.20)
        case .monochrome: return Color.primary.opacity(0.62)
        }
    }

    var secondaryColor: Color {
        switch self {
        case .glacier: return Color(red: 0.26, green: 0.84, blue: 0.86)
        case .aurora: return Color(red: 0.92, green: 0.38, blue: 0.68)
        case .amber: return Color(red: 0.94, green: 0.36, blue: 0.48)
        case .monochrome: return Color.secondary.opacity(0.42)
        }
    }

    var spectrumColors: [Color] {
        switch self {
        case .glacier:
            return [
                Color(red: 0.16, green: 0.66, blue: 0.98),
                Color(red: 0.28, green: 0.88, blue: 0.88),
                Color(red: 0.42, green: 0.52, blue: 0.98),
                Color(red: 0.16, green: 0.66, blue: 0.98)
            ]
        case .aurora:
            return [
                Color(red: 0.52, green: 0.42, blue: 0.98),
                Color(red: 0.92, green: 0.38, blue: 0.72),
                Color(red: 0.22, green: 0.78, blue: 0.96),
                Color(red: 0.52, green: 0.42, blue: 0.98)
            ]
        case .amber:
            return [
                Color(red: 0.96, green: 0.58, blue: 0.20),
                Color(red: 0.94, green: 0.36, blue: 0.48),
                Color(red: 0.92, green: 0.78, blue: 0.32),
                Color(red: 0.96, green: 0.58, blue: 0.20)
            ]
        case .monochrome:
            return [
                Color.primary.opacity(0.45),
                Color.secondary.opacity(0.25),
                Color.primary.opacity(0.55),
                Color.primary.opacity(0.45)
            ]
        }
    }
}

enum PanelPositionMode: String, CaseIterable, Codable, Identifiable {
    case nearCursor = "nearCursor"
    case screenCenter = "screenCenter"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nearCursor: return "跟随光标"
        case .screenCenter: return "屏幕居中"
        }
    }
}

struct HotKeyShortcut: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    static let defaultTogglePanel = HotKeyShortcut(
        keyCode: UInt32(kVK_Space),
        carbonModifiers: UInt32(optionKey)
    )

    static let defaultSelectionTranslate = HotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_D),
        carbonModifiers: UInt32(optionKey)
    )

    var keycaps: [String] {
        var result: [String] = []
        if carbonModifiers & UInt32(controlKey) != 0 { result.append("⌃") }
        if carbonModifiers & UInt32(optionKey) != 0 { result.append("⌥") }
        if carbonModifiers & UInt32(shiftKey) != 0 { result.append("⇧") }
        if carbonModifiers & UInt32(cmdKey) != 0 { result.append("⌘") }
        result.append(Self.keyName(for: keyCode))
        return result
    }

    var compactLabel: String {
        keycaps.joined(separator: " ")
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        return mods
    }

    static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_Escape: return "Esc"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Grave: return "`"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key\(keyCode)"
        }
    }
}

enum SelectedEngine: Codable, Equatable, Hashable {
    case free
    case custom(UUID)
}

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
    你是一位极简、精准的翻译引擎。请将用户输入翻译为{{target_lang}}，严格遵守输出格式：
    1. 若输入是单个单词或极短词组：
       - 第 1 行仅输出 1 个最常用、最精准的核心译文，不要加任何标点、引号、拼音或词性前缀。
       - 从第 2 行起，最多输出 2 行简明词典释义，严格使用「词性: 释义1；释义2；释义3」格式，例如「n.: 意外之喜；机缘巧合」。
    2. 若输入是句子或段落：
       - 仅输出自然流畅的译文，严禁附加任何解释、词性、括号注释、Markdown 标记或多余换行。
    3. 保留代码标识符、数字与专有名词。
    """

    static let presets: [(label: String, name: String, baseURL: String, model: String)] = [
        ("DeepSeek", "DeepSeek Chat", "https://api.deepseek.com/v1", "deepseek-chat"),
        ("OpenRouter", "OpenRouter", "https://openrouter.ai/api/v1", "google/gemini-2.5-flash"),
        ("硅基流动", "SiliconFlow", "https://api.siliconflow.cn/v1", "Qwen/Qwen2.5-7B-Instruct"),
        ("Gemini", "Gemini Flash", "https://generativelanguage.googleapis.com/v1beta/openai", "gemini-2.5-flash"),
        ("Ollama 本地", "Ollama Local", "http://127.0.0.1:11434/v1", "qwen2.5:7b")
    ]
}

private struct PersistedSettings: Codable {
    var selectedEngine: SelectedEngine = .free
    var freeProvider: FreeProviderPreference = .auto
    var sourceLanguage: TargetLanguage = .auto
    var targetLanguage: TargetLanguage = .auto
    var glassAppearance: GlassAppearance = .regular
    var colorMode: AppColorMode = .system
    var prismTheme: PrismAccentTheme = .glacier
    var panelPositionMode: PanelPositionMode = .nearCursor
    var selectionOrbEnabled: Bool = true
    var selectionOrbHoverTrigger: Bool = true
    var hasLaunchedBefore: Bool = false
    var togglePanelShortcut: HotKeyShortcut = .defaultTogglePanel
    var selectionTranslateShortcut: HotKeyShortcut = .defaultSelectionTranslate
    var customModels: [CustomModelConfig] = []

    enum CodingKeys: String, CodingKey {
        case selectedEngine, freeProvider, sourceLanguage, targetLanguage, glassAppearance, colorMode
        case prismTheme, panelPositionMode, selectionOrbEnabled, selectionOrbHoverTrigger
        case hasLaunchedBefore, togglePanelShortcut, selectionTranslateShortcut, customModels
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selectedEngine = (try? c.decode(SelectedEngine.self, forKey: .selectedEngine)) ?? .free
        freeProvider = (try? c.decode(FreeProviderPreference.self, forKey: .freeProvider)) ?? .auto
        sourceLanguage = (try? c.decode(TargetLanguage.self, forKey: .sourceLanguage)) ?? .auto
        targetLanguage = (try? c.decode(TargetLanguage.self, forKey: .targetLanguage)) ?? .auto
        glassAppearance = (try? c.decode(GlassAppearance.self, forKey: .glassAppearance)) ?? .regular
        colorMode = (try? c.decode(AppColorMode.self, forKey: .colorMode)) ?? .system
        prismTheme = (try? c.decode(PrismAccentTheme.self, forKey: .prismTheme)) ?? .glacier
        panelPositionMode = (try? c.decode(PanelPositionMode.self, forKey: .panelPositionMode)) ?? .nearCursor
        selectionOrbEnabled = (try? c.decode(Bool.self, forKey: .selectionOrbEnabled)) ?? true
        selectionOrbHoverTrigger = (try? c.decode(Bool.self, forKey: .selectionOrbHoverTrigger)) ?? true
        hasLaunchedBefore = (try? c.decode(Bool.self, forKey: .hasLaunchedBefore)) ?? false
        togglePanelShortcut = (try? c.decode(HotKeyShortcut.self, forKey: .togglePanelShortcut)) ?? .defaultTogglePanel
        selectionTranslateShortcut = (try? c.decode(HotKeyShortcut.self, forKey: .selectionTranslateShortcut)) ?? .defaultSelectionTranslate
        customModels = (try? c.decode([CustomModelConfig].self, forKey: .customModels)) ?? []
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var selectedEngine: SelectedEngine = .free { didSet { save() } }
    @Published var freeProvider: FreeProviderPreference = .auto { didSet { save() } }
    @Published var sourceLanguage: TargetLanguage = .auto { didSet { save() } }
    @Published var targetLanguage: TargetLanguage = .auto { didSet { save() } }
    @Published var glassAppearance: GlassAppearance = .regular { didSet { save() } }
    @Published var colorMode: AppColorMode = .system {
        didSet {
            NSApp.appearance = colorMode.nsAppearance
            save()
        }
    }
    @Published var prismTheme: PrismAccentTheme = .glacier { didSet { save() } }
    @Published var panelPositionMode: PanelPositionMode = .nearCursor { didSet { save() } }
    @Published var selectionOrbEnabled: Bool = true { didSet { save() } }
    @Published var selectionOrbHoverTrigger: Bool = true { didSet { save() } }
    @Published var hasLaunchedBefore: Bool = false { didSet { save() } }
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

    private var configURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support.appendingPathComponent("Miro", isDirectory: true).appendingPathComponent("config.json")
    }

    private var legacyConfigURLs: [URL] {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return [
            support.appendingPathComponent("Lucid", isDirectory: true).appendingPathComponent("config.json"),
            support.appendingPathComponent("GlassDict", isDirectory: true).appendingPathComponent("config.json")
        ]
    }

    private init() {
        load()
    }

    var activeEngineDisplayName: String {
        switch selectedEngine {
        case .free:
            return "免费翻译"
        case .custom(let id):
            return customModels.first(where: { $0.id == id })?.name ?? "免费翻译"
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
        if selectImmediately {
            selectedEngine = .custom(model.id)
        }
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
        togglePanelShortcut = .defaultTogglePanel
        selectionTranslateShortcut = .defaultSelectionTranslate
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }

        let data: Data? = {
            if let current = try? Data(contentsOf: configURL) {
                return current
            }
            for legacy in legacyConfigURLs {
                if let migrated = try? Data(contentsOf: legacy) {
                    return migrated
                }
            }
            return nil
        }()
        guard let data,
              let decoded = try? JSONDecoder().decode(PersistedSettings.self, from: data) else {
            return
        }

        selectedEngine = decoded.selectedEngine
        freeProvider = decoded.freeProvider
        sourceLanguage = decoded.sourceLanguage
        targetLanguage = decoded.targetLanguage
        glassAppearance = decoded.glassAppearance
        colorMode = decoded.colorMode
        prismTheme = decoded.prismTheme
        panelPositionMode = decoded.panelPositionMode
        selectionOrbEnabled = decoded.selectionOrbEnabled
        selectionOrbHoverTrigger = decoded.selectionOrbHoverTrigger
        hasLaunchedBefore = decoded.hasLaunchedBefore
        togglePanelShortcut = decoded.togglePanelShortcut
        selectionTranslateShortcut = decoded.selectionTranslateShortcut
        customModels = decoded.customModels.map { model in
            var upgraded = model
            let normalized = model.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            if normalized == CustomModelConfig.legacyDefaultPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                || normalized.contains("第二行可附 1 到 2 个常见词性简释") {
                upgraded.systemPrompt = CustomModelConfig.defaultPrompt
            }
            return upgraded
        }

        if case .custom(let id) = selectedEngine,
           !customModels.contains(where: { $0.id == id }) {
            selectedEngine = .free
        }
    }

    private func save() {
        guard !isLoading else { return }

        var payload = PersistedSettings()
        payload.selectedEngine = selectedEngine
        payload.freeProvider = freeProvider
        payload.sourceLanguage = sourceLanguage
        payload.targetLanguage = targetLanguage
        payload.glassAppearance = glassAppearance
        payload.colorMode = colorMode
        payload.prismTheme = prismTheme
        payload.panelPositionMode = panelPositionMode
        payload.selectionOrbEnabled = selectionOrbEnabled
        payload.selectionOrbHoverTrigger = selectionOrbHoverTrigger
        payload.hasLaunchedBefore = hasLaunchedBefore
        payload.togglePanelShortcut = togglePanelShortcut
        payload.selectionTranslateShortcut = selectionTranslateShortcut
        payload.customModels = customModels

        do {
            let dir = configURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: configURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
        } catch {
            print("[Miro] Failed to save config: \(error)")
        }
    }
}
