import AppKit
import Combine
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var launchManager = LaunchAtLoginManager.shared
    @ObservedObject private var updater = UpdateManager.shared
    var onOpenUpdateWindow: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: SettingsTab
    @State private var accessibilityGranted = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
    @State private var hotKeyConflictMessage: String?
    @State private var managerConflictWarning: String? = HotKeyManager.active?.conflictWarning
    @State private var editingModel: CustomModelConfig?
    @State private var isCreatingNewModel = false
    @Namespace private var navNS

    init(
        settings: AppSettings,
        initialTab: SettingsTab = .engines,
        onOpenUpdateWindow: @escaping () -> Void = {}
    ) {
        self.settings = settings
        self._selectedTab = State(initialValue: initialTab)
        self.onOpenUpdateWindow = onOpenUpdateWindow
    }

    enum SettingsTab: String, CaseIterable, Identifiable {
        case engines, gestures, prism
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .engines: "cpu"
            case .gestures: "command"
            case .prism: "sparkles"
            }
        }
        @MainActor var localizedTitle: String {
            switch self {
            case .engines: L10n.t(.tabEngines)
            case .gestures: L10n.t(.tabShortcuts)
            case .prism: L10n.t(.tabAppearance)
            }
        }
    }

    private var theme: PrismAccentTheme { settings.prismTheme }
    private var effectiveModalGlassStyle: Glass {
        GlassStyleResolver.glass(for: settings.glassAppearance, colorScheme: colorScheme, lightRegularOpacity: 0.72, lightClearOpacity: 0.42)
    }

    var body: some View {
        ZStack {
            ZStack(alignment: .topLeading) {
                RadialGradient(
                    colors: [
                        theme.primaryColor.opacity(colorScheme == .dark ? 0.14 : 0.11),
                        theme.secondaryColor.opacity(colorScheme == .dark ? 0.05 : 0.04),
                        .clear
                    ],
                    center: .topLeading, startRadius: 0, endRadius: 360
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                HStack(spacing: 0) {
                    sidebar.frame(width: 184)
                    Rectangle()
                        .fill(GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.08, light: 0.07))
                        .frame(width: 0.75)
                        .padding(.vertical, 18)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            switch selectedTab {
                            case .engines: enginesStudioView
                            case .gestures: gesturesStudioView
                            case .prism: prismAppearanceStudioView
                            }
                        }
                        .padding(24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .blur(radius: editingModel != nil ? 4 : 0)
            .allowsHitTesting(editingModel == nil)
            .animation(.easeOut(duration: 0.18), value: editingModel != nil)

            if let draft = editingModel {
                Color.black.opacity(colorScheme == .dark ? 0.28 : 0.14)
                    .ignoresSafeArea()
                    .onTapGesture(perform: dismissModelEditor)
                    .transition(.opacity)

                ModelEditorGlassModal(
                    initialModel: draft,
                    isNew: isCreatingNewModel,
                    initiallyActive: isCreatingNewModel || settings.selectedEngine == .custom(draft.id),
                    theme: theme,
                    glassStyle: effectiveModalGlassStyle,
                    onSave: { saved, setAsActive in
                        if isCreatingNewModel {
                            settings.addModel(saved, selectImmediately: setAsActive)
                        } else {
                            settings.updateModel(saved)
                            if setAsActive { settings.selectedEngine = .custom(saved.id) }
                        }
                        dismissModelEditor()
                    },
                    onCancel: dismissModelEditor
                )
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .frame(width: 700, height: 550)
        .onAppear(perform: refreshLiveState)
        .onReceive(NotificationCenter.default.publisher(for: SettingsWindowController.settingsDidOpenNotification)) { notification in
            if let raw = notification.userInfo?["tab"] as? String,
               let targetTab = SettingsTab(rawValue: raw) {
                selectedTab = targetTab
            }
            refreshLiveState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLiveState()
        }
        .onReceive(
            HotKeyManager.active?.$conflictWarning.eraseToAnyPublisher()
                ?? Empty<String?, Never>().eraseToAnyPublisher()
        ) { warning in
            managerConflictWarning = warning
        }
    }

    private func refreshLiveState() {
        let hasAX = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
        accessibilityGranted = hasAX
        if hasAX {
            if settings.needsAccessibilityReenableNotice {
                settings.needsAccessibilityReenableNotice = false
            }
        } else if settings.selectionOrbEnabled {
            settings.selectionOrbEnabled = false
        }
        launchManager.refresh()
        managerConflictWarning = HotKeyManager.active?.conflictWarning
    }

    private func openModelEditor(_ model: CustomModelConfig, isNew: Bool) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            isCreatingNewModel = isNew
            editingModel = model
        }
    }

    private func openNewModel(name: String, baseURL: String, model: String) {
        openModelEditor(
            CustomModelConfig(name: name, baseURL: baseURL, apiKey: "", model: model, systemPrompt: CustomModelConfig.defaultPrompt),
            isNew: true
        )
    }

    private func dismissModelEditor() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) { editingModel = nil }
    }

    // MARK: - 左侧液态玻璃导航栏

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: false, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Miro").font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text("Liquid Translate").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.tertiary)
                }
            }
            .padding(.top, 36)
            .padding(.horizontal, 18)

            GlassEffectContainer(spacing: 6) {
                VStack(spacing: 4) {
                    ForEach(SettingsTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) { selectedTab = tab }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(active ? theme.primaryColor : .secondary)
                                    .frame(width: 18)
                                Text(tab.localizedTitle)
                                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? .primary : .secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .glassEffect(active ? .regular.tint(theme.primaryColor.opacity(0.20)).interactive() : .identity, in: .capsule)
                        .glassEffectID(tab.rawValue, in: navNS)
                    }
                }
                .padding(.horizontal, 12)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t(.activeEngineLabel)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                    HStack(spacing: 6) {
                        Circle().fill(theme.primaryColor).frame(width: 6, height: 6)
                        Text(settings.activeEngineDisplayName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(GlassStyleResolver.subtleFill(for: colorScheme, dark: 0.05, light: 0.04))
                )

                Button {
                    if updater.availableCandidate != nil {
                        onOpenUpdateWindow()
                    } else {
                        Task { await updater.checkForUpdates(userInitiated: true) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if updater.availableCandidate != nil {
                            Circle().fill(.green).frame(width: 6, height: 6)
                        }
                        Text(sidebarVersionText)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(updater.availableCandidate != nil ? .primary : .tertiary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: updater.availableCandidate != nil ? "arrow.down.circle.fill" : "arrow.clockwise")
                            .font(.system(size: 10.5))
                            .foregroundStyle(updater.availableCandidate != nil ? theme.primaryColor : .secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }

    // MARK: - 页面 1：引擎矩阵

    private var enginesStudioView: some View {
        let isFreeActive = settings.selectedEngine == .free
        return VStack(alignment: .leading, spacing: 20) {
            pageHeading(.enginesTitle, .enginesSubtitle)

            GlassCard(spacing: 14, highlighted: isFreeActive, accent: theme.primaryColor) {
                HStack(alignment: .center) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(
                                colors: [theme.primaryColor.opacity(0.22), theme.secondaryColor.opacity(0.12)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                            .frame(width: 40, height: 40)
                        MiroLensMark(primaryColor: theme.primaryColor, secondaryColor: theme.secondaryColor, size: 20)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(L10n.t(.defaultFreeTitle)).font(.system(size: 14.5, weight: .semibold))
                            if isFreeActive {
                                Text(L10n.t(.activeBadge))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.primaryColor)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Capsule().fill(theme.primaryColor.opacity(0.15)))
                            }
                        }
                        Text(L10n.t(.defaultFreeSubtitle)).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !isFreeActive {
                        Button(L10n.t(.enableAction)) { settings.selectedEngine = .free }
                            .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                    }
                }

                Picker(L10n.t(.routePreference), selection: $settings.freeProvider) {
                    ForEach(FreeProviderPreference.allCases) { Text($0.localizedName).tag($0) }
                }
                .id("freeRoute-\(settings.appLanguage.rawValue)")
                .pickerStyle(.menu)
                .font(.system(size: 12.5))
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L10n.t(.thirdPartyModels)).font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    glassActionPill(height: 27, action: { openNewModel(name: "Custom Model", baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini") }) {
                        Label(L10n.t(.newModel), systemImage: "plus").font(.system(size: 11.5, weight: .semibold))
                    }
                }

                GlassEffectContainer(spacing: 8) {
                    FlowChipsLayout(spacing: 8) {
                        ForEach(CustomModelConfig.presets, id: \.label) { preset in
                            glassActionPill(height: 28, action: { openNewModel(name: preset.name, baseURL: preset.baseURL, model: preset.model) }) {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus.circle.fill").font(.system(size: 11)).foregroundStyle(theme.primaryColor)
                                    Text(preset.label).font(.system(size: 11.5, weight: .medium))
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)

                if settings.customModels.isEmpty {
                    VStack(spacing: 6) {
                        Text(L10n.t(.emptyModelsLine1)).font(.system(size: 12.5)).foregroundStyle(.secondary)
                        Text(L10n.t(.emptyModelsLine2)).font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.12, light: 0.10), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    )
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(settings.customModels, content: modelChipCard)
                    }
                }
            }
        }
    }

    private func glassActionPill<Label: View>(height: CGFloat, action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label().padding(.horizontal, 11).frame(height: height)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func modelChipCard(_ model: CustomModelConfig) -> some View {
        let isActive = settings.selectedEngine == .custom(model.id)
        return GlassCard(spacing: 10, padding: 13, highlighted: isActive, accent: theme.primaryColor) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(model.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                        if isActive { Circle().fill(Color.green).frame(width: 6, height: 6) }
                    }
                    Text(model.model).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button(role: .destructive) { settings.deleteModel(id: model.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary).frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Button(isActive ? L10n.t(.inUse) : L10n.t(.enableAction)) { settings.selectedEngine = .custom(model.id) }
                    .buttonStyle(LucidButtonStyle(variant: isActive ? .subtle : .accent(theme), compact: true))
                    .disabled(isActive)
                Button(L10n.t(.editAction)) { openModelEditor(model, isNew: false) }
                    .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))
                Spacer()
            }
        }
    }

    // MARK: - 页面 2：快捷键与取词

    private var gesturesStudioView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom) {
                pageHeading(.shortcutsTitle, .shortcutsSubtitle)
                Spacer()
                Button(L10n.t(.resetDefaults)) {
                    HotKeyRecorderCoordinator.shared.cancelAll()
                    hotKeyConflictMessage = nil
                    settings.resetHotKeysToDefault()
                    managerConflictWarning = HotKeyManager.active?.conflictWarning
                }
                    .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))
            }

            GlassCard(alignment: .center, spacing: 12) {
                hotKeyRow(.shortcutToggleTitle, .shortcutToggleDesc, shortcut: $settings.togglePanelShortcut, other: settings.selectionTranslateShortcut)
                Divider().opacity(0.25)
                hotKeyRow(.shortcutSelectionTitle, .shortcutSelectionDesc, shortcut: $settings.selectionTranslateShortcut, other: settings.togglePanelShortcut)

                if let warning = hotKeyConflictMessage ?? managerConflictWarning {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange)
                        Text(warning).font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }

            if !accessibilityGranted && settings.needsAccessibilityReenableNotice {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t(.axReenableAfterUpdateTitle))
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(L10n.t(.axReenableAfterUpdateDesc))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(L10n.t(.grantAction)) {
                        _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                        SelectionCaptureManager.openAccessibilitySettings()
                    }
                    .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                }
                .padding(14)
                .background(GlassSurfaceBox(highlighted: true, accent: .orange))
            }

            GlassCard(spacing: 12) {
                SettingsToggleRow(
                    title: L10n.t(.orbEnableTitle),
                    subtitle: L10n.t(.orbEnableDesc),
                    isOn: Binding(
                        get: { settings.selectionOrbEnabled },
                        set: { newValue in
                            if newValue {
                                let hasAX = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
                                accessibilityGranted = hasAX
                                if hasAX {
                                    settings.needsAccessibilityReenableNotice = false
                                    settings.selectionOrbEnabled = true
                                } else {
                                    settings.selectionOrbEnabled = false
                                    _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                                    SelectionCaptureManager.openAccessibilitySettings()
                                }
                            } else {
                                settings.selectionOrbEnabled = false
                            }
                        }
                    )
                )
                if settings.selectionOrbEnabled {
                    Divider().opacity(0.22)
                    SettingsToggleRow(title: L10n.t(.orbHoverTitle), subtitle: L10n.t(.orbHoverDesc), isOn: $settings.selectionOrbHoverTrigger)
                }
                Divider().opacity(0.22)
                VStack(alignment: .leading, spacing: 6) {
                    SettingsToggleRow(
                        title: L10n.t(.launchAtLoginTitle), subtitle: L10n.t(.launchAtLoginDesc),
                        isOn: Binding(get: { launchManager.isEnabled }, set: { launchManager.setEnabled($0) })
                    )
                    if let msg = launchManager.statusMessage {
                        Text(msg).font(.system(size: 11)).foregroundStyle(.orange)
                    }
                }
            }

            HStack(spacing: 12) {
                Image(systemName: accessibilityGranted ? "checkmark.shield.fill" : "hand.raised.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(accessibilityGranted ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(accessibilityGranted ? L10n.t(.axGrantedTitle) : L10n.t(.axMissingTitle)).font(.system(size: 12.5, weight: .semibold))
                    Text(L10n.t(.axPrivacyNote)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.t(.refreshAction)) {
                    refreshLiveState()
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))
                if !accessibilityGranted {
                    Button(L10n.t(.grantAction)) {
                        _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                        SelectionCaptureManager.openAccessibilitySettings()
                    }
                    .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                }
            }
            .padding(14)
            .background(GlassSurfaceBox())
        }
    }

    private func hotKeyRow(_ title: L10nKey, _ subtitle: L10nKey, shortcut: Binding<HotKeyShortcut>, other: HotKeyShortcut) -> some View {
        SettingsRow(title: L10n.t(title), subtitle: L10n.t(subtitle)) {
            HotKeyRecorderButton(shortcut: shortcut, conflictingShortcut: other, onConflict: { hotKeyConflictMessage = $0 }, theme: theme)
        }
    }

    // MARK: - 页面 3：棱镜外观

    private var prismAppearanceStudioView: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading(.appearanceTitle, .appearanceSubtitle)

            GlassCard(spacing: 14) {
                pickerRow(.appLanguageTitle, .appLanguageDesc, id: "appLang", selection: $settings.appLanguage, options: AppLanguage.allCases, label: \.localizedDisplayName, style: .menu, width: 150)
                Divider().opacity(0.25)
                pickerRow(.colorModeTitle, .colorModeDesc, id: "colorMode", selection: $settings.colorMode, options: AppColorMode.allCases, label: \.localizedName, style: .segmented, width: 230)
                Divider().opacity(0.25)
                pickerRow(.glassStyleTitle, .glassStyleDesc, id: "glassStyle", selection: $settings.glassAppearance, options: GlassAppearance.allCases, label: \.localizedName, style: .segmented, width: 230)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t(.accentThemeTitle)).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 10) {
                    ForEach(PrismAccentTheme.allCases) { option in
                        let selected = settings.prismTheme == option
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { settings.prismTheme = option }
                        } label: {
                            VStack(spacing: 8) {
                                PrismOrbView(theme: option, isActive: selected, size: 32)
                                Text(option.localizedName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(GlassSurfaceBox(highlighted: selected, accent: theme.primaryColor))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            GlassCard(spacing: 14) {
                pickerRow(.panelPositionTitle, .panelPositionDesc, id: "panelPos", selection: $settings.panelPositionMode, options: PanelPositionMode.allCases, label: \.localizedName, style: .segmented, width: 230)
                Divider().opacity(0.25)
                pickerRow(
                    .nativeLanguageTitle, .nativeLanguageDesc, id: "nativeLang",
                    selection: $settings.nativeLanguage,
                    options: TargetLanguage.allCases, label: \.localizedNativeOptionName, style: .menu, width: 150
                )
                Divider().opacity(0.25)
                pickerRow(
                    .defaultTargetLangTitle, .defaultTargetLangDesc, id: "targetLang",
                    selection: Binding(
                        get: { settings.hasUserCustomizedTargetLanguage ? settings.targetLanguage : .auto },
                        set: { settings.setUserTargetLanguage($0) }
                    ),
                    options: TargetLanguage.allCases, label: \.localizedDisplayName, style: .menu, width: 150
                )
            }

            GlassCard(spacing: 12) {
                SettingsToggleRow(
                    title: L10n.t(.updateAutoCheckTitle),
                    subtitle: L10n.t(.updateAutoCheckDesc),
                    isOn: $settings.autoCheckUpdates
                )
                Divider().opacity(0.22)
                SettingsRow(title: L10n.t(.updateCardTitle), subtitle: updateStatusSubtitle, subtitleSize: 11) {
                    if let candidate = updater.availableCandidate {
                        Button(L10n.t(.updateInstallNow)) {
                            onOpenUpdateWindow()
                            updater.startDownloadAndInstall(candidate)
                        }
                        .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                    } else if updater.state.isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Button(L10n.t(.updateCheckNow)) {
                            Task { await updater.checkForUpdates(userInitiated: true) }
                        }
                        .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))
                    }
                }
            }
        }
    }

    private var sidebarVersionText: String {
        if let candidate = updater.availableCandidate {
            return "v\(candidate.version)"
        }
        return "Miro v\(updater.currentVersion)"
    }

    private var updateStatusSubtitle: String {
        switch updater.state {
        case .idle:
            return "\(L10n.t(.updateCurrentVersion)) v\(updater.currentVersion)"
        case .checking:
            return L10n.t(.updateChecking)
        case .upToDate:
            return "\(L10n.t(.updateUpToDate)) · v\(updater.currentVersion)"
        case .available(let c):
            return "\(L10n.t(.updateAvailableTitle)) v\(c.version) · \(c.formattedSize)"
        case .downloading(_, let progress, _, _):
            return "\(L10n.t(.updateDownloading)) \(Int(progress * 100))%"
        case .verifying:
            return L10n.t(.updateVerifying)
        case .installing:
            return L10n.t(.updateInstalling)
        case .failed(let message, _):
            return message
        }
    }

    // MARK: - Helpers

    private func pageHeading(_ title: L10nKey, _ subtitle: L10nKey) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.t(title)).font(.system(size: 20, weight: .semibold, design: .rounded))
            Text(L10n.t(subtitle)).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func pickerRow<Option: Identifiable & Hashable, Style: PickerStyle>(
        _ title: L10nKey, _ subtitle: L10nKey, id: String,
        selection: Binding<Option>, options: [Option], label: @escaping (Option) -> String,
        style: Style, width: CGFloat
    ) -> some View {
        SettingsRow(title: L10n.t(title), subtitle: L10n.t(subtitle), subtitleSize: 11) {
            Picker("", selection: selection) {
                ForEach(options) { Text(label($0)).tag($0) }
            }
            .id("\(id)-\(settings.appLanguage.rawValue)")
            .labelsHidden()
            .pickerStyle(style)
            .frame(width: width)
        }
    }
}

private struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String
    var subtitleSize: CGFloat = 11.5
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle).font(.system(size: subtitleSize)).foregroundStyle(.secondary)
            }
            Spacer()
            control()
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

// MARK: - 与主窗口完全一体的 Liquid Glass 内嵌模型编辑器

private struct ModelEditorGlassModal: View {
    @ObservedObject private var settings = AppSettings.shared
    @State var model: CustomModelConfig
    let isNew: Bool
    let theme: PrismAccentTheme
    let glassStyle: Glass
    var onSave: (CustomModelConfig, Bool) -> Void
    var onCancel: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var setAsActive: Bool
    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false
    @State private var testTask: Task<Void, Never>?
    private let tester = OpenAICompatibleService()

    init(
        initialModel: CustomModelConfig,
        isNew: Bool,
        initiallyActive: Bool,
        theme: PrismAccentTheme,
        glassStyle: Glass,
        onSave: @escaping (CustomModelConfig, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._model = State(initialValue: initialModel)
        self._setAsActive = State(initialValue: initiallyActive)
        self.isNew = isNew
        self.theme = theme
        self.glassStyle = glassStyle
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var sanitizedModel: CustomModelConfig {
        var copy = model
        copy.name = model.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.baseURL = model.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.model = model.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy
    }

    var body: some View {
        let cleaned = sanitizedModel
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: isTesting, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isNew ? L10n.t(.addModelTitle) : L10n.t(.editModelTitle))
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(L10n.t(.modelModalSubtitle)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: cancelModal) {
                    Image(systemName: "xmark").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.secondary).frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .help(L10n.t(.tooltipClose))
            }

            VStack(spacing: 10) {
                inputField(.fieldName, placeholder: "DeepSeek Chat", text: $model.name)
                inputField(.fieldBaseURL, placeholder: "https://api.deepseek.com/v1", text: $model.baseURL)
                inputField(.fieldAPIKey, placeholder: L10n.t(.apiKeyPlaceholder), text: $model.apiKey, secure: true)
                inputField(.fieldModelID, placeholder: "deepseek-chat", text: $model.model)

                Toggle(L10n.t(.setAsActiveAfterSave), isOn: $setAsActive)
                    .toggleStyle(.switch)
                    .font(.system(size: 12.5))
                    .padding(.top, 4)
            }

            if let msg = testStatusMessage {
                HStack(spacing: 7) {
                    Image(systemName: testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(testSucceeded ? .green : .orange)
                    Text(msg).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill((testSucceeded ? Color.green : Color.orange).opacity(0.10)))
            }

            HStack {
                Button(action: runConnectionTest) {
                    if isTesting {
                        HStack(spacing: 6) { ProgressView().controlSize(.small); Text(L10n.t(.testing)) }
                    } else {
                        Label(L10n.t(.testConnection), systemImage: "bolt.horizontal")
                    }
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))
                .disabled(isTesting || cleaned.baseURL.isEmpty || cleaned.model.isEmpty)

                Spacer()

                Button(L10n.t(.cancel), action: cancelModal)
                    .buttonStyle(LucidButtonStyle(variant: .subtle))
                    .keyboardShortcut(.cancelAction)
                Button(L10n.t(.save)) {
                    cancelConnectionTest()
                    onSave(sanitizedModel, setAsActive)
                }
                .buttonStyle(LucidButtonStyle(variant: .accent(theme)))
                .disabled(cleaned.name.isEmpty || cleaned.baseURL.isEmpty || cleaned.model.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 490)
        .glassEffect(glassStyle, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(PrismaticEdgeOverlay(theme: theme, isAnimating: isTesting, cornerRadius: 24))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.36 : 0.16), radius: 28, y: 12)
        .onExitCommand(perform: cancelModal)
        .onDisappear(perform: cancelConnectionTest)
    }

