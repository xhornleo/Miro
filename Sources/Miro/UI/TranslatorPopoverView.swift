import SwiftUI

struct TranslatorPopoverView: View {
    @ObservedObject var viewModel: TranslationViewModel
    @ObservedObject var settings: AppSettings

    @Binding var isPinned: Bool
    @Binding var focusToken: Int
    @Binding var forceEditSourceToken: Int

    var onOpenSettings: () -> Void
    var onClose: () -> Void
    var onContentHeightChange: (CGFloat) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @State private var isEditingSource: Bool = false
    @State private var activeDrawer: InlinePickerDrawer? = nil
    @State private var hoveredDictWord: String?
    @State private var swapRotation: Double = 0

    private enum InlinePickerDrawer: Equatable {
        case engine
        case sourceLanguage
        case targetLanguage
    }

    private var theme: PrismAccentTheme { settings.prismTheme }
    private var glassStyle: Glass {
        if colorScheme == .light {
            return settings.glassAppearance == .regular
                ? .regular.tint(Color.white.opacity(0.68))
                : .clear.tint(Color.white.opacity(0.38))
        }
        return settings.glassAppearance.swiftUIGlass
    }
    private var isCustomEngine: Bool {
        if case .custom = settings.selectedEngine { return true }
        return false
    }

    private var isExpandedStage: Bool {
        viewModel.isTranslating
        || !viewModel.translatedText.isEmpty
        || viewModel.errorMessage != nil
        || !viewModel.dictionaryEntries.isEmpty
    }

    private var isWordHeroMode: Bool {
        let src = viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dst = viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !src.contains("\n") && src.count <= 26 && !dst.contains("\n") && dst.count <= 20
    }

    private var isShortSentenceMode: Bool {
        let dst = viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !isWordHeroMode && dst.count <= 95
    }

