import SwiftUI

struct TranslatorPopoverView: View {
    @ObservedObject var viewModel: TranslationViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var panelState: PanelUIState

    var onOpenSettings: () -> Void
    var onClose: () -> Void
    var onContentHeightChange: (CGFloat) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @State private var isEditingSource: Bool = false
    @State private var activeDrawer: InlinePickerDrawer? = nil
    @State private var hoveredDictWord: String?
    @State private var swapRotation: Double = 0

    private enum InlinePickerDrawer: Equatable {
        case engine, sourceLanguage, targetLanguage

        @MainActor var title: String {
            switch self {
            case .engine: L10n.t(.selectEngine)
            case .sourceLanguage: L10n.t(.selectSourceLanguage)
            case .targetLanguage: L10n.t(.selectTargetLanguage)
            }
        }
    }

    private var theme: PrismAccentTheme { settings.prismTheme }
    private var glassStyle: Glass { GlassStyleResolver.glass(for: settings.glassAppearance, colorScheme: colorScheme) }
    private var hairlineStrokeColor: Color { GlassStyleResolver.hairlineBorderColor(for: colorScheme) }
    private var engineDotColor: Color {
        if case .custom = settings.selectedEngine { return .purple }
        return theme.primaryColor
    }
    private var isExpandedStage: Bool {
        viewModel.isTranslating || !viewModel.translatedText.isEmpty || viewModel.errorMessage != nil || !viewModel.dictionaryEntries.isEmpty
    }
    private var isWordHeroMode: Bool {
        let src = viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dst = viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !src.contains("\n") && src.count <= 26 && !dst.contains("\n") && dst.count <= 20
    }
    private var isShortSentenceMode: Bool {
        !isWordHeroMode && viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).count <= 95
    }

    var body: some View {
        VStack(spacing: 10) {
            if isExpandedStage {
                orbitTopBar.transition(.move(edge: .top).combined(with: .opacity))
                heroCrystalCard.transition(.scale(scale: 0.97, anchor: .top).combined(with: .opacity))
                if !viewModel.translatedText.isEmpty {
                    LiquidJellyActionDock(viewModel: viewModel, theme: theme, glassStyle: glassStyle)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } else {
                spotlightCapsuleBar.transition(.scale(scale: 0.97).combined(with: .opacity))
                if activeDrawer == .engine {
                    inlineEnginePickerStrip
                        .padding(.horizontal, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            if viewModel.accessibilityHintVisible {
                accessibilityPill.transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 36)
        .frame(width: 532)
        .fixedSize(horizontal: true, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onContentHeightChange($0) }
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: isExpandedStage)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: activeDrawer)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: isEditingSource)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: viewModel.translatedText.isEmpty)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: viewModel.accessibilityHintVisible)
        .onChange(of: viewModel.sourceText) { _, newValue in
            if newValue.isEmpty && !isExpandedStage {
                isEditingSource = false
            }
        }
        .onChange(of: panelState.forceEditSourceToken) { _, _ in
            activeDrawer = nil
            if isExpandedStage { isEditingSource = true }
            DispatchQueue.main.async { panelState.focusToken += 1 }
        }
    }

    private func toggleDrawer(_ drawer: InlinePickerDrawer) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            activeDrawer = (activeDrawer == drawer) ? nil : drawer
        }
    }

    private func submitTranslation() {
        activeDrawer = nil
        isEditingSource = false
        viewModel.translate(bypassCache: true)
    }

    // MARK: - 态一：极光输入光柱

    private var spotlightCapsuleBar: some View {
        HStack(spacing: 12) {
            PrismOrbView(theme: theme, isActive: viewModel.isTranslating, size: 32)

            SubmittableTextView(
                text: $viewModel.sourceText,
                placeholder: L10n.t(.inputPlaceholder),
                shouldFocusToken: panelState.focusToken,
                selectAllOnFocus: true,
                onSubmit: submitTranslation,
                onEscape: onClose
            )
            .frame(height: 30)

            HStack(spacing: 6) {
                if !viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: submitTranslation) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(submitButtonForeground)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(LinearGradient(
                                colors: submitButtonGradientColors,
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )))
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                    .help(L10n.t(.translateAction))
                }

                Button { toggleDrawer(.engine) } label: {
                    engineLabel(spacing: 5, textColor: colorScheme == .light ? Color.primary.opacity(0.78) : Color.secondary)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(
                            activeDrawer == .engine
                                ? theme.primaryColor.opacity(0.16)
                                : GlassStyleResolver.subtleFill(for: colorScheme, dark: 0.08, light: 0.06)
                        ))
                }
                .buttonStyle(.plain)
                .help(L10n.t(.tooltipSwitchEngine))

                orbitIconButton(
                    systemName: "slider.horizontal.3", size: 12, weight: .medium,
                    tint: colorScheme == .light ? Color.primary.opacity(0.68) : Color.secondary,
                    help: L10n.t(.tooltipSettings), action: onOpenSettings
                )
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 58)
        .glassEffect(glassStyle, in: .capsule)
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.42), Color.white.opacity(0.10), theme.primaryColor.opacity(0.22)]
                            : [Color.white.opacity(0.92), Color.black.opacity(0.09), theme.primaryColor.opacity(0.20)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
    }

    private var submitButtonForeground: Color {
        if theme == .monochrome {
            return colorScheme == .dark ? Color.black.opacity(0.88) : .white
        }
        return .white
    }

    private var submitButtonGradientColors: [Color] {
        if theme == .monochrome {
            return colorScheme == .dark
                ? [Color.white.opacity(0.88), Color.white.opacity(0.68)]
                : [Color.black.opacity(0.82), Color.black.opacity(0.62)]
        }
        return [theme.primaryColor, theme.secondaryColor]
    }

    // MARK: - 岛 1：顶部控制条

    private var orbitTopBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                orbitSegmentButton(leading: 11, trailing: 8, help: L10n.t(.tooltipSwitchEngine), action: { toggleDrawer(.engine) }) {
                    engineLabel(spacing: 6, textColor: activeDrawer == .engine ? theme.primaryColor : .primary.opacity(0.88))
                }

                Text("·").font(.system(size: 12, weight: .bold)).foregroundStyle(.quaternary)

                orbitSegmentButton(leading: 8, trailing: 5, help: L10n.t(.tooltipSwitchSource), action: { toggleDrawer(.sourceLanguage) }) {
                    Text(shortSourceLabel)
                        .font(.system(size: 11.5, weight: settings.sourceLanguage == .auto ? .regular : .medium))
                        .foregroundStyle(activeDrawer == .sourceLanguage ? theme.primaryColor : .secondary)
                }

                Button {
                    activeDrawer = nil
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) { swapRotation += 180 }
                    viewModel.swapLanguages()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(swapRotation))
                        .frame(width: 22, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.t(.tooltipSwapLanguages))

                orbitSegmentButton(leading: 5, trailing: 11, help: L10n.t(.tooltipSwitchTarget), action: { toggleDrawer(.targetLanguage) }) {
                    Text(viewModel.resolvedTargetLanguage.shortLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(activeDrawer == .targetLanguage ? theme.primaryColor : .primary.opacity(0.9))
                }
            }
            .glassCapsuleSurface(glassStyle, border: hairlineStrokeColor)

            Spacer(minLength: 8)

            HStack(spacing: 2) {
                orbitIconButton(
                    systemName: panelState.isPinned ? "pin.fill" : "pin", size: 10.5, weight: .semibold,
                    tint: panelState.isPinned ? theme.primaryColor : .secondary,
                    help: L10n.t(panelState.isPinned ? .tooltipUnpin : .tooltipPin)
                ) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) { panelState.isPinned.toggle() }
                }
                orbitIconButton(systemName: "slider.horizontal.3", size: 10.5, weight: .semibold, tint: .secondary, help: L10n.t(.tooltipSettings), action: onOpenSettings)
                orbitIconButton(systemName: "xmark", size: 9.5, weight: .bold, tint: .secondary, help: L10n.t(.tooltipClose), action: onClose)
            }
            .padding(.horizontal, 4)
            .glassCapsuleSurface(glassStyle, border: hairlineStrokeColor)
        }
        .padding(.horizontal, 4)
    }

    private func engineLabel(spacing: CGFloat, textColor: Color) -> some View {
        HStack(spacing: spacing) {
            Circle().fill(engineDotColor).frame(width: 5.5, height: 5.5)
            Text(settings.activeEngineDisplayName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
    }

    private func orbitSegmentButton<Label: View>(
        leading: CGFloat,
        trailing: CGFloat,
        help: String,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) -> some View {
        Button(action: action) {
            label()
                .padding(.leading, leading)
                .padding(.trailing, trailing)
                .frame(height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func orbitIconButton(
        systemName: String, size: CGFloat, weight: Font.Weight, tint: Color, help: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var shortSourceLabel: String {
        if settings.sourceLanguage != .auto { return settings.sourceLanguage.shortLabel }
        guard let detected = viewModel.detectedSourceLanguage else { return L10n.t(.autoShort) }
        return LanguageDetector.inferTargetLanguageEnum(from: detected, fallbackText: viewModel.sourceText).shortLabel
    }

    // MARK: - 内嵌优雅选择条

    private var inlineEnginePickerStrip: some View {
        FlowChipsLayout(spacing: 6) {
            pickerChip(title: L10n.t(.freeTranslate), selected: settings.selectedEngine == .free, accent: theme.primaryColor) {
                viewModel.selectEngine(.free)
            }
            ForEach(settings.customModels) { model in
                pickerChip(title: model.name, selected: settings.selectedEngine == .custom(model.id), accent: .purple) {
                    viewModel.selectEngine(.custom(model.id))
                }
            }
            Button {
                activeDrawer = nil
                onOpenSettings()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus").font(.system(size: 9.5, weight: .bold))
                    Text(L10n.t(.configureModels)).font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().strokeBorder(
                    GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.16, light: 0.12),
                    style: StrokeStyle(lineWidth: 0.75, dash: [3, 2])
                ))
            }
            .buttonStyle(.plain)
        }
    }

    private func languagePickerStrip(isTarget: Bool) -> some View {
        FlowChipsLayout(spacing: 6) {
            ForEach(TargetLanguage.allCases) { lang in
                let selected: Bool = isTarget
                    ? (settings.hasUserCustomizedTargetLanguage ? (lang == settings.targetLanguage) : (lang == .auto))
                    : (settings.sourceLanguage == lang)
                pickerChip(title: lang.localizedDisplayName, selected: selected, accent: theme.primaryColor) {
                    if isTarget { viewModel.selectTargetLanguage(lang) } else { viewModel.selectSourceLanguage(lang) }
                }
            }
        }
    }

    private func pickerChip(title: String, selected: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button {
            activeDrawer = nil
            action()
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? accent : .primary.opacity(0.84))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(selected
                            ? accent.opacity(colorScheme == .dark ? 0.22 : 0.14)
                            : GlassStyleResolver.subtleFill(for: colorScheme, dark: 0.06, light: 0.045))
                        .overlay(Capsule().strokeBorder(selected ? accent.opacity(0.45) : .clear, lineWidth: 0.75))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 岛 2：中央无内框 Hero 水晶主舞台

    private var heroCrystalCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let drawer = activeDrawer {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(drawer.title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.tertiary)
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) { activeDrawer = nil }
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    switch drawer {
                    case .engine: inlineEnginePickerStrip
                    case .sourceLanguage: languagePickerStrip(isTarget: false)
                    case .targetLanguage: languagePickerStrip(isTarget: true)
                    }
                }
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
                hairlineDivider
            }

            collapsibleSourceHeader
            hairlineDivider
            translationHeroStage
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .glassEffect(glassStyle, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(hairlineStrokeColor, lineWidth: 0.65)
                if viewModel.isTranslating {
                    PrismaticEdgeOverlay(theme: theme, isAnimating: true, cornerRadius: 26)
                }
            }
            .allowsHitTesting(false)
        )
    }

    private var hairlineDivider: some View {
        LinearGradient(
            colors: [Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.08), Color.primary.opacity(0.03), .clear],
            startPoint: .leading, endPoint: .trailing
        )
        .frame(height: 0.75)
    }

    @ViewBuilder
    private var collapsibleSourceHeader: some View {
        if isEditingSource {
            VStack(alignment: .leading, spacing: 8) {
                SubmittableTextView(
                    text: $viewModel.sourceText,
                    placeholder: L10n.t(.editPlaceholder),
                    shouldFocusToken: panelState.focusToken,
                    selectAllOnFocus: true,
                    onSubmit: submitTranslation,
                    onEscape: { isEditingSource = false }
                )
                .frame(height: 60)

                HStack(spacing: 8) {
                    Text(L10n.t(.editHints)).font(.system(size: 10.5)).foregroundStyle(.tertiary)
                    Spacer()
                    Button(L10n.t(.clear)) {
                        activeDrawer = nil
                        viewModel.clear()
                        isEditingSource = false
                        DispatchQueue.main.async { panelState.focusToken += 1 }
                    }
                    .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))

                    Button(action: submitTranslation) {
                        HStack(spacing: 4) {
                            Text(L10n.t(.translateAction))
                            Image(systemName: "return").font(.system(size: 9.5, weight: .semibold)).opacity(0.75)
                        }
                    }
                    .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
                }
            }
        } else {
            Text(viewModel.sourceText)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    isEditingSource = true
                    DispatchQueue.main.async { panelState.focusToken += 1 }
                }
                .help(L10n.t(.tooltipClickEdit))
        }
    }

    @ViewBuilder
    private var translationHeroStage: some View {
        if let error = viewModel.errorMessage {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 15)).foregroundStyle(.orange)
                Text(error).font(.system(size: 13.5)).foregroundStyle(.primary.opacity(0.9)).textSelection(.enabled)
            }
            .padding(.vertical, 6)
        } else if viewModel.isTranslating && viewModel.translatedText.isEmpty {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: true, size: 22)
                Text(L10n.t(.translating)).font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 14)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(viewModel.translatedText)
                            .font(heroTranslationFont)
                            .tracking(isWordHeroMode ? -0.4 : 0)
                            .lineSpacing(isWordHeroMode ? 2 : (isShortSentenceMode ? 5.5 : 5))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let displayPhonetic = activeHeroPhonetic {
                            phoneticStrip(displayPhonetic.info, side: displayPhonetic.side)
                        }
                    }

                    if viewModel.isTranslating {
                        HStack(spacing: 6) {
                            Circle().fill(theme.primaryColor).frame(width: 6, height: 6)
                            Text(L10n.t(.streaming)).font(.system(size: 11, weight: .medium)).foregroundStyle(.tertiary)
                        }
                    }

                    if !viewModel.dictionaryEntries.isEmpty { dictionarySection }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 270)
        }
    }

    private var dictionarySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(viewModel.dictionaryEntries) { entry in
                HStack(alignment: .top, spacing: 8) {
                    Text(entry.partOfSpeech)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : theme.primaryColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(theme.primaryColor.opacity(colorScheme == .dark ? 0.34 : 0.14)))
                        .fixedSize()

                    FlowChipsLayout(spacing: 6) {
                        ForEach(entry.meanings, id: \.self) { meaning in
                            let isHovered = hoveredDictWord == meaning
                            Button {
                                viewModel.copySnippet(meaning, side: .target)
                            } label: {
                                Text(meaning)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.primary.opacity(isHovered ? 1 : 0.85))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule()
                                            .fill(GlassStyleResolver.subtleFill(for: colorScheme, dark: isHovered ? 0.14 : 0.065, light: isHovered ? 0.09 : 0.045))
                                            .overlay(Capsule().strokeBorder(
                                                GlassStyleResolver.subtleStroke(for: colorScheme, dark: isHovered ? 0.30 : 0.12, light: isHovered ? 0.14 : 0.06),
                                                lineWidth: 0.6
                                            ))
                                    )
                            }
                            .buttonStyle(.plain)
                            .onHover { hoveredDictWord = $0 ? meaning : nil }
                            .help(L10n.t(.tooltipCopyTarget))
                        }
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private var heroTranslationFont: Font {
        isWordHeroMode ? .system(size: 30, weight: .medium, design: .rounded) : .system(size: isShortSentenceMode ? 19.5 : 15.5)
    }

    /// 始终在结果区展示音标（不受顶部原文是否处于编辑态影响），优先展示非母语那一侧的词典音标
    private var activeHeroPhonetic: (info: PhoneticInfo, side: TranslationViewModel.SpeechSide)? {
        let src = viewModel.sourcePhonetic.flatMap { $0.isEmpty ? nil : $0 }
        let dst = viewModel.targetPhonetic.flatMap { $0.isEmpty ? nil : $0 }
        if viewModel.primarySpeechSide == .target {
            if let dst { return (dst, .target) }
            if let src { return (src, .source) }
        } else {
            if let src { return (src, .source) }
            if let dst { return (dst, .target) }
        }
        return nil
    }

    @ViewBuilder
    private func phoneticStrip(_ phonetic: PhoneticInfo, side: TranslationViewModel.SpeechSide) -> some View {
        HStack(spacing: 10) {
            if let uk = phonetic.uk, !uk.isEmpty, let us = phonetic.us, !us.isEmpty, uk == us {
                phoneticButton(tag: nil, text: "/\(uk)/", side: side, voiceOverride: "en-US")
            } else {
                if let uk = phonetic.uk, !uk.isEmpty {
                    phoneticButton(tag: "UK", text: "/\(uk)/", side: side, voiceOverride: "en-GB")
                }
                if let us = phonetic.us, !us.isEmpty {
                    phoneticButton(tag: "US", text: "/\(us)/", side: side, voiceOverride: "en-US")
                }
            }
            if phonetic.uk == nil && phonetic.us == nil, let general = phonetic.general, !general.isEmpty {
                let display = (general.contains("ˈ") || general.contains("ˌ") || general.contains("ə") || general.contains("ɪ") || general.contains("æ"))
                    ? "/\(general)/" : general
                phoneticButton(tag: nil, text: display, side: side, voiceOverride: nil)
            }
        }
        .padding(.top, 1)
    }

    private func phoneticButton(
        tag: String?,
        text: String,
        side: TranslationViewModel.SpeechSide,
        voiceOverride: String?
    ) -> some View {
        Button {
            viewModel.speak(side: side, voiceLanguageOverride: voiceOverride)
        } label: {
            HStack(spacing: 4) {
                if let tag {
                    Text(tag)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.primaryColor.opacity(colorScheme == .dark ? 0.92 : 0.85))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(theme.primaryColor.opacity(colorScheme == .dark ? 0.20 : 0.11)))
                }
                Text(text)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(side == .source ? L10n.t(.tooltipSpeakSource) : L10n.t(.tooltipSpeakTarget))
    }

    // MARK: - 权限轻提示微胶囊

    private var accessibilityPill: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.circle.fill").foregroundStyle(.orange).font(.system(size: 13))
            Text("\(L10n.t(.accessibilityBannerPrefix)) \(settings.selectionTranslateShortcut.compactLabel)")
                .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Button(L10n.t(.openSettingsShort)) {
                _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                SelectionCaptureManager.openAccessibilitySettings()
            }
            .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))
            Button { viewModel.accessibilityHintVisible = false } label: {
                Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassCapsuleSurface(glassStyle, border: Color.orange.opacity(colorScheme == .dark ? 0.32 : 0.28))
        .overlay(
            Capsule()
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.12 : 0.07))
                .allowsHitTesting(false)
        )
    }
}

/// 轻巧换行流式标签布局
struct FlowChipsLayout: Layout {
    var spacing: CGFloat = 6

    private func computePositions(maxWidth: CGFloat, subviews: Subviews) -> ([(CGPoint, CGSize)], CGFloat) {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        var items: [(CGPoint, CGSize)] = []
        items.reserveCapacity(subviews.count)
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            items.append((CGPoint(x: x, y: y), size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (items, y + rowHeight)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        return CGSize(width: w, height: computePositions(maxWidth: w, subviews: subviews).1)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (items, _) = computePositions(maxWidth: bounds.width, subviews: subviews)
        for (subview, item) in zip(subviews, items) {
            subview.place(at: CGPoint(x: bounds.minX + item.0.x, y: bounds.minY + item.0.y), proposal: ProposedViewSize(item.1))
        }
    }
}
