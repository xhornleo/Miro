import Foundation

enum AppLanguage: String, CaseIterable, Codable, Identifiable {
    case system = "system"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    var id: String { rawValue }

    static var concreteLanguages: [AppLanguage] {
        allCases.filter { $0 != .system }
    }

    @MainActor
    var localizedDisplayName: String {
        switch self {
        case .system: return L10n.t(.followSystem)
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .es: return "Español"
        }
    }

    var resolved: AppLanguage {
        self == .system ? Self.resolvedSystemLanguage : self
    }

    static var resolvedSystemLanguage: AppLanguage {
        fromLocaleIdentifier(Locale.preferredLanguages.first ?? "en")
    }

    static func fromLocaleIdentifier(_ identifier: String) -> AppLanguage {
        let lower = identifier.lowercased()
        if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") || lower.hasPrefix("zh-mo") {
            return .zhHant
        }
        if lower.hasPrefix("zh") { return .zhHans }
        if lower.hasPrefix("ja") { return .ja }
        if lower.hasPrefix("ko") { return .ko }
        if lower.hasPrefix("fr") { return .fr }
        if lower.hasPrefix("de") { return .de }
        if lower.hasPrefix("es") { return .es }
        return .en
    }
}

enum L10nKey: String, CaseIterable {
    // 通用与语言
    case autoDetect
    case autoShort
    case freeTranslate
    case followSystem

    // 悬浮窗
    case inputPlaceholder
    case editPlaceholder
    case editHints
    case clear
    case translateAction
    case translating
    case streaming
    case selectEngine
    case selectSourceLanguage
    case selectTargetLanguage
    case configureModels
    case accessibilityBannerPrefix
    case openSettingsShort
    case tooltipPin
    case tooltipUnpin
    case tooltipSettings
    case tooltipClose
    case tooltipSwitchEngine
    case tooltipSwitchSource
    case tooltipSwitchTarget
    case tooltipSwapLanguages
    case tooltipClickEdit
    case tooltipCopySource
    case tooltipCopyTarget
    case tooltipSpeakSource
    case tooltipSpeakTarget

    // 菜单栏
    case menuTooltip
    case menuTogglePanel
    case menuTranslateClipboard
    case menuEnableOrb
    case menuPreferences
    case menuQuit

    // 设置导航
    case tabEngines
    case tabShortcuts
    case tabAppearance
    case activeEngineLabel

    // 引擎页
    case enginesTitle
    case enginesSubtitle
    case defaultFreeTitle
    case defaultFreeSubtitle
    case activeBadge
    case enableAction
    case inUse
    case editAction
    case routePreference
    case freeRouteAuto
    case freeRouteGoogle
    case freeRouteMyMemory
    case thirdPartyModels
    case newModel
    case emptyModelsLine1
    case emptyModelsLine2

    // 模型编辑浮层
    case addModelTitle
    case editModelTitle
    case modelModalSubtitle
    case fieldName
    case fieldBaseURL
    case fieldAPIKey
    case fieldModelID
    case apiKeyPlaceholder
    case setAsActiveAfterSave
    case testConnection
    case testing
    case cancel
    case save

    // 快捷键与取词页
    case shortcutsTitle
    case shortcutsSubtitle
    case resetDefaults
    case shortcutToggleTitle
    case shortcutToggleDesc
    case shortcutSelectionTitle
    case shortcutSelectionDesc
    case pressShortcut
    case orbEnableTitle
    case orbEnableDesc
    case orbHoverTitle
    case orbHoverDesc
    case launchAtLoginTitle
    case launchAtLoginDesc
    case axGrantedTitle
    case axMissingTitle
    case axPrivacyNote
    case refreshAction
    case grantAction

    // 外观页
    case appearanceTitle
    case appearanceSubtitle
    case appLanguageTitle
    case appLanguageDesc
    case colorModeTitle
    case colorModeDesc
    case modeLight
    case modeDark
    case glassStyleTitle
    case glassStyleDesc
    case glassRegular
    case glassClear
    case accentThemeTitle
    case themeGlacier
    case themeAurora
    case themeAmber
    case themeMonochrome
    case panelPositionTitle
    case panelPositionDesc
    case posNearCursor
    case posScreenCenter
    case defaultTargetLangTitle
    case defaultTargetLangDesc
}

enum L10n {
    @MainActor
    static func t(_ key: L10nKey) -> String {
        text(key, language: AppSettings.shared.appLanguage.resolved)
    }

    static func text(_ key: L10nKey, language: AppLanguage) -> String {
        let lang = language.resolved
        if let dict = tables[lang], let value = dict[key] {
            return value
        }
        if let fallback = tables[.en]?[key] {
            return fallback
        }
        return key.rawValue
    }

    static func missingKeys(for language: AppLanguage) -> [L10nKey] {
        let lang = language.resolved
        guard let dict = tables[lang] else { return L10nKey.allCases }
        return L10nKey.allCases.filter { dict[$0] == nil }
    }

