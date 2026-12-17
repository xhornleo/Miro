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

    var nativeDisplayName: String {
        switch self {
        case .system: return L10n.text(.followSystem, language: Self.resolvedSystemLanguage)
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

enum L10nKey: String {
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
            .editHints: "↩ 翻譯 · ⇧↩ 換行 · Esc 關閉",
            .clear: "清除",
            .translateAction: "翻譯",
            .translating: "翻譯中…",
            .streaming: "串流輸出中",
            .selectEngine: "選擇翻譯引擎",
            .selectSourceLanguage: "選擇來源語言",
            .selectTargetLanguage: "選擇目標語言",
            .configureModels: "管理模型",
            .accessibilityBannerPrefix: "開啟輔助使用以啟用選詞浮標與",
            .openSettingsShort: "前往開啟",
            .menuTooltip: "Miro · 液態玻璃翻譯",
            .menuTogglePanel: "顯示 / 隱藏查詞視窗",
            .menuTranslateClipboard: "翻譯剪貼簿內容",
            .menuEnableOrb: "啟用選詞懸浮光珠",
            .menuPreferences: "偏好設定與模型…",
            .menuQuit: "結束 Miro",

            .tabEngines: "引擎矩陣",
            .tabShortcuts: "快捷鍵與選詞",
            .tabAppearance: "外觀風格",
            .activeEngineLabel: "目前使用引擎",

            .enginesTitle: "引擎矩陣",
            .enginesSubtitle: "免設定免費翻譯，亦支援所有 OpenAI 相容串流模型",
            .defaultFreeTitle: "預設免費翻譯",
            .defaultFreeSubtitle: "多語言自動偵測 · 長文自動分段 · 詞性膠囊",
            .activeBadge: "使用中",
            .enableAction: "啟用",
            .inUse: "使用中",
            .editAction: "編輯",
            .routePreference: "線路偏好",
            .thirdPartyModels: "第三方 AI 模型",
            .newModel: "新增模型",
            .addModelTitle: "新增第三方模型",
            .editModelTitle: "編輯模型設定",
            .cancel: "取消",
            .save: "儲存",

            .shortcutsTitle: "快捷鍵與選詞",
            .shortcutsSubtitle: "點擊鍵帽即可錄製自訂快捷鍵，立即生效",
            .resetDefaults: "重設預設",
            .shortcutToggleTitle: "快速顯示 / 隱藏面板",
            .shortcutSelectionTitle: "選詞快速翻譯",
            .pressShortcut: "按下組合鍵…",
            .orbEnableTitle: "選詞後顯示懸浮光珠",
            .orbHoverTitle: "游標移上光珠自動翻譯",
            .launchAtLoginTitle: "開機自動啟動 Miro",
            .refreshAction: "重新整理",
            .grantAction: "前往授權",

            .appearanceTitle: "外觀風格",
            .appearanceSubtitle: "完整支援淺色與深色模式的原生 Liquid Glass 質感",
            .appLanguageTitle: "介面語言",
            .colorModeTitle: "外觀模式",
            .modeLight: "淺色",
            .modeDark: "深色",
            .glassStyleTitle: "玻璃質感",
            .glassRegular: "標準玻璃",
            .glassClear: "極清玻璃",
            .accentThemeTitle: "折射主題",
            .panelPositionTitle: "彈窗位置",
            .posNearCursor: "跟隨游標",
            .posScreenCenter: "螢幕置中",
            .defaultTargetLangTitle: "預設目標語言",
            .defaultTargetLangDesc: "預設讀取系統語言，手動修改一次後將持久記憶"
        ],
        .ja: [
            .autoDetect: "自動検出",
            .autoShort: "自動",
            .freeTranslate: "無料翻訳",
            .followSystem: "システムに従う",
            .inputPlaceholder: "入力して翻訳 · 言語を自動検出",
            .editHints: "↩ 翻訳 · ⇧↩ 改行 · Esc 閉じる",
            .clear: "クリア",
            .translateAction: "翻訳",
            .translating: "翻訳中…",
            .streaming: "生成中",
            .selectEngine: "翻訳エンジン",
            .selectSourceLanguage: "翻訳元の言語",
            .selectTargetLanguage: "翻訳先の言語",
            .configureModels: "モデル管理",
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
            .defaultFreeTitle: "無料翻訳（デフォルト）",
            .thirdPartyModels: "サードパーティ AI モデル",
            .newModel: "モデル追加",
            .shortcutsTitle: "ショートカットと選択翻訳",
            .resetDefaults: "リセット",
            .shortcutToggleTitle: "パネルの表示 / 非表示",
            .shortcutSelectionTitle: "選択テキストを翻訳",
            .orbEnableTitle: "選択時にフローティングオーブを表示",
            .orbHoverTitle: "ホバーで自動翻訳",
            .launchAtLoginTitle: "ログイン時に自動起動",
            .appearanceTitle: "外観",
            .appLanguageTitle: "表示言語",
            .colorModeTitle: "カラーモード",
            .modeLight: "ライト",
            .modeDark: "ダーク",
            .glassStyleTitle: "ガラススタイル",
            .glassRegular: "標準",
            .glassClear: "クリア",
            .defaultTargetLangTitle: "デフォルト翻訳先言語",
            .defaultTargetLangDesc: "初期値はシステム言語を使用し、手動変更後は記憶します",
            .cancel: "キャンセル",
            .save: "保存"
        ],
        .ko: [
            .autoDetect: "자동 감지",
            .autoShort: "자동",
            .freeTranslate: "무료 번역",
            .followSystem: "시스템 설정",
            .inputPlaceholder: "입력하여 번역 · 언어 자동 감지",
            .editHints: "↩ 번역 · ⇧↩ 줄바꿈 · Esc 닫기",
            .clear: "지우기",
            .translateAction: "번역",
            .translating: "번역 중…",
            .streaming: "생성 중",
            .selectEngine: "번역 엔진",
            .selectSourceLanguage: "원본 언어",
            .selectTargetLanguage: "대상 언어",
            .configureModels: "모델 관리",
            .menuTogglePanel: "번역 패널 열기 / 닫기",
            .menuTranslateClipboard: "클립보드 번역",
            .menuEnableOrb: "드래그 호버 오브 사용",
            .menuPreferences: "설정 및 모델…",
            .menuQuit: "Miro 종료",
            .tabEngines: "엔진",
            .tabShortcuts: "단축키",
            .tabAppearance: "외관",
            .activeEngineLabel: "활성 엔진",
            .enginesTitle: "엔진",
            .defaultFreeTitle: "기본 무료 번역",
            .thirdPartyModels: "외부 AI 모델",
            .newModel: "모델 추가",
            .shortcutsTitle: "단축키 및 선택 번역",
            .resetDefaults: "초기화",
            .shortcutToggleTitle: "패널 열기 / 닫기",
            .shortcutSelectionTitle: "선택 텍스트 번역",
            .orbEnableTitle: "텍스트 선택 시 플로팅 오브 표시",
            .orbHoverTitle: "마우스 올리면 자동 번역",
            .launchAtLoginTitle: "로그인 시 자동 실행",
            .appearanceTitle: "외관",
            .appLanguageTitle: "인터페이스 언어",
            .colorModeTitle: "테마 모드",
            .modeLight: "라이트",
            .modeDark: "다크",
            .glassStyleTitle: "글래스 스타일",
            .glassRegular: "기본",
            .glassClear: "클리어",
            .defaultTargetLangTitle: "기본 대상 언어",
            .defaultTargetLangDesc: "처음에는 시스템 언어를 따르며, 수동 변경 후 기억됩니다",
            .cancel: "취소",
            .save: "저장"
        ],
        .fr: [
            .autoDetect: "Détection auto",
            .autoShort: "Auto",
            .freeTranslate: "Traduction gratuite",
            .followSystem: "Système",
            .inputPlaceholder: "Saisissez pour traduire…",
            .clear: "Effacer",
            .translateAction: "Traduire",
            .translating: "Traduction…",
            .tabEngines: "Moteurs",
            .tabShortcuts: "Raccourcis",
            .tabAppearance: "Apparence",
            .appLanguageTitle: "Langue de l’interface",
            .colorModeTitle: "Mode d’apparence",
            .modeLight: "Clair",
            .modeDark: "Sombre",
            .defaultTargetLangTitle: "Langue cible par défaut",
            .cancel: "Annuler",
            .save: "Enregistrer"
        ],
        .de: [
            .autoDetect: "Automatisch",
            .autoShort: "Auto",
            .freeTranslate: "Kostenlos",
            .followSystem: "System",
            .inputPlaceholder: "Zum Übersetzen eingeben…",
            .clear: "Leeren",
            .translateAction: "Übersetzen",
            .translating: "Übersetzen…",
            .tabEngines: "Engines",
            .tabShortcuts: "Kurzbefehle",
            .tabAppearance: "Erscheinung",
            .appLanguageTitle: "App-Sprache",
            .colorModeTitle: "Darstellung",
            .modeLight: "Hell",
            .modeDark: "Dunkel",
            .defaultTargetLangTitle: "Standard-Zielsprache",
            .cancel: "Abbrechen",
            .save: "Sichern"
        ],
        .es: [
            .autoDetect: "Automático",
            .autoShort: "Auto",
            .freeTranslate: "Traducción gratis",
            .followSystem: "Sistema",
            .inputPlaceholder: "Escribe para traducir…",
            .clear: "Borrar",
            .translateAction: "Traducir",
            .translating: "Traduciendo…",
            .tabEngines: "Motores",
            .tabShortcuts: "Atajos",
            .tabAppearance: "Apariencia",
            .appLanguageTitle: "Idioma de interfaz",
            .colorModeTitle: "Tema",
            .modeLight: "Claro",
            .modeDark: "Oscuro",
            .defaultTargetLangTitle: "Idioma de destino predeterminado",
            .cancel: "Cancelar",
            .save: "Guardar"
        ]
    ]
}