    private var hairlineStrokeColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.09)
    }

    var body: some View {
        VStack(spacing: 10) {
            if isExpandedStage {
                orbitTopBar
                    .transition(.move(edge: .top).combined(with: .opacity))

                heroCrystalCard
                    .transition(.scale(scale: 0.97, anchor: .top).combined(with: .opacity))

                if !viewModel.translatedText.isEmpty {
                    floatingTwinActionDock
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } else {
                spotlightCapsuleBar
                    .transition(.scale(scale: 0.97).combined(with: .opacity))

                if activeDrawer == .engine {
                    inlineEnginePickerStrip
                        .padding(.horizontal, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            if viewModel.accessibilityHintVisible {
                accessibilityPill
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 42)
        .padding(.vertical, 36)
        .frame(width: 532)
        .fixedSize(horizontal: true, vertical: true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            onContentHeightChange(newHeight)
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.86), value: isExpandedStage)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: activeDrawer)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: isEditingSource)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: viewModel.translatedText.isEmpty)
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: viewModel.accessibilityHintVisible)
        .onChange(of: viewModel.sourceText) { _, newValue in
            if newValue.isEmpty {
                isEditingSource = false
            }
        }
        .onChange(of: forceEditSourceToken) { _, _ in
            activeDrawer = nil
            if isExpandedStage {
                isEditingSource = true
            }
            focusToken += 1
        }
    }

    // MARK: - 态一：极光输入光柱

    private var spotlightCapsuleBar: some View {
        HStack(spacing: 12) {
            PrismOrbView(theme: theme, isActive: viewModel.isTranslating, size: 32)

            SubmittableTextView(
                text: $viewModel.sourceText,
                placeholder: L10n.t(.inputPlaceholder),
                shouldFocusToken: focusToken,
                selectAllOnFocus: true,
                onSubmit: {
                    activeDrawer = nil
                    isEditingSource = false
                    viewModel.translate()
                },
                onEscape: onClose
            )
            .frame(height: 30)

            HStack(spacing: 6) {
                if !viewModel.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        activeDrawer = nil
                        isEditingSource = false
                        viewModel.translate()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle().fill(
                                    LinearGradient(
                                        colors: [theme.primaryColor, theme.secondaryColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                    .help("回车翻译")
                }

                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .engine) ? nil : .engine
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isCustomEngine ? Color.purple : theme.primaryColor)
                            .frame(width: 5.5, height: 5.5)
                        Text(settings.activeEngineDisplayName)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(colorScheme == .light ? Color.primary.opacity(0.78) : Color.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        Capsule().fill(
                            activeDrawer == .engine
                                ? theme.primaryColor.opacity(0.16)
                                : (colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                        )
                    )
                }
                .buttonStyle(.plain)
                .help("切换翻译引擎")

                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(colorScheme == .light ? Color.primary.opacity(0.68) : Color.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("偏好设置")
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
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
    }

    // MARK: - 岛 1：极致简洁、零黏连、永不崩溃的顶部控制条

    private var orbitTopBar: some View {
        HStack(spacing: 8) {
            // 左侧：一枚干净克制的「引擎 · 语种」轻盈微胶囊（纯 SwiftUI Button，绝不使用原生 Menu）
            HStack(spacing: 0) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .engine) ? nil : .engine
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isCustomEngine ? Color.purple : theme.primaryColor)
                            .frame(width: 5.5, height: 5.5)
                        Text(settings.activeEngineDisplayName)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(activeDrawer == .engine ? theme.primaryColor : .primary.opacity(0.88))
                            .lineLimit(1)
                    }
                    .padding(.leading, 11)
                    .padding(.trailing, 8)
                    .frame(height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("切换翻译引擎")

                Text("·")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.quaternary)

                // 源语言按钮
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .sourceLanguage) ? nil : .sourceLanguage
                    }
                } label: {
                    Text(shortSourceLabel)
                        .font(.system(size: 11.5, weight: settings.sourceLanguage == .auto ? .regular : .medium))
                        .foregroundStyle(activeDrawer == .sourceLanguage ? theme.primaryColor : .secondary)
                        .padding(.leading, 8)
                        .padding(.trailing, 5)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("切换源语言")

                // 快速交换按钮（点击旋转 180° 并双向互译）
                Button {
                    activeDrawer = nil
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                        swapRotation += 180
                    }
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
                .help("快速交换源语言与目标语言")

                // 目标语言按钮
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeDrawer = (activeDrawer == .targetLanguage) ? nil : .targetLanguage
                    }
                } label: {
                    Text(viewModel.resolvedTargetLanguage.shortLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(activeDrawer == .targetLanguage ? theme.primaryColor : .primary.opacity(0.9))
                        .padding(.leading, 5)
                        .padding(.trailing, 11)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("切换目标语言")
            }
            .glassEffect(glassStyle, in: .capsule)
            .overlay(Capsule().strokeBorder(hairlineStrokeColor, lineWidth: 0.65).allowsHitTesting(false))

            Spacer(minLength: 8)

            // 右侧：收拢为一颗修长干净的微胶囊（零多球黏连）
            HStack(spacing: 2) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        isPinned.toggle()
                    }
                } label: {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isPinned ? theme.primaryColor : .secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(isPinned ? "取消置顶" : "固定置顶")

                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("偏好设置")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("关闭 (Esc)")
            }
            .padding(.horizontal, 4)
            .glassEffect(glassStyle, in: .capsule)
            .overlay(Capsule().strokeBorder(hairlineStrokeColor, lineWidth: 0.65).allowsHitTesting(false))
        }
        .padding(.horizontal, 4)
    }

    private var shortSourceLabel: String {
        if settings.sourceLanguage != .auto {
            return settings.sourceLanguage.shortLabel
        }
        guard let detected = viewModel.detectedSourceLanguage else { return L10n.t(.autoShort) }
        return LanguageDetector.inferTargetLanguageEnum(from: detected, fallbackText: viewModel.sourceText).shortLabel
    }

    // MARK: - 内嵌优雅选择条

    private var inlineEnginePickerStrip: some View {
        FlowChipsLayout(spacing: 6) {
            pickerChip(
                title: L10n.t(.freeTranslate),
                selected: settings.selectedEngine == .free,
                accent: theme.primaryColor
            ) {
                activeDrawer = nil
                viewModel.selectEngine(.free)
            }

            ForEach(settings.customModels) { model in
                pickerChip(
                    title: model.name,
                    selected: settings.selectedEngine == .custom(model.id),
                    accent: .purple
                ) {
                    activeDrawer = nil
                    viewModel.selectEngine(.custom(model.id))
                }
            }

            Button {
                activeDrawer = nil
                onOpenSettings()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .bold))
                    Text(L10n.t(.configureModels))
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    Capsule().strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12),
                        style: StrokeStyle(lineWidth: 0.75, dash: [3, 2])
                    )
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var inlineSourceLanguagePickerStrip: some View {
        FlowChipsLayout(spacing: 6) {
            ForEach(TargetLanguage.allCases) { lang in
                pickerChip(
                    title: lang.localizedDisplayName,
                    selected: settings.sourceLanguage == lang,
                    accent: theme.primaryColor
                ) {
                    activeDrawer = nil
                    viewModel.selectSourceLanguage(lang)
                }
            }
        }
    }

    private var inlineTargetLanguagePickerStrip: some View {
        FlowChipsLayout(spacing: 6) {
            ForEach(TargetLanguage.allCases) { lang in
                let isSelected = (lang == .auto && !settings.hasUserCustomizedTargetLanguage)
                    || (lang != .auto && settings.hasUserCustomizedTargetLanguage && settings.targetLanguage == lang)
                    || (lang == settings.targetLanguage && !settings.hasUserCustomizedTargetLanguage && lang != .auto)
                pickerChip(
                    title: lang.localizedDisplayName,
                    selected: isSelected && (lang != .auto || !settings.hasUserCustomizedTargetLanguage),
                    accent: theme.primaryColor
                ) {
                    activeDrawer = nil
                    viewModel.selectTargetLanguage(lang)
                }
            }
        }
    }

    private func pickerChip(
        title: String,
        selected: Bool,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? accent : .primary.opacity(0.84))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(
                            selected
                                ? accent.opacity(colorScheme == .dark ? 0.22 : 0.14)
                                : (colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? accent.opacity(0.45) : .clear,
                                lineWidth: 0.75
                            )
                        )
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 岛 2：中央无内框 Hero 水晶主舞台

    private var heroCrystalCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            // 内嵌展开的引擎、源语言或目标语言快捷切换区
            if let drawer = activeDrawer {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(drawerTitle(for: drawer))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                                activeDrawer = nil
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }

                    switch drawer {
                    case .engine:
                        inlineEnginePickerStrip
                    case .sourceLanguage:
                        inlineSourceLanguagePickerStrip
                    case .targetLanguage:
                        inlineTargetLanguagePickerStrip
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
                    PrismaticEdgeOverlay(
                        theme: theme,
                        isAnimating: true,
                        cornerRadius: 26
                    )
                }
            }
            .allowsHitTesting(false)
        )
    }

    private func drawerTitle(for drawer: InlinePickerDrawer) -> String {
        switch drawer {
        case .engine: return L10n.t(.selectEngine)
        case .sourceLanguage: return L10n.t(.selectSourceLanguage)
        case .targetLanguage: return L10n.t(.selectTargetLanguage)
        }
    }

    private var hairlineDivider: some View {
        LinearGradient(
            colors: [
                Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.08),
                Color.primary.opacity(0.03),
                .clear
            ],
            startPoint: .leading,
            endPoint: .trailing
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
                    shouldFocusToken: focusToken,
                    selectAllOnFocus: true,
                    onSubmit: {
                        isEditingSource = false
                        viewModel.translate()
                    },
                    onEscape: {
                        isEditingSource = false
                    }
                )
                .frame(height: 60)

                HStack(spacing: 8) {
                    Text(L10n.t(.editHints))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button(L10n.t(.clear)) {
                        viewModel.clear()
                        isEditingSource = false
                        focusToken += 1
                    }
                    .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))

                    Button {
                        isEditingSource = false
                        viewModel.translate()
                    } label: {
                        HStack(spacing: 4) {
                            Text(L10n.t(.translateAction))
                            Image(systemName: "return")
                                .font(.system(size: 9.5, weight: .semibold))
                                .opacity(0.75)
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
                    focusToken += 1
                }
                .help("点击编辑原文，回车重新翻译")
        }
    }

    @ViewBuilder
    private var translationHeroStage: some View {
        if let error = viewModel.errorMessage {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.orange)
                Text(error)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary.opacity(0.9))
                    .textSelection(.enabled)
            }
            .padding(.vertical, 6)
        } else if viewModel.isTranslating && viewModel.translatedText.isEmpty {
            HStack(spacing: 10) {
                PrismOrbView(theme: theme, isActive: true, size: 22)
                Text(L10n.t(.translating))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 14)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(viewModel.translatedText)
                        .font(heroTranslationFont)
                        .tracking(isWordHeroMode ? -0.4 : 0)
                        .lineSpacing(isWordHeroMode ? 2 : (isShortSentenceMode ? 5.5 : 5))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if viewModel.isTranslating {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(theme.primaryColor)
                                .frame(width: 6, height: 6)
                            Text(L10n.t(.streaming))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    if !viewModel.dictionaryEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(viewModel.dictionaryEntries) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(entry.partOfSpeech)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : theme.primaryColor)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3.5)
                                        .background(
                                            Capsule().fill(
                                                theme.primaryColor.opacity(colorScheme == .dark ? 0.34 : 0.14)
                                            )
                                        )
                                        .fixedSize()

                                    FlowChipsLayout(spacing: 6) {
                                        ForEach(entry.meanings, id: \.self) { meaning in
                                            let isHovered = hoveredDictWord == meaning
                                            Button {
                                                viewModel.copySnippet(meaning, side: .target, toast: "已复制「\(meaning)」")
                                            } label: {
                                                Text(meaning)
                                                    .font(.system(size: 12.5, weight: .regular))
                                                    .foregroundStyle(.primary.opacity(isHovered ? 1 : 0.85))
                                                    .padding(.horizontal, 9)
                                                    .padding(.vertical, 3.5)
                                                    .background(
                                                        Capsule()
                                                            .fill(
                                                                colorScheme == .dark
                                                                    ? Color.white.opacity(isHovered ? 0.14 : 0.065)
                                                                    : Color.black.opacity(isHovered ? 0.09 : 0.045)
                                                            )
                                                            .overlay(
                                                                Capsule().strokeBorder(
                                                                    colorScheme == .dark
                                                                        ? Color.white.opacity(isHovered ? 0.30 : 0.12)
                                                                        : Color.black.opacity(isHovered ? 0.14 : 0.06),
                                                                    lineWidth: 0.6
                                                                )
                                                            )
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                            .onHover { hovering in
                                                hoveredDictWord = hovering ? meaning : nil
                                            }
                                            .help("点击复制该释义")
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 270)
        }
    }

    // MARK: - 岛 3：底部完全对称的双子液态玻璃胶囊（[复制图标] 源 | 译  &  [声波图标] 源 | 译）

    private var floatingTwinActionDock: some View {
        let srcLabel = viewModel.speechShortLabel(for: .source)
        let dstLabel = viewModel.speechShortLabel(for: .target)

        let isSourceCopied = viewModel.copiedSide == .source
        let isTargetCopied = viewModel.copiedSide == .target
        let anyCopied = isSourceCopied || isTargetCopied

        let isSourceSpeaking = viewModel.speakingSide == .source
        let isTargetSpeaking = viewModel.speakingSide == .target
        let anySpeaking = isSourceSpeaking || isTargetSpeaking

        return HStack(spacing: 10) {
            // 左胶囊：复制（与发音胶囊结构、字色、间距完全对称）
            HStack(spacing: 0) {
                Button {
                    viewModel.copyTranslation()
                } label: {
                    Image(systemName: anyCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: anyCopied ? .semibold : .regular))
                        .foregroundStyle(anyCopied ? Color.green : .secondary)
                        .frame(width: 28, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("复制译文")

                Button {
                    viewModel.copySource()
                } label: {
                    Text(srcLabel)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(isSourceCopied ? Color.green : .primary.opacity(0.76))
                        .padding(.leading, 2)
                        .padding(.trailing, 8)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("复制原文 (\(srcLabel))")

                Rectangle()
                    .fill(Color.primary.opacity(0.14))
                    .frame(width: 0.65, height: 11)

                Button {
                    viewModel.copyTranslation()
                } label: {
                    Text(dstLabel)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(isTargetCopied ? Color.green : .primary.opacity(0.76))
                        .padding(.leading, 8)
                        .padding(.trailing, 11)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("复制译文 (\(dstLabel))")
            }
            .padding(.leading, 3)
            .glassEffect(
                anyCopied
                    ? glassStyle.tint(.green.opacity(0.18)).interactive()
                    : glassStyle.interactive(),
                in: .capsule
            )
            .overlay(Capsule().strokeBorder(hairlineStrokeColor, lineWidth: 0.65).allowsHitTesting(false))

            // 右胶囊：发音（与复制胶囊完全镜像对称，两边语种默认平权不高亮强调）
            HStack(spacing: 0) {
                Button {
                    viewModel.speak(side: viewModel.primarySpeechSide)
                } label: {
                    MiniWaveIcon(isPlaying: anySpeaking)
                        .foregroundStyle(anySpeaking ? theme.primaryColor : .secondary)
                        .frame(width: 28, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("朗读")

                Button {
                    viewModel.speak(side: .source)
                } label: {
                    Text(srcLabel)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(isSourceSpeaking ? theme.primaryColor : .primary.opacity(0.76))
                        .padding(.leading, 2)
                        .padding(.trailing, 8)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("朗读原文 (\(srcLabel))")

                Rectangle()
                    .fill(Color.primary.opacity(0.14))
                    .frame(width: 0.65, height: 11)

                Button {
                    viewModel.speak(side: .target)
                } label: {
                    Text(dstLabel)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(isTargetSpeaking ? theme.primaryColor : .primary.opacity(0.76))
                        .padding(.leading, 8)
                        .padding(.trailing, 11)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("朗读译文 (\(dstLabel))")
            }
            .padding(.leading, 3)
            .glassEffect(
                anySpeaking
                    ? glassStyle.tint(theme.primaryColor.opacity(0.16)).interactive()
                    : glassStyle.interactive(),
                in: .capsule
            )
            .overlay(Capsule().strokeBorder(hairlineStrokeColor, lineWidth: 0.65).allowsHitTesting(false))
        }
    }

    private var heroTranslationFont: Font {
        if isWordHeroMode {
            return .system(size: 30, weight: .medium, design: .rounded)
        } else if isShortSentenceMode {
            return .system(size: 19.5, weight: .regular)
        } else {
            return .system(size: 15.5, weight: .regular)
        }
    }

    // MARK: - 权限轻提示微胶囊

    private var accessibilityPill: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.circle.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 13))

            Text("\(L10n.t(.accessibilityBannerPrefix)) \(settings.selectionTranslateShortcut.compactLabel)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button(L10n.t(.openSettingsShort)) {
                _ = SelectionCaptureManager.hasAccessibilityPermission(prompt: true)
                SelectionCaptureManager.openAccessibilitySettings()
            }
            .buttonStyle(LucidButtonStyle(variant: .accent(theme), compact: true))

            Button {
                viewModel.accessibilityHintVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassEffect(glassStyle.tint(.orange.opacity(0.14)), in: .capsule)
        .overlay(Capsule().strokeBorder(hairlineStrokeColor, lineWidth: 0.65).allowsHitTesting(false))
    }
}

/// 轻巧换行流式标签布局
struct FlowChipsLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