    private static let tables: [AppLanguage: [L10nKey: String]] = [
        .en: [
            .autoDetect: "Auto Detect",
            .autoShort: "Auto",
            .freeTranslate: "Free Translate",
            .followSystem: "System",

            .inputPlaceholder: "Type to translate · Auto detect",
            .editPlaceholder: "Edit source text and press Return…",
            .editHints: "↩ Translate · ⇧↩ Newline · Esc Close",
            .clear: "Clear",
            .translateAction: "Translate",
            .translating: "Translating…",
            .streaming: "Streaming",
            .selectEngine: "Translation Engine",
            .selectSourceLanguage: "Source Language",
            .selectTargetLanguage: "Target Language",
            .configureModels: "Manage Models",
            .accessibilityBannerPrefix: "Enable Accessibility for hover orb &",
            .openSettingsShort: "Enable",
            .tooltipPin: "Pin on top",
            .tooltipUnpin: "Unpin",
            .tooltipSettings: "Preferences",
            .tooltipClose: "Close (Esc)",
            .tooltipSwitchEngine: "Switch engine",
            .tooltipSwitchSource: "Source language",
            .tooltipSwitchTarget: "Target language",
            .tooltipSwapLanguages: "Swap languages",
            .tooltipClickEdit: "Click to edit, Return to translate",
            .tooltipCopySource: "Copy source",
            .tooltipCopyTarget: "Copy translation",
            .tooltipSpeakSource: "Speak source",
            .tooltipSpeakTarget: "Speak translation",

            .menuTooltip: "Miro · Liquid Glass Translator",
            .menuTogglePanel: "Toggle Lookup Panel",
            .menuTranslateClipboard: "Translate Clipboard",
            .menuEnableOrb: "Selection Hover Orb",
            .menuPreferences: "Preferences & Models…",
            .menuQuit: "Quit Miro",

            .tabEngines: "Engines",
            .tabShortcuts: "Shortcuts",
            .tabAppearance: "Appearance",
            .activeEngineLabel: "Active Engine",

            .enginesTitle: "Engines",
            .enginesSubtitle: "Zero-config free translation or any OpenAI-compatible streaming model",
            .defaultFreeTitle: "Default Free Translate",
            .defaultFreeSubtitle: "Auto language detection · Smart chunking · Word tags",
            .activeBadge: "Active",
            .enableAction: "Use",
            .inUse: "Active",
            .editAction: "Edit",
            .routePreference: "Route",
            .freeRouteAuto: "Smart · Google primary with fallback",
            .freeRouteGoogle: "Google Free · With dictionary tags",
            .freeRouteMyMemory: "MyMemory Free · Backup route",
            .thirdPartyModels: "Third-Party AI Models",
            .newModel: "New Model",
            .emptyModelsLine1: "Pick any preset above and enter your API Key to enable streaming AI translation",
            .emptyModelsLine2: "Switch engines anytime from the top pill of the floating card",

            .addModelTitle: "Add AI Model",
            .editModelTitle: "Edit Model",
            .modelModalSubtitle: "Works with any OpenAI-compatible Chat Completions endpoint",
            .fieldName: "Name",
            .fieldBaseURL: "Base URL",
            .fieldAPIKey: "API Key",
            .fieldModelID: "Model",
            .apiKeyPlaceholder: "sk-... (optional for local Ollama)",
            .setAsActiveAfterSave: "Set as active engine after saving",
            .testConnection: "Test",
            .testing: "Testing…",
            .cancel: "Cancel",
            .save: "Save",

            .shortcutsTitle: "Shortcuts & Capture",
            .shortcutsSubtitle: "Click a keycap to record a custom shortcut. Changes apply immediately.",
            .resetDefaults: "Reset",
            .shortcutToggleTitle: "Toggle Floating Panel",
            .shortcutToggleDesc: "Auto-focuses input so you can type and press Return right away",
            .shortcutSelectionTitle: "Translate Selection",
            .shortcutSelectionDesc: "Captures selected text without overwriting your clipboard",
            .pressShortcut: "Press keys…",
            .orbEnableTitle: "Show Selection Hover Orb",
            .orbEnableDesc: "Appears beside selected text in browsers and editors; toggleable from menu bar",
            .orbHoverTitle: "Hover Orb to Auto-Translate",
            .orbHoverDesc: "Glide over the orb to translate instantly without clicking",
            .launchAtLoginTitle: "Launch Miro at Login",
            .launchAtLoginDesc: "Starts silently in the menu bar when you log in",
            .axGrantedTitle: "Accessibility permission granted",
            .axMissingTitle: "Grant Accessibility for selection orb & shortcut capture",
            .axPrivacyNote: "Used only to read selected text on demand. Nothing is logged or uploaded.",
            .refreshAction: "Refresh",
            .grantAction: "Grant",

            .appearanceTitle: "Appearance",
            .appearanceSubtitle: "Tuned for Light & Dark Mode with native macOS Liquid Glass",
            .appLanguageTitle: "Interface Language",
            .appLanguageDesc: "Applies immediately across panel, settings, and menu bar",
            .colorModeTitle: "Theme Mode",
            .colorModeDesc: "Follows system or pins Light / Dark glass contrast",
            .modeLight: "Light",
            .modeDark: "Dark",
            .glassStyleTitle: "Glass Style",
            .glassStyleDesc: "Clear offers higher background refraction transparency",
            .glassRegular: "Regular",
            .glassClear: "Clear",
            .accentThemeTitle: "Refractive Accent",
            .themeGlacier: "Glacier",
            .themeAurora: "Aurora",
            .themeAmber: "Amber",
            .themeMonochrome: "Pure",
            .panelPositionTitle: "Popup Position",
            .panelPositionDesc: "Where the card appears on selection translation",
            .posNearCursor: "Near Cursor",
            .posScreenCenter: "Screen Center",
            .defaultTargetLangTitle: "Default Target Language",
            .defaultTargetLangDesc: "Defaults to system language until you change it once"
        ],

        .zhHans: [
            .autoDetect: "自动识别",
            .autoShort: "自动",
            .freeTranslate: "免费翻译",
            .followSystem: "跟随系统",

            .inputPlaceholder: "输入即译 · 自动识别语言",
            .editPlaceholder: "编辑原文后按回车重新翻译…",
            .editHints: "↩ 翻译 · ⇧↩ 换行 · Esc 收起",
            .clear: "清空",
            .translateAction: "翻译",
            .translating: "正在折射译文…",
            .streaming: "流式生成中",
            .selectEngine: "选择翻译引擎",
            .selectSourceLanguage: "选择源语言",
            .selectTargetLanguage: "选择目标语言",
            .configureModels: "配置模型",
            .accessibilityBannerPrefix: "开启辅助功能以使用划词悬停光珠与",
            .openSettingsShort: "去开启",
            .tooltipPin: "固定置顶",
            .tooltipUnpin: "取消置顶",
            .tooltipSettings: "偏好设置",
            .tooltipClose: "关闭 (Esc)",
            .tooltipSwitchEngine: "切换翻译引擎",
            .tooltipSwitchSource: "切换源语言",
            .tooltipSwitchTarget: "切换目标语言",
            .tooltipSwapLanguages: "快速交换源语言与目标语言",
            .tooltipClickEdit: "点击编辑原文，回车重新翻译",
            .tooltipCopySource: "复制原文",
            .tooltipCopyTarget: "复制译文",
            .tooltipSpeakSource: "朗读原文",
            .tooltipSpeakTarget: "朗读译文",

            .menuTooltip: "Miro · 液态玻璃翻译",
            .menuTogglePanel: "唤出 / 隐藏查词窗",
            .menuTranslateClipboard: "翻译当前剪贴板",
            .menuEnableOrb: "启用划词悬浮光珠",
            .menuPreferences: "偏好设置与模型…",
            .menuQuit: "退出 Miro",

            .tabEngines: "引擎矩阵",
            .tabShortcuts: "快捷键与取词",
            .tabAppearance: "棱镜外观",
            .activeEngineLabel: "当前活跃引擎",

            .enginesTitle: "引擎矩阵",
            .enginesSubtitle: "默认免费翻译开箱即用，也可随时切换第三方流式大模型",
            .defaultFreeTitle: "默认免费翻译",
            .defaultFreeSubtitle: "多语言自动识别 · 长文自动分段 · 词性胶囊",
            .activeBadge: "活跃",
            .enableAction: "启用",
            .inUse: "使用中",
            .editAction: "编辑",
            .routePreference: "线路偏好",
            .freeRouteAuto: "智能切换 · 优先 Google 极速",
            .freeRouteGoogle: "Google 免费翻译 · 含词性释义",
            .freeRouteMyMemory: "MyMemory 免费备用线路",
            .thirdPartyModels: "第三方 AI 模型",
            .newModel: "新建模型",
            .emptyModelsLine1: "点击上方任一预设，填入 API Key 即可开启流式意译",
            .emptyModelsLine2: "也可在悬浮窗顶栏随时在免费翻译与第三方模型间切换",

            .addModelTitle: "接入第三方模型",
            .editModelTitle: "编辑模型配置",
            .modelModalSubtitle: "兼容所有 OpenAI Chat Completions 流式接口",
            .fieldName: "显示名称",
            .fieldBaseURL: "接口地址",
            .fieldAPIKey: "API Key",
            .fieldModelID: "模型标识",
            .apiKeyPlaceholder: "sk-...（本地 Ollama 可留空）",
            .setAsActiveAfterSave: "保存后立即切换为当前活跃引擎",
            .testConnection: "测试连接",
            .testing: "测试中…",
            .cancel: "取消",
            .save: "保存",

            .shortcutsTitle: "快捷键与取词",
            .shortcutsSubtitle: "点击右侧键帽即可录制自定义组合键，修改后立即生效",
            .resetDefaults: "恢复默认",
            .shortcutToggleTitle: "快速唤出 / 隐藏查词面板",
            .shortcutToggleDesc: "唤出后自动聚焦输入框，直接打字回车即译",
            .shortcutSelectionTitle: "划词快速翻译",
            .shortcutSelectionDesc: "选中文本后按下即无痕复制并弹出译文，自动还原原剪贴板",
            .pressShortcut: "按下组合键…",
            .orbEnableTitle: "划词后显示悬浮棱镜光珠",
            .orbEnableDesc: "在网页或文档中选定文字后浮现微型触发珠，可在菜单栏随时开关",
            .orbHoverTitle: "鼠标移到光珠上自动复制并翻译",
            .orbHoverDesc: "无需点击，光标轻触悬浮光珠即刻展开译文",
            .launchAtLoginTitle: "开机自动启动 Miro",
            .launchAtLoginDesc: "登录 macOS 后静默常驻右上角状态栏，不弹窗打扰",
            .axGrantedTitle: "辅助功能权限已开启",
            .axMissingTitle: "开启辅助功能以启用划词光珠与无痕划词",
            .axPrivacyNote: "仅用于按需读取选中文本，不记录或上传任何隐私内容",
            .refreshAction: "刷新",
            .grantAction: "去开启",

            .appearanceTitle: "棱镜外观",
            .appearanceSubtitle: "完整适配浅色与深色模式，实时调节原生 Liquid Glass 质感",
            .appLanguageTitle: "界面语言",
            .appLanguageDesc: "支持常用多语言界面，切换后立即生效",
            .colorModeTitle: "界面外观模式",
            .colorModeDesc: "浅色与深色模式均已独立调校对比度与玻璃通透感",
            .modeLight: "浅色",
            .modeDark: "深色",
            .glassStyleTitle: "玻璃通透风格",
            .glassStyleDesc: "极清模式呈现更高透明度的桌面背景折射",
            .glassRegular: "标准液态玻璃",
            .glassClear: "极清透明玻璃",
            .accentThemeTitle: "折射光晕主题",
            .themeGlacier: "冰川折射",
            .themeAurora: "极光棱镜",
            .themeAmber: "晨曦暖光",
            .themeMonochrome: "纯净无色",
            .panelPositionTitle: "划词弹窗位置",
            .panelPositionDesc: "选择划词翻译时悬浮岛出现的位置",
            .posNearCursor: "跟随光标",
            .posScreenCenter: "屏幕居中",
            .defaultTargetLangTitle: "默认目标语言",
            .defaultTargetLangDesc: "默认读取本地系统语言，手动修改一次后将持久记忆"
        ],

        .zhHant: [
            .autoDetect: "自動偵測",
            .autoShort: "自動",
            .freeTranslate: "免費翻譯",
            .followSystem: "跟隨系統",

            .inputPlaceholder: "輸入即譯 · 自動偵測語言",
            .editPlaceholder: "編輯原文後按 Enter 重新翻譯…",
            .editHints: "↩ 翻譯 · ⇧↩ 換行 · Esc 收合",
            .clear: "清除",
            .translateAction: "翻譯",
            .translating: "正在翻譯…",
            .streaming: "串流輸出中",
            .selectEngine: "選擇翻譯引擎",
            .selectSourceLanguage: "選擇來源語言",
            .selectTargetLanguage: "選擇目標語言",
            .configureModels: "管理模型",
            .accessibilityBannerPrefix: "開啟輔助使用以啟用選詞懸浮光珠與",
            .openSettingsShort: "前往開啟",
            .tooltipPin: "固定置頂",
            .tooltipUnpin: "取消置頂",
            .tooltipSettings: "偏好設定",
            .tooltipClose: "關閉 (Esc)",
            .tooltipSwitchEngine: "切換翻譯引擎",
            .tooltipSwitchSource: "切換來源語言",
            .tooltipSwitchTarget: "切換目標語言",
            .tooltipSwapLanguages: "快速交換來源與目標語言",
            .tooltipClickEdit: "點擊編輯原文，按 Enter 重新翻譯",
            .tooltipCopySource: "複製原文",
            .tooltipCopyTarget: "複製譯文",
            .tooltipSpeakSource: "朗讀原文",
            .tooltipSpeakTarget: "朗讀譯文",

            .menuTooltip: "Miro · 液態玻璃翻譯",
            .menuTogglePanel: "顯示 / 隱藏查詞視窗",
            .menuTranslateClipboard: "翻譯目前剪貼簿",
            .menuEnableOrb: "啟用選詞懸浮光珠",
            .menuPreferences: "偏好設定與模型…",
            .menuQuit: "結束 Miro",

            .tabEngines: "引擎矩陣",
            .tabShortcuts: "快捷鍵與選詞",
            .tabAppearance: "外觀風格",
            .activeEngineLabel: "目前使用引擎",

            .enginesTitle: "引擎矩陣",
            .enginesSubtitle: "預設免費翻譯開箱即用，亦可隨時切換第三方串流大模型",
            .defaultFreeTitle: "預設免費翻譯",
            .defaultFreeSubtitle: "多語言自動偵測 · 長文自動分段 · 詞性膠囊",
            .activeBadge: "使用中",
            .enableAction: "啟用",
            .inUse: "使用中",
            .editAction: "編輯",
            .routePreference: "線路偏好",
            .freeRouteAuto: "智慧切換 · 優先 Google 極速",
            .freeRouteGoogle: "Google 免費翻譯 · 含詞性釋義",
            .freeRouteMyMemory: "MyMemory 免費備用線路",
            .thirdPartyModels: "第三方 AI 模型",
            .newModel: "新增模型",
            .emptyModelsLine1: "點擊上方任一預設並填入 API Key 即可開啟串流翻譯",
            .emptyModelsLine2: "亦可於懸浮視窗頂欄隨時切換免費翻譯與第三方模型",

            .addModelTitle: "新增第三方模型",
            .editModelTitle: "編輯模型設定",
            .modelModalSubtitle: "相容所有 OpenAI Chat Completions 串流介面",
            .fieldName: "顯示名稱",
            .fieldBaseURL: "介面位址",
            .fieldAPIKey: "API Key",
            .fieldModelID: "模型識別碼",
            .apiKeyPlaceholder: "sk-...（本機 Ollama 可留空）",
            .setAsActiveAfterSave: "儲存後立即切換為目前使用引擎",
            .testConnection: "測試連線",
            .testing: "測試中…",
            .cancel: "取消",
            .save: "儲存",

            .shortcutsTitle: "快捷鍵與選詞",
            .shortcutsSubtitle: "點擊右側鍵帽即可錄製自訂快捷鍵，修改後立即生效",
            .resetDefaults: "重設預設",
            .shortcutToggleTitle: "快速顯示 / 隱藏查詞面板",
            .shortcutToggleDesc: "顯示後自動聚焦輸入框，直接輸入按 Enter 即譯",
            .shortcutSelectionTitle: "選詞快速翻譯",
            .shortcutSelectionDesc: "選取文字後按下即無痕擷取並還原原剪貼簿",
            .pressShortcut: "按下組合鍵…",
            .orbEnableTitle: "選詞後顯示懸浮光珠",
            .orbEnableDesc: "在網頁或文件中選取文字後浮現微型光珠，可於選單列隨時開關",
            .orbHoverTitle: "游標移上光珠自動翻譯",
            .orbHoverDesc: "無需點擊，游標輕觸懸浮光珠即可展開譯文",
            .launchAtLoginTitle: "開機自動啟動 Miro",
            .launchAtLoginDesc: "登入 macOS 後靜默常駐狀態列，不彈窗打擾",
            .axGrantedTitle: "已開啟輔助使用權限",
            .axMissingTitle: "開啟輔助使用以啟用選詞光珠與快捷擷取",
            .axPrivacyNote: "僅於需要時讀取選取文字，不會記錄或上傳任何隱私",
            .refreshAction: "重新整理",
            .grantAction: "前往授權",

            .appearanceTitle: "外觀風格",
            .appearanceSubtitle: "完整適配淺色與深色模式，即時調整原生 Liquid Glass 質感",
            .appLanguageTitle: "介面語言",
            .appLanguageDesc: "即時套用於懸浮面板、設定視窗與狀態列選單",
            .colorModeTitle: "外觀模式",
            .colorModeDesc: "跟隨系統或固定淺色與深色玻璃對比度",
            .modeLight: "淺色",
            .modeDark: "深色",
            .glassStyleTitle: "玻璃通透風格",
            .glassStyleDesc: "極清模式呈現更高透明度的背景折射效果",
            .glassRegular: "標準玻璃",
            .glassClear: "極清玻璃",
            .accentThemeTitle: "折射主題色",
            .themeGlacier: "冰川折射",
            .themeAurora: "極光稜鏡",
            .themeAmber: "晨曦暖光",
            .themeMonochrome: "純淨無色",
            .panelPositionTitle: "彈窗出現位置",
            .panelPositionDesc: "選擇選詞翻譯時懸浮卡片出現的位置",
            .posNearCursor: "跟隨游標",
            .posScreenCenter: "螢幕置中",
            .defaultTargetLangTitle: "預設目標語言",
            .defaultTargetLangDesc: "預設讀取本機系統語言，手動修改一次後將持久記憶"
        ],

        .ja: [
            .autoDetect: "自動検出",
            .autoShort: "自動",
            .freeTranslate: "無料翻訳",
            .followSystem: "システムに従う",

            .inputPlaceholder: "入力して翻訳 · 言語を自動検出",
            .editPlaceholder: "原文を編集して Return で再翻訳…",
            .editHints: "↩ 翻訳 · ⇧↩ 改行 · Esc 閉じる",
            .clear: "クリア",
            .translateAction: "翻訳",
            .translating: "翻訳中…",
            .streaming: "生成中",
            .selectEngine: "翻訳エンジン",
            .selectSourceLanguage: "翻訳元の言語",
            .selectTargetLanguage: "翻訳先の言語",
            .configureModels: "モデル管理",
            .accessibilityBannerPrefix: "ホバーオーブとショートカット翻訳のためアクセシビリティを有効化：",
            .openSettingsShort: "設定を開く",
            .tooltipPin: "最前面に固定",
            .tooltipUnpin: "固定を解除",
            .tooltipSettings: "環境設定",
            .tooltipClose: "閉じる (Esc)",
            .tooltipSwitchEngine: "エンジンを切り替え",
            .tooltipSwitchSource: "翻訳元の言語を切り替え",
            .tooltipSwitchTarget: "翻訳先の言語を切り替え",
            .tooltipSwapLanguages: "言語を入れ替え",
            .tooltipClickEdit: "クリックして編集、Return で翻訳",
            .tooltipCopySource: "原文をコピー",
            .tooltipCopyTarget: "訳文をコピー",
            .tooltipSpeakSource: "原文を読み上げ",
            .tooltipSpeakTarget: "訳文を読み上げ",

            .menuTooltip: "Miro · Liquid Glass 翻訳",
            .menuTogglePanel: "翻訳パネルを表示 / 非表示",
            .menuTranslateClipboard: "クリップボードを翻訳",
            .menuEnableOrb: "選択ホバーオーブを有効にする",
            .menuPreferences: "設定とモデル…",
            .menuQuit: "Miro を終了",

            .tabEngines: "エンジン",
            .tabShortcuts: "ショートカット",
            .tabAppearance: "外観",
            .activeEngineLabel: "現在のエンジン",

            .enginesTitle: "エンジン",
            .enginesSubtitle: "設定不要の無料翻訳、または任意の OpenAI 互換モデルを利用できます",
            .defaultFreeTitle: "無料翻訳（デフォルト）",
            .defaultFreeSubtitle: "多言語自動検出 · 長文自動分割 · 品詞タグ",
            .activeBadge: "使用中",
            .enableAction: "使用",
            .inUse: "使用中",
            .editAction: "編集",
            .routePreference: "接続ルート",
            .freeRouteAuto: "自動切替 · Google 優先＋予備",
            .freeRouteGoogle: "Google 無料翻訳 · 辞書タグ付き",
            .freeRouteMyMemory: "MyMemory 無料翻訳 · 予備ルート",
            .thirdPartyModels: "サードパーティ AI モデル",
            .newModel: "モデル追加",
            .emptyModelsLine1: "上のプリセットを選び API キーを入力するとストリーミング翻訳が使えます",
            .emptyModelsLine2: "フローティングカード上部のバーからいつでもエンジンを切り替え可能です",

            .addModelTitle: "AI モデルを追加",
            .editModelTitle: "モデル設定を編集",
            .modelModalSubtitle: "OpenAI 互換の Chat Completions API に対応しています",
            .fieldName: "表示名",
            .fieldBaseURL: "ベース URL",
            .fieldAPIKey: "API キー",
            .fieldModelID: "モデル名",
            .apiKeyPlaceholder: "sk-...（ローカル Ollama は空欄可）",
            .setAsActiveAfterSave: "保存後すぐに現在のエンジンに設定",
            .testConnection: "接続テスト",
            .testing: "テスト中…",
            .cancel: "キャンセル",
            .save: "保存",

            .shortcutsTitle: "ショートカットと選択翻訳",
            .shortcutsSubtitle: "キーキャップをクリックして独自のショートカットを登録できます",
            .resetDefaults: "リセット",
            .shortcutToggleTitle: "翻訳パネルを表示 / 非表示",
            .shortcutToggleDesc: "表示時に入力欄へ自動フォーカスし、そのまま入力して翻訳できます",
            .shortcutSelectionTitle: "選択テキストを翻訳",
            .shortcutSelectionDesc: "クリップボードを上書きせずに選択中のテキストを翻訳します",
            .pressShortcut: "キーを押す…",
            .orbEnableTitle: "選択時にフローティングオーブを表示",
            .orbEnableDesc: "ブラウザやエディタでテキスト選択時に小さなオーブを表示します",
            .orbHoverTitle: "ホバーで自動翻訳",
            .orbHoverDesc: "クリック不要でカーソルを合わせるだけで翻訳を開きます",
            .launchAtLoginTitle: "ログイン時に自動起動",
            .launchAtLoginDesc: "macOS ログイン後にメニューバーへ静かに常駐します",
            .axGrantedTitle: "アクセシビリティ権限が有効です",
            .axMissingTitle: "選択オーブとショートカット翻訳にアクセシビリティ権限が必要です",
            .axPrivacyNote: "選択テキストの取得のみに使用し、記録や送信は一切行いません",
            .refreshAction: "更新",
            .grantAction: "許可する",

            .appearanceTitle: "外観",
            .appearanceSubtitle: "ライト・ダーク両モードに最適化したネイティブ Liquid Glass デザイン",
            .appLanguageTitle: "表示言語",
            .appLanguageDesc: "パネル・設定・メニューバーへ即座に反映されます",
            .colorModeTitle: "テーマモード",
            .colorModeDesc: "システム設定に従うか、ライト・ダークを固定します",
            .modeLight: "ライト",
            .modeDark: "ダーク",
            .glassStyleTitle: "ガラススタイル",
            .glassStyleDesc: "クリアモードは背景の屈折と透過度がより高くなります",
            .glassRegular: "標準",
            .glassClear: "クリア",
            .accentThemeTitle: "屈折アクセント",
            .themeGlacier: "グレイシャー",
            .themeAurora: "オーロラ",
            .themeAmber: "アンバー",
            .themeMonochrome: "ピュア",
            .panelPositionTitle: "表示位置",
            .panelPositionDesc: "選択翻訳時にフローティングカードを表示する位置",
            .posNearCursor: "カーソル付近",
            .posScreenCenter: "画面中央",
            .defaultTargetLangTitle: "デフォルト翻訳先言語",
            .defaultTargetLangDesc: "初期値はシステム言語を読み込み、一度手動変更すると記憶します"
        ],

        .ko: [
            .autoDetect: "자동 감지",
            .autoShort: "자동",
            .freeTranslate: "무료 번역",
            .followSystem: "시스템 설정",

            .inputPlaceholder: "입력하여 번역 · 언어 자동 감지",
            .editPlaceholder: "원문을 수정하고 Return 키를 누르세요…",
            .editHints: "↩ 번역 · ⇧↩ 줄바꿈 · Esc 닫기",
            .clear: "지우기",
            .translateAction: "번역",
            .translating: "번역 중…",
            .streaming: "생성 중",
            .selectEngine: "번역 엔진 선택",
            .selectSourceLanguage: "원본 언어 선택",
            .selectTargetLanguage: "대상 언어 선택",
            .configureModels: "모델 관리",
            .accessibilityBannerPrefix: "호버 오브 및 단축키 번역을 위해 손쉬운 사용 허용:",
            .openSettingsShort: "허용하기",
            .tooltipPin: "항상 위에 고정",
            .tooltipUnpin: "고정 해제",
            .tooltipSettings: "환경설정",
            .tooltipClose: "닫기 (Esc)",
            .tooltipSwitchEngine: "번역 엔진 변경",
            .tooltipSwitchSource: "원본 언어 변경",
            .tooltipSwitchTarget: "대상 언어 변경",
            .tooltipSwapLanguages: "원본과 대상 언어 바꾸기",
            .tooltipClickEdit: "클릭하여 편집, Return으로 번역",
            .tooltipCopySource: "원문 복사",
            .tooltipCopyTarget: "번역문 복사",
            .tooltipSpeakSource: "원문 듣기",
            .tooltipSpeakTarget: "번역문 듣기",

            .menuTooltip: "Miro · Liquid Glass 번역기",
            .menuTogglePanel: "번역 패널 열기 / 닫기",
            .menuTranslateClipboard: "클립보드 번역",
            .menuEnableOrb: "선택 호버 오브 활성화",
            .menuPreferences: "설정 및 모델…",
            .menuQuit: "Miro 종료",

            .tabEngines: "엔진",
            .tabShortcuts: "단축키",
            .tabAppearance: "외관",
            .activeEngineLabel: "활성 엔진",

            .enginesTitle: "번역 엔진",
            .enginesSubtitle: "별도 설정 없는 무료 번역 또는 OpenAI 호환 스트리밍 AI 모델을 사용하세요",
            .defaultFreeTitle: "기본 무료 번역",
            .defaultFreeSubtitle: "다국어 자동 감지 · 장문 자동 분할 · 품사 태그",
            .activeBadge: "사용 중",
            .enableAction: "사용",
            .inUse: "사용 중",
            .editAction: "편집",
            .routePreference: "번역 경로",
            .freeRouteAuto: "스마트 전환 · Google 우선 및 예비",
            .freeRouteGoogle: "Google 무료 번역 · 사전 태그 포함",
            .freeRouteMyMemory: "MyMemory 무료 번역 · 예비 경로",
            .thirdPartyModels: "외부 AI 모델",
            .newModel: "모델 추가",
            .emptyModelsLine1: "위 프리셋을 선택하고 API 키를 입력하면 스트리밍 AI 번역이 활성화됩니다",
            .emptyModelsLine2: "플로팅 카드 상단 바에서 언제든 엔진을 전환할 수 있습니다",

            .addModelTitle: "AI 모델 추가",
            .editModelTitle: "모델 설정 편집",
            .modelModalSubtitle: "모든 OpenAI 호환 Chat Completions 엔드포인트를 지원합니다",
            .fieldName: "표시 이름",
            .fieldBaseURL: "기본 URL",
            .fieldAPIKey: "API 키",
            .fieldModelID: "모델 ID",
            .apiKeyPlaceholder: "sk-... (로컬 Ollama는 비워둘 수 있음)",
            .setAsActiveAfterSave: "저장 후 바로 활성 엔진으로 전환",
            .testConnection: "연결 테스트",
            .testing: "테스트 중…",
            .cancel: "취소",
            .save: "저장",

            .shortcutsTitle: "단축키 및 선택 번역",
            .shortcutsSubtitle: "오른쪽 키캡을 클릭해 단축키를 녹화하면 즉시 적용됩니다",
            .resetDefaults: "초기화",
            .shortcutToggleTitle: "플로팅 패널 열기 / 닫기",
            .shortcutToggleDesc: "패널이 열리면 입력창에 자동 포커스되어 바로 입력할 수 있습니다",
            .shortcutSelectionTitle: "선택 텍스트 번역",
            .shortcutSelectionDesc: "클립보드를 덮어쓰지 않고 선택한 텍스트를 바로 번역합니다",
            .pressShortcut: "단축키 입력…",
            .orbEnableTitle: "텍스트 선택 시 플로팅 오브 표시",
            .orbEnableDesc: "브라우저나 문서에서 텍스트를 선택하면 커서 옆에 작은 오브가 나타납니다",
            .orbHoverTitle: "오브에 마우스를 올리면 자동 번역",
            .orbHoverDesc: "클릭하지 않고 커서만 올려도 즉시 번역 카드가 열립니다",
            .launchAtLoginTitle: "로그인 시 자동 실행",
            .launchAtLoginDesc: "macOS 로그인 후 팝업 없이 메뉴 막대에 조용히 상주합니다",
            .axGrantedTitle: "손쉬운 사용 권한이 허용되었습니다",
            .axMissingTitle: "선택 오브 및 단축키 번역을 위해 손쉬운 사용 권한이 필요합니다",
            .axPrivacyNote: "필요할 때 선택한 텍스트를 읽는 용도로만 사용되며 기록하지 않습니다",
            .refreshAction: "새로고침",
            .grantAction: "허용",

            .appearanceTitle: "외관",
            .appearanceSubtitle: "네이티브 macOS Liquid Glass로 라이트 및 다크 모드를 정교하게 지원합니다",
            .appLanguageTitle: "인터페이스 언어",
            .appLanguageDesc: "패널, 설정 창, 메뉴 막대에 즉시 적용됩니다",
            .colorModeTitle: "테마 모드",
            .colorModeDesc: "시스템 설정을 따르거나 라이트·다크 글래스 대비를 고정합니다",
            .modeLight: "라이트",
            .modeDark: "다크",
            .glassStyleTitle: "글래스 스타일",
            .glassStyleDesc: "클리어 스타일은 배경 굴절과 투명도를 더 높게 표현합니다",
            .glassRegular: "기본",
            .glassClear: "클리어",
            .accentThemeTitle: "굴절 액센트",
            .themeGlacier: "글래시어",
            .themeAurora: "오로라",
            .themeAmber: "앰버",
            .themeMonochrome: "퓨어",
            .panelPositionTitle: "팝업 위치",
            .panelPositionDesc: "선택 번역 시 플로팅 카드가 나타나는 위치를 설정합니다",
            .posNearCursor: "커서 근처",
            .posScreenCenter: "화면 중앙",
            .defaultTargetLangTitle: "기본 대상 언어",
            .defaultTargetLangDesc: "처음에는 시스템 언어를 따르며, 한 번 수동 변경하면 기억합니다"
        ],

        .fr: [
            .autoDetect: "Détection auto",
            .autoShort: "Auto",
            .freeTranslate: "Traduction gratuite",
            .followSystem: "Système",

            .inputPlaceholder: "Saisissez pour traduire · Détection auto",
            .editPlaceholder: "Modifiez le texte puis appuyez sur Entrée…",
            .editHints: "↩ Traduire · ⇧↩ Ligne · Esc Fermer",
            .clear: "Effacer",
            .translateAction: "Traduire",
            .translating: "Traduction…",
            .streaming: "Diffusion…",
            .selectEngine: "Moteur de traduction",
            .selectSourceLanguage: "Langue source",
            .selectTargetLanguage: "Langue cible",
            .configureModels: "Gérer les modèles",
            .accessibilityBannerPrefix: "Activez l’accessibilité pour l’orbe et",
            .openSettingsShort: "Activer",
            .tooltipPin: "Épingler",
            .tooltipUnpin: "Détacher",
            .tooltipSettings: "Préférences",
            .tooltipClose: "Fermer (Esc)",
            .tooltipSwitchEngine: "Changer de moteur",
            .tooltipSwitchSource: "Changer la langue source",
            .tooltipSwitchTarget: "Changer la langue cible",
            .tooltipSwapLanguages: "Inverser les langues",
            .tooltipClickEdit: "Cliquer pour modifier, Entrée pour traduire",
            .tooltipCopySource: "Copier l’original",
            .tooltipCopyTarget: "Copier la traduction",
            .tooltipSpeakSource: "Écouter l’original",
            .tooltipSpeakTarget: "Écouter la traduction",

            .menuTooltip: "Miro · Traducteur Liquid Glass",
            .menuTogglePanel: "Afficher / Masquer le panneau",
            .menuTranslateClipboard: "Traduire le presse-papiers",
            .menuEnableOrb: "Orbe de sélection au survol",
            .menuPreferences: "Préférences et modèles…",
            .menuQuit: "Quitter Miro",

            .tabEngines: "Moteurs",
            .tabShortcuts: "Raccourcis",
            .tabAppearance: "Apparence",
            .activeEngineLabel: "Moteur actif",

            .enginesTitle: "Moteurs",
            .enginesSubtitle: "Traduction gratuite prête à l’emploi ou tout modèle IA compatible OpenAI",
            .defaultFreeTitle: "Traduction gratuite par défaut",
            .defaultFreeSubtitle: "Détection auto · Découpage long texte · Tags lexicaux",
            .activeBadge: "Actif",
            .enableAction: "Activer",
            .inUse: "Actif",
            .editAction: "Modifier",
            .routePreference: "Itinéraire",
            .freeRouteAuto: "Intelligent · Google prioritaire avec secours",
            .freeRouteGoogle: "Google Gratuit · Avec tags lexicaux",
            .freeRouteMyMemory: "MyMemory Gratuit · Secours",
            .thirdPartyModels: "Modèles IA tiers",
            .newModel: "Nouveau modèle",
            .emptyModelsLine1: "Choisissez un préréglage ci-dessus et saisissez votre clé API",
            .emptyModelsLine2: "Changez de moteur à tout moment depuis la barre supérieure",

            .addModelTitle: "Ajouter un modèle IA",
            .editModelTitle: "Modifier le modèle",
            .modelModalSubtitle: "Compatible avec toute API OpenAI Chat Completions",
            .fieldName: "Nom",
            .fieldBaseURL: "URL de base",
            .fieldAPIKey: "Clé API",
            .fieldModelID: "Modèle",
            .apiKeyPlaceholder: "sk-... (facultatif pour Ollama local)",
            .setAsActiveAfterSave: "Activer ce moteur après l’enregistrement",
            .testConnection: "Tester",
            .testing: "Test…",
            .cancel: "Annuler",
            .save: "Enregistrer",

            .shortcutsTitle: "Raccourcis et capture",
            .shortcutsSubtitle: "Cliquez sur une touche pour enregistrer votre raccourci",
            .resetDefaults: "Réinitialiser",
            .shortcutToggleTitle: "Afficher / Masquer le panneau",
            .shortcutToggleDesc: "Place le curseur dans le champ pour saisir immédiatement",
            .shortcutSelectionTitle: "Traduire la sélection",
            .shortcutSelectionDesc: "Capture le texte sélectionné sans altérer votre presse-papiers",
            .pressShortcut: "Touches…",
            .orbEnableTitle: "Afficher l’orbe de sélection",
            .orbEnableDesc: "Apparaît près du texte sélectionné dans les navigateurs et éditeurs",
            .orbHoverTitle: "Survoler l’orbe pour traduire",
            .orbHoverDesc: "Passez simplement le curseur sur l’orbe sans cliquer",
            .launchAtLoginTitle: "Lancer Miro à l’ouverture de session",
            .launchAtLoginDesc: "Démarre discrètement dans la barre des menus",
            .axGrantedTitle: "Autorisation d’accessibilité accordée",
            .axMissingTitle: "Autorisez l’accessibilité pour l’orbe et la capture",
            .axPrivacyNote: "Utilisé uniquement pour lire la sélection à la demande.",
            .refreshAction: "Actualiser",
            .grantAction: "Autoriser",

            .appearanceTitle: "Apparence",
            .appearanceSubtitle: "Optimisé pour les modes Clair et Sombre avec Liquid Glass natif",
            .appLanguageTitle: "Langue de l’interface",
            .appLanguageDesc: "Appliquée immédiatement au panneau, aux réglages et au menu",
            .colorModeTitle: "Mode d’apparence",
            .colorModeDesc: "Suit le système ou verrouille le contraste Clair / Sombre",
            .modeLight: "Clair",
            .modeDark: "Sombre",
            .glassStyleTitle: "Style de verre",
            .glassStyleDesc: "Le mode Clair offre une réfraction plus transparente",
            .glassRegular: "Standard",
            .glassClear: "Transparent",
            .accentThemeTitle: "Teinte réfractive",
            .themeGlacier: "Glacier",
            .themeAurora: "Aurore",
            .themeAmber: "Ambre",
            .themeMonochrome: "Pur",
            .panelPositionTitle: "Position du panneau",
            .panelPositionDesc: "Emplacement d’apparition lors d’une traduction sélectionnée",
            .posNearCursor: "Près du curseur",
            .posScreenCenter: "Centre",
            .defaultTargetLangTitle: "Langue cible par défaut",
            .defaultTargetLangDesc: "Suit la langue système jusqu’à votre première modification"
        ],

        .de: [
            .autoDetect: "Automatisch",
            .autoShort: "Auto",
            .freeTranslate: "Kostenlos",
            .followSystem: "System",

            .inputPlaceholder: "Zum Übersetzen eingeben · Automatisch",
            .editPlaceholder: "Text bearbeiten und Enter drücken…",
            .editHints: "↩ Übersetzen · ⇧↩ Umbruch · Esc Schließen",
            .clear: "Leeren",
            .translateAction: "Übersetzen",
            .translating: "Übersetzen…",
            .streaming: "Streaming…",
            .selectEngine: "Übersetzungs-Engine",
            .selectSourceLanguage: "Ausgangssprache",
            .selectTargetLanguage: "Zielsprache",
            .configureModels: "Modelle verwalten",
            .accessibilityBannerPrefix: "Bedienungshilfen aktivieren für Orb &",
            .openSettingsShort: "Aktivieren",
            .tooltipPin: "Anheften",
            .tooltipUnpin: "Lösen",
            .tooltipSettings: "Einstellungen",
            .tooltipClose: "Schließen (Esc)",
            .tooltipSwitchEngine: "Engine wechseln",
            .tooltipSwitchSource: "Ausgangssprache wählen",
            .tooltipSwitchTarget: "Zielsprache wählen",
            .tooltipSwapLanguages: "Sprachen tauschen",
            .tooltipClickEdit: "Klicken zum Bearbeiten, Enter zum Übersetzen",
            .tooltipCopySource: "Original kopieren",
            .tooltipCopyTarget: "Übersetzung kopieren",
            .tooltipSpeakSource: "Original vorlesen",
            .tooltipSpeakTarget: "Übersetzung vorlesen",

            .menuTooltip: "Miro · Liquid Glass Übersetzer",
            .menuTogglePanel: "Panel ein- / ausblenden",
            .menuTranslateClipboard: "Zwischenablage übersetzen",
            .menuEnableOrb: "Auswahl-Orb anzeigen",
            .menuPreferences: "Einstellungen & Modelle…",
            .menuQuit: "Miro beenden",

            .tabEngines: "Engines",
            .tabShortcuts: "Kurzbefehle",
            .tabAppearance: "Erscheinung",
            .activeEngineLabel: "Aktive Engine",

            .enginesTitle: "Engines",
            .enginesSubtitle: "Sofort nutzbare Gratis-Übersetzung oder jedes OpenAI-kompatible KI-Modell",
            .defaultFreeTitle: "Standard-Gratisübersetzung",
            .defaultFreeSubtitle: "Auto-Erkennung · Langtext-Teilung · Wortart-Tags",
            .activeBadge: "Aktiv",
            .enableAction: "Nutzen",
            .inUse: "Aktiv",
            .editAction: "Bearbeiten",
            .routePreference: "Route",
            .freeRouteAuto: "Smart · Google primär mit Fallback",
            .freeRouteGoogle: "Google Gratis · Mit Wörterbuch-Tags",
            .freeRouteMyMemory: "MyMemory Gratis · Reserve",
            .thirdPartyModels: "Externe KI-Modelle",
            .newModel: "Neues Modell",
            .emptyModelsLine1: "Wähle oben eine Vorlage und gib deinen API-Key ein",
            .emptyModelsLine2: "Wechsle Engines jederzeit über die obere Leiste",

            .addModelTitle: "KI-Modell hinzufügen",
            .editModelTitle: "Modell bearbeiten",
            .modelModalSubtitle: "Kompatibel mit jedem OpenAI Chat Completions Endpunkt",
            .fieldName: "Name",
            .fieldBaseURL: "Basis-URL",
            .fieldAPIKey: "API-Key",
            .fieldModelID: "Modell",
            .apiKeyPlaceholder: "sk-... (optional für lokales Ollama)",
            .setAsActiveAfterSave: "Nach dem Speichern direkt aktivieren",
            .testConnection: "Testen",
            .testing: "Prüfe…",
            .cancel: "Abbrechen",
            .save: "Sichern",

            .shortcutsTitle: "Kurzbefehle & Auswahl",
            .shortcutsSubtitle: "Klicke auf eine Taste, um einen eigenen Kurzbefehl aufzunehmen",
            .resetDefaults: "Zurücksetzen",
            .shortcutToggleTitle: "Panel ein- / ausblenden",
            .shortcutToggleDesc: "Fokussiert sofort das Eingabefeld zum Direktlosschreiben",
            .shortcutSelectionTitle: "Auswahl übersetzen",
            .shortcutSelectionDesc: "Erfasst markierten Text ohne die Zwischenablage zu überschreiben",
            .pressShortcut: "Tasten…",
            .orbEnableTitle: "Auswahl-Orb anzeigen",
            .orbEnableDesc: "Erscheint neben markiertem Text in Browsern und Editoren",
            .orbHoverTitle: "Beim Darüberfahren übersetzen",
            .orbHoverDesc: "Einfach mit dem Zeiger über den Orb fahren – ohne Klick",
            .launchAtLoginTitle: "Bei Anmeldung starten",
            .launchAtLoginDesc: "Startet unauffällig in der Menüleiste",
            .axGrantedTitle: "Bedienungshilfen sind aktiviert",
            .axMissingTitle: "Bedienungshilfen für Auswahl-Orb und Kurzbefehl erlauben",
            .axPrivacyNote: "Wird nur zum Lesen markierten Textes genutzt. Keine Speicherung.",
            .refreshAction: "Aktualisieren",
            .grantAction: "Erlauben",

            .appearanceTitle: "Erscheinung",
            .appearanceSubtitle: "Abgestimmt auf Hell- und Dunkelmodus mit nativem Liquid Glass",
            .appLanguageTitle: "App-Sprache",
            .appLanguageDesc: "Gilt sofort für Panel, Einstellungen und Menüleiste",
            .colorModeTitle: "Darstellung",
            .colorModeDesc: "Folgt dem System oder fixiert Hell / Dunkel",
            .modeLight: "Hell",
            .modeDark: "Dunkel",
            .glassStyleTitle: "Glas-Stil",
            .glassStyleDesc: "Klar bietet eine höhere Hintergrundtransparenz",
            .glassRegular: "Standard",
            .glassClear: "Klar",
            .accentThemeTitle: "Lichtakzent",
            .themeGlacier: "Gletscher",
            .themeAurora: "Aurora",
            .themeAmber: "Bernstein",
            .themeMonochrome: "Pur",
            .panelPositionTitle: "Popup-Position",
            .panelPositionDesc: "Wo die Karte bei Auswahlübersetzung erscheint",
            .posNearCursor: "Am Zeiger",
            .posScreenCenter: "Bildschirmmitte",
            .defaultTargetLangTitle: "Standard-Zielsprache",
            .defaultTargetLangDesc: "Folgt der Systemsprache bis zur ersten manuellen Änderung"
        ],

        .es: [
            .autoDetect: "Automático",
            .autoShort: "Auto",
            .freeTranslate: "Traducción gratis",
            .followSystem: "Sistema",

            .inputPlaceholder: "Escribe para traducir · Detección auto",
            .editPlaceholder: "Edita el texto y pulsa Intro…",
            .editHints: "↩ Traducir · ⇧↩ Salto · Esc Cerrar",
            .clear: "Borrar",
            .translateAction: "Traducir",
            .translating: "Traduciendo…",
            .streaming: "Generando…",
            .selectEngine: "Motor de traducción",
            .selectSourceLanguage: "Idioma de origen",
            .selectTargetLanguage: "Idioma de destino",
            .configureModels: "Gestionar modelos",
            .accessibilityBannerPrefix: "Activa Accesibilidad para el orbe y",
            .openSettingsShort: "Activar",
            .tooltipPin: "Fijar arriba",
            .tooltipUnpin: "Desfijar",
            .tooltipSettings: "Ajustes",
            .tooltipClose: "Cerrar (Esc)",
            .tooltipSwitchEngine: "Cambiar motor",
            .tooltipSwitchSource: "Cambiar idioma origen",
            .tooltipSwitchTarget: "Cambiar idioma destino",
            .tooltipSwapLanguages: "Intercambiar idiomas",
            .tooltipClickEdit: "Clic para editar, Intro para traducir",
            .tooltipCopySource: "Copiar origen",
            .tooltipCopyTarget: "Copiar traducción",
            .tooltipSpeakSource: "Escuchar origen",
            .tooltipSpeakTarget: "Escuchar traducción",

            .menuTooltip: "Miro · Traductor Liquid Glass",
            .menuTogglePanel: "Mostrar / Ocultar panel",
            .menuTranslateClipboard: "Traducir portapapeles",
            .menuEnableOrb: "Orbe flotante al seleccionar",
            .menuPreferences: "Ajustes y modelos…",
            .menuQuit: "Salir de Miro",

            .tabEngines: "Motores",
            .tabShortcuts: "Atajos",
            .tabAppearance: "Apariencia",
            .activeEngineLabel: "Motor activo",

            .enginesTitle: "Motores",
            .enginesSubtitle: "Traducción gratuita lista para usar o cualquier modelo compatible con OpenAI",
            .defaultFreeTitle: "Traducción gratuita predeterminada",
            .defaultFreeSubtitle: "Detección auto · División inteligente · Etiquetas gramaticales",
            .activeBadge: "Activo",
            .enableAction: "Usar",
            .inUse: "Activo",
            .editAction: "Editar",
            .routePreference: "Ruta",
            .freeRouteAuto: "Inteligente · Google principal con respaldo",
            .freeRouteGoogle: "Google Gratis · Con diccionario",
            .freeRouteMyMemory: "MyMemory Gratis · Respaldo",
            .thirdPartyModels: "Modelos de IA externos",
            .newModel: "Nuevo modelo",
            .emptyModelsLine1: "Elige una plantilla arriba e introduce tu API Key para activar IA",
            .emptyModelsLine2: "Cambia de motor en cualquier momento desde la barra superior",

            .addModelTitle: "Añadir modelo de IA",
            .editModelTitle: "Editar modelo",
            .modelModalSubtitle: "Compatible con cualquier API OpenAI Chat Completions",
            .fieldName: "Nombre",
            .fieldBaseURL: "URL base",
            .fieldAPIKey: "API Key",
            .fieldModelID: "Modelo",
            .apiKeyPlaceholder: "sk-... (opcional para Ollama local)",
            .setAsActiveAfterSave: "Activar este motor al guardar",
            .testConnection: "Probar",
            .testing: "Probando…",
            .cancel: "Cancelar",
            .save: "Guardar",

            .shortcutsTitle: "Atajos y captura",
            .shortcutsSubtitle: "Haz clic en una tecla para grabar un atajo personalizado",
            .resetDefaults: "Restablecer",
            .shortcutToggleTitle: "Mostrar / Ocultar panel",
            .shortcutToggleDesc: "Enfoca el campo automáticamente para escribir al instante",
            .shortcutSelectionTitle: "Traducir selección",
            .shortcutSelectionDesc: "Captura el texto seleccionado sin sobrescribir tu portapapeles",
            .pressShortcut: "Pulsa teclas…",
            .orbEnableTitle: "Mostrar orbe al seleccionar texto",
            .orbEnableDesc: "Aparece junto al texto seleccionado en navegadores y editores",
            .orbHoverTitle: "Traducir al pasar sobre el orbe",
            .orbHoverDesc: "Desliza el cursor sobre el orbe sin necesidad de hacer clic",
            .launchAtLoginTitle: "Iniciar Miro al arrancar",
            .launchAtLoginDesc: "Se inicia en silencio en la barra de menús",
            .axGrantedTitle: "Permiso de Accesibilidad concedido",
            .axMissingTitle: "Activa Accesibilidad para el orbe y la captura por atajo",
            .axPrivacyNote: "Solo se usa para leer el texto seleccionado cuando lo solicitas.",
            .refreshAction: "Actualizar",
            .grantAction: "Permitir",

            .appearanceTitle: "Apariencia",
            .appearanceSubtitle: "Ajustado para modo Claro y Oscuro con Liquid Glass nativo",
            .appLanguageTitle: "Idioma de interfaz",
            .appLanguageDesc: "Se aplica al instante al panel, ajustes y barra de menús",
            .colorModeTitle: "Tema",
            .colorModeDesc: "Sigue el sistema o fija el contraste Claro / Oscuro",
            .modeLight: "Claro",
            .modeDark: "Oscuro",
            .glassStyleTitle: "Estilo de cristal",
            .glassStyleDesc: "Transparente ofrece mayor refracción del fondo",
            .glassRegular: "Estándar",
            .glassClear: "Transparente",
            .accentThemeTitle: "Acento refractivo",
            .themeGlacier: "Glaciar",
            .themeAurora: "Aurora",
            .themeAmber: "Ámbar",
            .themeMonochrome: "Puro",
            .panelPositionTitle: "Posición del panel",
            .panelPositionDesc: "Dónde aparece la tarjeta al traducir una selección",
            .posNearCursor: "Junto al cursor",
            .posScreenCenter: "Centro",
            .defaultTargetLangTitle: "Idioma de destino predeterminado",
            .defaultTargetLangDesc: "Sigue el idioma del sistema hasta que lo cambies manualmente"
        ]
    ]
}