    private func inputField(_ title: L10nKey, placeholder: String, text: Binding<String>, secure: Bool = false) -> some View {
        HStack(spacing: 12) {
            Text(L10n.t(title))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 74, alignment: .trailing)
            Group {
                if secure { SecureField(placeholder, text: text) } else { TextField(placeholder, text: text) }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(GlassSurfaceBox(cornerRadius: 11, fillOpacity: (0.06, 0.04), strokeOpacity: (0.14, 0.10), lineWidth: 0.75))
        }
    }

    private func cancelModal() {
        cancelConnectionTest()
        onCancel()
    }

    private func cancelConnectionTest() {
        testTask?.cancel()
        testTask = nil
        isTesting = false
    }

    private func runConnectionTest() {
        testTask?.cancel()
        isTesting = true
        testStatusMessage = nil
        let snapshot = sanitizedModel
        testTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isTesting = false
                    testTask = nil
                }
            }
            do {
                let output = try await tester.testConnection(config: snapshot)
                guard !Task.isCancelled else { return }
                testSucceeded = true
                testStatusMessage = "连接成功：\"Hello\" → \"\(output)\""
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                testSucceeded = false
                testStatusMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

// MARK: - 原生 Liquid Glass 全通透设置窗口控制器

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let settingsDidOpenNotification = Notification.Name("com.xhorn.miro.settingsDidOpen")

    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    var onWindowWillClose: (() -> Void)?
    var onOpenUpdateWindow: (() -> Void)?

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    func show(tab: SettingsView.SettingsTab? = nil) {
        if let window {
            if let glass = window.contentView as? NSGlassEffectView {
                Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)
            }
            bringToFront(window, tab: tab)
            return
        }

        let rect = NSRect(x: 0, y: 0, width: 700, height: 550)
        let window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Miro"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        let glass = NSGlassEffectView(frame: window.contentView?.bounds ?? rect)
        glass.autoresizingMask = [.width, .height]
        glass.cornerRadius = 24
        Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)

        let host = NSHostingView(rootView: SettingsView(
            settings: .shared,
            initialTab: tab ?? .engines,
            onOpenUpdateWindow: { [weak self] in self?.onOpenUpdateWindow?() }
        ))
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        glass.contentView = host
        window.contentView = glass
        window.center()

        Publishers.CombineLatest(AppSettings.shared.$glassAppearance, AppSettings.shared.$colorMode)
            .receive(on: RunLoop.main)
            .sink { [weak glass] appearance, mode in
                guard let glass else { return }
                Self.applyGlassAppearance(to: glass, style: appearance, colorMode: mode)
            }
            .store(in: &cancellables)

        NSApp.publisher(for: \.effectiveAppearance)
            .receive(on: RunLoop.main)
            .sink { [weak glass] _ in
                guard let glass else { return }
                Self.applyGlassAppearance(
                    to: glass,
                    style: AppSettings.shared.glassAppearance,
                    colorMode: AppSettings.shared.colorMode
                )
            }
            .store(in: &cancellables)

        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: RunLoop.main)
            .sink { [weak glass] _ in
                guard let glass else { return }
                Self.applyGlassAppearance(
                    to: glass,
                    style: AppSettings.shared.glassAppearance,
                    colorMode: AppSettings.shared.colorMode
                )
            }
            .store(in: &cancellables)

        self.window = window
        bringToFront(window, tab: tab)
    }

    func windowWillClose(_ notification: Notification) {
        HotKeyRecorderCoordinator.shared.cancelAll()
        onWindowWillClose?()
    }

    private func bringToFront(_ window: NSWindow, tab: SettingsView.SettingsTab? = nil) {
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        let userInfo: [AnyHashable: Any]? = tab.map { ["tab": $0.rawValue] }
        NotificationCenter.default.post(name: Self.settingsDidOpenNotification, object: nil, userInfo: userInfo)
    }

    private static func applyGlassAppearance(to glass: NSGlassEffectView, style: GlassAppearance, colorMode: AppColorMode) {
        glass.style = style == .regular ? .regular : .clear
        let isLight: Bool = switch colorMode {
        case .light: true
        case .dark: false
        case .system: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua
        }
        glass.tintColor = isLight ? NSColor.white.withAlphaComponent(style == .regular ? 0.62 : 0.34) : nil
    }
}
