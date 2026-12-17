import AppKit
import Combine
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var launchManager = LaunchAtLoginManager.shared

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: SettingsTab = .engines
    @State private var accessibilityGranted: Bool = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
    @State private var hotKeyConflictMessage: String?
    @State private var editingModel: CustomModelConfig?
    @State private var isCreatingNewModel = false
    @Namespace private var navNS

    enum SettingsTab: String, CaseIterable, Identifiable {
        case engines = "引擎矩阵"
        case gestures = "快捷键与取词"
        case prism = "棱镜外观"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .engines: return "cpu"
            case .gestures: return "command"
            case .prism: return "sparkles"
            }
        }
    }

    private var theme: PrismAccentTheme { settings.prismTheme }

    private var effectiveModalGlassStyle: Glass {
        if colorScheme == .light {
            return settings.glassAppearance == .regular
                ? .regular.tint(Color.white.opacity(0.72))
                : .clear.tint(Color.white.opacity(0.42))
        }
        return settings.glassAppearance.swiftUIGlass
    }

    var body: some View {
        ZStack {
            // 主工作台
            ZStack(alignment: .topLeading) {
                RadialGradient(
                    colors: [
                        theme.primaryColor.opacity(colorScheme == .dark ? 0.14 : 0.11),
                        theme.secondaryColor.opacity(colorScheme == .dark ? 0.05 : 0.04),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 360
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                HStack(spacing: 0) {
                    sidebar
                        .frame(width: 184)

                    Rectangle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                        .frame(width: 0.75)
                        .padding(.vertical, 18)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            switch selectedTab {
                            case .engines:
                                enginesStudioView
                            case .gestures:
                                gesturesStudioView
                            case .prism:
                                prismAppearanceStudioView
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

            // 统一液态玻璃风格的内嵌模型编辑浮层（彻底替代割裂的深灰系统 .sheet）
            if let draft = editingModel {
                Color.black.opacity(colorScheme == .dark ? 0.28 : 0.14)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            editingModel = nil
                        }
                    }
                    .transition(.opacity)

                ModelEditorGlassModal(
                    initialModel: draft,
                    isNew: isCreatingNewModel,
                    theme: theme,
                    glassStyle: effectiveModalGlassStyle,
                    onSave: { saved, setAsActive in
                        if isCreatingNewModel {
                            settings.addModel(saved, selectImmediately: setAsActive)
                        } else {
                            settings.updateModel(saved)
                            if setAsActive {
                                settings.selectedEngine = .custom(saved.id)
                            }
                        }
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            editingModel = nil
                        }
                    },
                    onCancel: {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            editingModel = nil
                        }
                    }
                )
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .frame(width: 700, height: 550)
        .onAppear {
            accessibilityGranted = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
            launchManager.refresh()
        }
    }

    // MARK: - 左侧液态玻璃导航栏

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: false, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Miro")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text("Liquid Translate")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.top, 36)
            .padding(.horizontal, 18)

            GlassEffectContainer(spacing: 6) {
                VStack(spacing: 4) {
                    ForEach(SettingsTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                selectedTab = tab
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(active ? theme.primaryColor : .secondary)
                                    .frame(width: 18)
                                Text(tab.rawValue)
                                    .font(.system(size: 13, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? .primary : .secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .glassEffect(
                            active
                                ? .regular.tint(theme.primaryColor.opacity(0.20)).interactive()
                                : .identity,
                            in: .capsule
                        )
                        .glassEffectID(tab.rawValue, in: navNS)
                    }
                }
                .padding(.horizontal, 12)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                Text("当前活跃引擎")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                HStack(spacing: 6) {
                    Circle()
                        .fill(theme.primaryColor)
                        .frame(width: 6, height: 6)
                    Text(settings.activeEngineDisplayName)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04))
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
        }
    }

    // MARK: - 页面 1：引擎矩阵

    private var enginesStudioView: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading(title: "引擎矩阵", subtitle: "默认免费翻译开箱即用，也可随时切换第三方流式大模型")

            let isFreeActive = settings.selectedEngine == .free
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [theme.primaryColor.opacity(0.22), theme.secondaryColor.opacity(0.12)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                        MiroLensMark(
                            primaryColor: theme.primaryColor,
                            secondaryColor: theme.secondaryColor,
                            size: 20
                        )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("默认免费翻译")
                                .font(.system(size: 14.5, weight: .semibold))
                            if isFreeActive {
                                activeBadge
                            }
                        }
                        Text("自动识别语言 · 中英智能互译 · 单词词性标签")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !isFreeActive {
                        Button("启用") {
                            settings.selectedEngine = .free
                        }
                        .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                    }
                }

                Picker("线路偏好", selection: $settings.freeProvider) {
                    ForEach(FreeProviderPreference.allCases) { pref in
                        Text(pref.displayName).tag(pref)
                    }
                }
                .pickerStyle(.menu)
                .font(.system(size: 12.5))
            }
            .padding(16)
            .background(glassSubCardBackground(highlighted: isFreeActive))

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("第三方 AI 模型")
                        .font(.system(size: 13.5, weight: .semibold))
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            isCreatingNewModel = true
                            editingModel = CustomModelConfig(
                                name: "自定义模型",
                                baseURL: "https://api.openai.com/v1",
                                apiKey: "",
                                model: "gpt-4o-mini",
                                systemPrompt: CustomModelConfig.defaultPrompt
                            )
                        }
                    } label: {
                        Label("新建模型", systemImage: "plus")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .frame(height: 27)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }

                GlassEffectContainer(spacing: 8) {
                    FlowChipsLayout(spacing: 8) {
                        ForEach(CustomModelConfig.presets, id: \.label) { preset in
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    isCreatingNewModel = true
                                    editingModel = CustomModelConfig(
                                        name: preset.name,
                                        baseURL: preset.baseURL,
                                        apiKey: "",
                                        model: preset.model,
                                        systemPrompt: CustomModelConfig.defaultPrompt
                                    )
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.primaryColor)
                                    Text(preset.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .padding(.horizontal, 11)
                                .frame(height: 28)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                    }
                }
                .padding(.vertical, 2)

                if settings.customModels.isEmpty {
                    VStack(spacing: 6) {
                        Text("点击上方任一预设，填入 API Key 即可开启流式意译")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Text("也支持在悬浮窗底部一键在「免费翻译」与「AI 模型」间切换对比")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )
                    )
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(settings.customModels) { model in
                            modelChipCard(model)
                        }
                    }
                }
            }
        }
    }

    private func modelChipCard(_ model: CustomModelConfig) -> some View {
        let isActive = settings.selectedEngine == .custom(model.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(model.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                        if isActive {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                        }
                    }
                    Text(model.model)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(role: .destructive) {
                    settings.deleteModel(id: model.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Button(isActive ? "使用中" : "启用") {
                    settings.selectedEngine = .custom(model.id)
                }
                .buttonStyle(LucidButtonStyle(variant: isActive ? .subtle : .accent(theme), compact: true))
                .disabled(isActive)

                Button("编辑") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        isCreatingNewModel = false
                        editingModel = model
                    }
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))

                Spacer()
            }
        }
        .padding(13)
        .background(glassSubCardBackground(highlighted: isActive))
    }

    // MARK: - 页面 2：快捷键与取词

    private var gesturesStudioView: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .bottom) {
                pageHeading(title: "快捷键与取词", subtitle: "点击右侧键帽即可录制自定义组合键，修改后立即生效")
                Spacer()
                Button("恢复默认") {
                    settings.resetHotKeysToDefault()
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))
            }

            // 可录制全局快捷键卡片
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("快速唤出 / 隐藏查词面板")
                            .font(.system(size: 13, weight: .semibold))
                        Text("唤出后自动聚焦输入框，直接打字回车即译")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HotKeyRecorderButton(
                        shortcut: $settings.togglePanelShortcut,
                        conflictingShortcut: settings.selectionTranslateShortcut,
                        onConflict: { msg in hotKeyConflictMessage = msg },
                        theme: theme
                    )
                }

                Divider().opacity(0.25)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("划词快速翻译")
                            .font(.system(size: 13, weight: .semibold))
                        Text("选中文本后按下即无痕复制并弹出译文，自动还原原剪贴板")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HotKeyRecorderButton(
                        shortcut: $settings.selectionTranslateShortcut,
                        conflictingShortcut: settings.togglePanelShortcut,
                        onConflict: { msg in hotKeyConflictMessage = msg },
                        theme: theme
                    )
                }

                if let warning = hotKeyConflictMessage ?? HotKeyManager.active?.conflictWarning {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(warning)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
            .padding(16)
            .background(glassSubCardBackground(highlighted: false))

            // 划词悬浮触发光珠与开机自启设置
            VStack(spacing: 12) {
                Toggle(isOn: $settings.selectionOrbEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("划词后显示悬浮棱镜光珠")
                            .font(.system(size: 13, weight: .semibold))
                        Text("在网页或文档中拖选、双击选词后，光标旁浮现一枚微型触发珠，也可在菜单栏随时开关")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)

                if settings.selectionOrbEnabled {
                    Divider().opacity(0.22)
                    Toggle(isOn: $settings.selectionOrbHoverTrigger) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("鼠标移到光珠上自动复制并翻译")
                                .font(.system(size: 13, weight: .semibold))
                            Text("无需点击，光标轻触悬浮光珠即刻自动无痕取词展开译文")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                }

                Divider().opacity(0.22)

                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: Binding(
                        get: { launchManager.isEnabled },
                        set: { launchManager.setEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("开机自动启动 Miro")
                                .font(.system(size: 13, weight: .semibold))
                            Text("登录 macOS 后静默常驻右上角状态栏，不弹窗打扰")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if let msg = launchManager.statusMessage {
                        Text(msg)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(16)
            .background(glassSubCardBackground(highlighted: false))

            // 辅助功能权限栏
            HStack(spacing: 12) {
                Image(systemName: accessibilityGranted ? "checkmark.shield.fill" : "hand.raised.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(accessibilityGranted ? .green : .orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text(accessibilityGranted ? "辅助功能权限已开启" : "开启辅助功能以启用划词光珠与无痕划词")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("用于检测全局划词手势与无痕读取选中文本，不记录或上传任何隐私")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("刷新") {
                    accessibilityGranted = SelectionCaptureManager.hasAccessibilityPermission(prompt: false)
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))

                if !accessibilityGranted {
                    Button("去开启") {
                        _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                        SelectionCaptureManager.openAccessibilitySettings()
                    }
                    .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                }
            }
            .padding(14)
            .background(glassSubCardBackground(highlighted: false))
        }
    }

    // MARK: - 页面 3：棱镜外观

    private var prismAppearanceStudioView: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading(title: "棱镜外观", subtitle: "完整适配浅色与深色模式，实时调节原生 Liquid Glass 质感")

            // 浅色 / 深色 / 跟随系统切换
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("界面外观模式")
                            .font(.system(size: 13, weight: .semibold))
                        Text("浅色与深色模式均已独立调校对比度与玻璃描边")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $settings.colorMode) {
                        ForEach(AppColorMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }

                Divider().opacity(0.25)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("玻璃通透风格")
                            .font(.system(size: 13, weight: .semibold))
                        Text("极清模式呈现更高透明度的桌面背景折射")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $settings.glassAppearance) {
                        ForEach(GlassAppearance.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            }
            .padding(16)
            .background(glassSubCardBackground(highlighted: false))

            // 折射光晕主题
            VStack(alignment: .leading, spacing: 10) {
                Text("折射光晕主题")
                    .font(.system(size: 13, weight: .semibold))

                HStack(spacing: 10) {
                    ForEach(PrismAccentTheme.allCases) { option in
                        let selected = settings.prismTheme == option
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                settings.prismTheme = option
                            }
                        } label: {
                            VStack(spacing: 8) {
                                PrismOrbView(theme: option, isActive: selected, size: 32)
                                Text(option.displayName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(glassSubCardBackground(highlighted: selected))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 弹窗定位与默认语言
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("划词弹窗位置")
                            .font(.system(size: 13, weight: .semibold))
                        Text("选择划词翻译时悬浮岛出现的位置")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $settings.panelPositionMode) {
                        ForEach(PanelPositionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }

                Divider().opacity(0.25)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("默认目标语言")
                            .font(.system(size: 13, weight: .semibold))
                        Text("默认「自动识别」，智能实现中英双向互译")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $settings.targetLanguage) {
                        ForEach(TargetLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 140)
                }
            }
            .padding(16)
            .background(glassSubCardBackground(highlighted: false))
        }
    }

    // MARK: - Helpers

    private func pageHeading(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private var activeBadge: some View {
        Text("活跃")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(theme.primaryColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(theme.primaryColor.opacity(0.15)))
    }

    private func glassSubCardBackground(highlighted: Bool) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(
                colorScheme == .dark
                    ? Color.white.opacity(highlighted ? 0.075 : 0.042)
                    : Color.black.opacity(highlighted ? 0.055 : 0.030)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        highlighted
                            ? theme.primaryColor.opacity(0.50)
                            : (colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.08)),
                        lineWidth: highlighted ? 1.1 : 0.7
                    )
            )
    }
}

