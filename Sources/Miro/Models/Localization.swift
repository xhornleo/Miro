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

    private static let nativeNames: [AppLanguage: String] = [
        .zhHans: "简体中文", .zhHant: "繁體中文", .en: "English", .ja: "日本語",
        .ko: "한국어", .fr: "Français", .de: "Deutsch", .es: "Español"
    ]

    @MainActor
    var localizedDisplayName: String {
        self == .system ? L10n.t(.followSystem) : (Self.nativeNames[self] ?? rawValue)
    }

    var resolved: AppLanguage {
        self == .system ? Self.resolvedSystemLanguage : self
    }

    static var resolvedSystemLanguage: AppLanguage {
        fromLocaleIdentifier(Locale.preferredLanguages.first ?? "en")
    }

    static func fromLocaleIdentifier(_ identifier: String) -> AppLanguage {
        let lower = identifier.lowercased()
        let prefixMap: [(String, AppLanguage)] = [
            ("zh-hant", .zhHant), ("zh-tw", .zhHant), ("zh-hk", .zhHant), ("zh-mo", .zhHant),
            ("zh", .zhHans), ("ja", .ja), ("ko", .ko), ("fr", .fr), ("de", .de), ("es", .es)
        ]
        return prefixMap.first(where: { lower.hasPrefix($0.0) })?.1 ?? .en
    }
}

enum L10nKey: String, CaseIterable {
    // 通用与语言
    case autoDetect, autoShort, freeTranslate, followSystem

    // 悬浮窗
    case inputPlaceholder, editPlaceholder, editHints, clear
    case translateAction, translating, streaming
    case selectEngine, selectSourceLanguage, selectTargetLanguage, configureModels
    case accessibilityBannerPrefix, openSettingsShort
    case tooltipPin, tooltipUnpin, tooltipSettings, tooltipClose
    case tooltipSwitchEngine, tooltipSwitchSource, tooltipSwitchTarget, tooltipSwapLanguages
    case tooltipClickEdit, tooltipCopySource, tooltipCopyTarget, tooltipSpeakSource, tooltipSpeakTarget

    // 菜单栏
    case menuTooltip, menuTogglePanel, menuTranslateClipboard
    case menuEnableOrb, menuCheckUpdates, menuUpdateAvailable, menuPreferences, menuQuit

    // 设置导航
    case tabEngines, tabShortcuts, tabAppearance, activeEngineLabel

    // 引擎页
    case enginesTitle, enginesSubtitle, defaultFreeTitle, defaultFreeSubtitle
    case activeBadge, enableAction, inUse, editAction
    case routePreference, freeRouteAuto, freeRouteGoogle, freeRouteMyMemory
    case thirdPartyModels, newModel, emptyModelsLine1, emptyModelsLine2

    // 模型编辑浮层
    case addModelTitle, editModelTitle, modelModalSubtitle
    case fieldName, fieldBaseURL, fieldAPIKey, fieldModelID, apiKeyPlaceholder
    case setAsActiveAfterSave, testConnection, testing, cancel, save

    // 快捷键与取词页
    case shortcutsTitle, shortcutsSubtitle, resetDefaults
    case shortcutToggleTitle, shortcutToggleDesc, shortcutSelectionTitle, shortcutSelectionDesc
    case pressShortcut, orbEnableTitle, orbEnableDesc, orbHoverTitle, orbHoverDesc
    case launchAtLoginTitle, launchAtLoginDesc
    case axGrantedTitle, axMissingTitle, axPrivacyNote, axReenableAfterUpdateTitle, axReenableAfterUpdateDesc, refreshAction, grantAction

    // 外观页
    case appearanceTitle, appearanceSubtitle, appLanguageTitle, appLanguageDesc
    case colorModeTitle, colorModeDesc, modeLight, modeDark
    case glassStyleTitle, glassStyleDesc, glassRegular, glassClear
    case accentThemeTitle, themeGlacier, themeAurora, themeAmber, themeMonochrome
    case panelPositionTitle, panelPositionDesc, posNearCursor, posScreenCenter
    case nativeLanguageTitle, nativeLanguageDesc, defaultTargetLangTitle, defaultTargetLangDesc

    // 自动更新
    case updateCardTitle, updateAutoCheckTitle, updateAutoCheckDesc
    case updateCurrentVersion, updateCheckNow, updateChecking, updateUpToDate
    case updateAvailableTitle, updateInstallNow, updateLater, updateSkipVersion
    case updateDownloading, updateVerifying, updateInstalling
    case updateCancel, updateRetry, updateOpenInBrowser, updateNotesEmpty
    case updateCheckFailed, updateDownloadFailed, updateChecksumFailed
    case updateInstallFailed, updateNotWritable
}

enum L10n {
    @MainActor
    static func t(_ key: L10nKey) -> String {
        text(key, language: AppSettings.shared.appLanguage.resolved)
    }

    static func text(_ key: L10nKey, language: AppLanguage) -> String {
        let lang = language.resolved
        return tables[lang]?[key] ?? tables[.en]?[key] ?? key.rawValue
    }

    static func missingKeys(for language: AppLanguage) -> [L10nKey] {
        let lang = language.resolved
        guard let dict = tables[lang] else { return L10nKey.allCases }
        return L10nKey.allCases.filter { dict[$0] == nil }
    }

    private final class BundleFinder {}

    private static let resourceBundle: Bundle? = {
        let bundleName = "Miro_Miro.bundle"
        var candidates: [URL?] = []
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["PACKAGE_RESOURCE_BUNDLE_PATH"]
            ?? ProcessInfo.processInfo.environment["PACKAGE_RESOURCE_BUNDLE_URL"] {
            candidates.append(URL(fileURLWithPath: override).appendingPathComponent(bundleName))
        }
        #endif
        let classBundle = Bundle(for: BundleFinder.self)
        candidates.append(contentsOf: [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            classBundle.resourceURL?.appendingPathComponent(bundleName),
            classBundle.bundleURL.appendingPathComponent(bundleName),
            classBundle.bundleURL.deletingLastPathComponent().appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/\(bundleName)")
        ])
        for case let url? in candidates {
            if let bundle = Bundle(url: url) {
                return bundle
            }
        }
        return nil
    }()

    private static let tables: [AppLanguage: [L10nKey: String]] = {
        guard let resourceBundle else { return [:] }
        var loaded: [AppLanguage: [L10nKey: String]] = [:]
        for lang in AppLanguage.concreteLanguages {
            guard let url = resourceBundle.url(
                forResource: lang.rawValue,
                withExtension: "json",
                subdirectory: "Localizations"
            ) ?? resourceBundle.url(forResource: lang.rawValue, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let raw = try? JSONDecoder().decode([String: String].self, from: data) else {
                continue
            }
            var table: [L10nKey: String] = [:]
            table.reserveCapacity(raw.count)
            for (rawKey, value) in raw {
                if let key = L10nKey(rawValue: rawKey) {
                    table[key] = value
                }
            }
            loaded[lang] = table
        }
        return loaded
    }()
}