// MARK: - 与主窗口完全一体的 Liquid Glass 内嵌模型编辑器

private struct ModelEditorGlassModal: View {
    @State var model: CustomModelConfig
    let isNew: Bool
    let theme: PrismAccentTheme
    let glassStyle: Glass
    var onSave: (CustomModelConfig, Bool) -> Void
    var onCancel: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var setAsActive = true
    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded = false

    private let tester = OpenAICompatibleService()

    init(
        initialModel: CustomModelConfig,
        isNew: Bool,
        theme: PrismAccentTheme,
        glassStyle: Glass,
        onSave: @escaping (CustomModelConfig, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self._model = State(initialValue: initialModel)
        self.isNew = isNew
        self.theme = theme
        self.glassStyle = glassStyle
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var fieldFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)
    }

    private var fieldBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }

    private var effectiveModalGlassStyle: Glass {
        if colorScheme == .light {
            return settings.glassAppearance == .regular
                ? .regular.tint(Color.white.opacity(0.72))
                : .clear.tint(Color.white.opacity(0.42))
        }
        return settings.glassAppearance.swiftUIGlass
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: isTesting, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isNew ? "接入第三方模型" : "编辑模型配置")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text("兼容所有 OpenAI Chat Completions 流式接口")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
            }

            VStack(spacing: 10) {
                glassInputRow(title: "显示名称") {
                    TextField("例如 DeepSeek Chat", text: $model.name)
                        .textFieldStyle(.plain)
                }
                glassInputRow(title: "接口地址") {
                    TextField("https://api.deepseek.com/v1", text: $model.baseURL)
                        .textFieldStyle(.plain)
                }
                glassInputRow(title: "API Key") {
                    SecureField("sk-...（本地 Ollama 可留空）", text: $model.apiKey)
                        .textFieldStyle(.plain)
                }
                glassInputRow(title: "模型标识") {
                    TextField("deepseek-chat", text: $model.model)
                        .textFieldStyle(.plain)
                }

                Toggle("保存后立即切换为当前活跃引擎", isOn: $setAsActive)
                    .toggleStyle(.switch)
                    .font(.system(size: 12.5))
                    .padding(.top, 4)
            }

            if let msg = testStatusMessage {
                HStack(spacing: 7) {
                    Image(systemName: testSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(testSucceeded ? .green : .orange)
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((testSucceeded ? Color.green : Color.orange).opacity(0.10))
                )
            }

            HStack {
                Button {
                    runConnectionTest()
                } label: {
                    if isTesting {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("测试中…")
                        }
                    } else {
                        Label("测试连接", systemImage: "bolt.horizontal")
                    }
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))
                .disabled(isTesting || model.baseURL.isEmpty || model.model.isEmpty)

                Spacer()

                Button("取消", action: onCancel)
                    .buttonStyle(LucidButtonStyle(variant: .subtle))

                Button("保存") {
                    onSave(model, setAsActive)
                }
                .buttonStyle(LucidButtonStyle(variant: .accent(theme)))
                .disabled(model.name.trimmingCharacters(in: .whitespaces).isEmpty || model.baseURL.isEmpty || model.model.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 490)
        .glassEffect(glassStyle, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            PrismaticEdgeOverlay(theme: theme, isAnimating: isTesting, cornerRadius: 24)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.36 : 0.16), radius: 28, y: 12)
    }

    private func glassInputRow<Field: View>(title: String, @ViewBuilder field: () -> Field) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .trailing)

            field()
                .font(.system(size: 13))
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(fieldFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(fieldBorder, lineWidth: 0.75)
                        )
                )
        }
    }

    private func runConnectionTest() {
        isTesting = true
        testStatusMessage = nil
        let snapshot = model
        Task {
            do {
                let output = try await tester.testConnection(config: snapshot)
                await MainActor.run {
                    isTesting = false
                    testSucceeded = true
                    testStatusMessage = "连接成功：\"Hello\" → \"\(output)\""
                }
            } catch {
                await MainActor.run {
                    isTesting = false
                    testSucceeded = false
                    testStatusMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 原生 Liquid Glass 全通透设置窗口控制器

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private var glassView: NSGlassEffectView?
    private var cancellables = Set<AnyCancellable>()

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 550),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Miro"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false

        let glass = NSGlassEffectView(frame: window.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 700, height: 550))
        glass.autoresizingMask = [.width, .height]
        glass.cornerRadius = 24
        Self.applyGlassAppearance(
            to: glass,
            style: AppSettings.shared.glassAppearance,
            colorMode: AppSettings.shared.colorMode
        )

        let host = NSHostingView(rootView: SettingsView(settings: .shared))
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        glass.contentView = host
        window.contentView = glass
        window.center()

        Publishers.CombineLatest(
            AppSettings.shared.$glassAppearance,
            AppSettings.shared.$colorMode
        )
        .receive(on: RunLoop.main)
        .sink { [weak glass] appearance, mode in
            guard let glass else { return }
            Self.applyGlassAppearance(to: glass, style: appearance, colorMode: mode)
        }
        .store(in: &cancellables)

        self.window = window
        self.glassView = glass
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private static func applyGlassAppearance(
        to glass: NSGlassEffectView,
        style: GlassAppearance,
        colorMode: AppColorMode
    ) {
        glass.style = style == .regular ? .regular : .clear
        let isLight: Bool
        switch colorMode {
        case .light:
            isLight = true
        case .dark:
            isLight = false
        case .system:
            isLight = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .darkAqua
        }
        glass.tintColor = isLight
            ? NSColor.white.withAlphaComponent(style == .regular ? 0.62 : 0.34)
            : nil
    }
}
