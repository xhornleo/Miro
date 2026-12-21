import AppKit
import SwiftUI

/// 阻止底层 isMovableByWindowBackground 劫持果冻 Dock 的左右拖拽手势
private struct PreventWindowDragView: NSViewRepresentable {
    func makeNSView(context: Context) -> NonDraggableNSView {
        NonDraggableNSView()
    }

    func updateNSView(_ nsView: NonDraggableNSView, context: Context) {}

    final class NonDraggableNSView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
    }
}

/// 底部「复制 · 语言 · 发音」果冻液态粘连三胶囊 Dock
/// - 默认选中源语言，默认粘连在右侧「发音」胶囊
/// - 左右拖拽中间语言胶囊（或直接按住某语种向两侧轻拖），即可像果冻一样断开一侧、粘连另一侧并自动触发复制或朗读
/// - 直接点击左/右功能胶囊同样会弹性切换粘连并触发动作
struct LiquidJellyActionDock: View {
    enum BondSide: Equatable {
        case copy
        case speak
    }

    @ObservedObject var viewModel: TranslationViewModel
    let theme: PrismAccentTheme
    let glassStyle: Glass

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var jellyNS
    @Namespace private var langSelectionNS

    private struct DragState: Equatable {
        var isDragging: Bool = false
        var translationX: CGFloat = 0
        var activeLangSide: TranslationViewModel.SpeechSide? = nil
    }

    @State private var bondedSide: BondSide = .speak
    @State private var selectedLangSide: TranslationViewModel.SpeechSide = .source
    @State private var lastCompletedTranslation: String = ""
    @GestureState private var dragState = DragState()

    // 精确调校的果冻粘连几何参数：
    // GlassEffectContainer(spacing: 15) 下，间距 ~5.5pt 产生恰到好处的一点点液态粘连，~22.5pt 彻底分离
    private let baseSpacing: CGFloat = 14
    private let restShift: CGFloat = 8.5
    private let maxDragShift: CGFloat = 13.5
    private let hardMaxOffset: CGFloat = 18.0
    private let cancelDeadZone: CGFloat = 5.5

    private var restingOffset: CGFloat {
        bondedSide == .speak ? restShift : -restShift
    }

    /// 带橡胶阻尼与硬上限的实时水平位移
    private var liveOffsetX: CGFloat {
        let raw = restingOffset + dragState.translationX * 0.42
        let damped: CGFloat
        if raw > maxDragShift {
            damped = maxDragShift + (raw - maxDragShift) * 0.22
        } else if raw < -maxDragShift {
            damped = -maxDragShift + (raw + maxDragShift) * 0.22
        } else {
            damped = raw
        }
        return min(max(damped, -hardMaxOffset), hardMaxOffset)
    }

    /// 拖拽越过中心死区时的实时预览吸附方向（死区内返回 nil 表示释放将取消动作）
    private var previewBondSide: BondSide? {
        if liveOffsetX <= -cancelDeadZone { return .copy }
        if liveOffsetX >= cancelDeadZone { return .speak }
        return nil
    }

    /// 轻微的果冻形变拉伸系数
    private var stretchFactor: CGFloat {
        guard dragState.isDragging else { return 0 }
        return min(abs(dragState.translationX) / 48.0, 1.0)
    }

    private var effectiveSelectedLangSide: TranslationViewModel.SpeechSide {
        dragState.activeLangSide ?? selectedLangSide
    }

    var body: some View {
        let srcLabel = viewModel.speechShortLabel(for: .source)
        let dstLabel = viewModel.speechShortLabel(for: .target)

        let isCopied = viewModel.copiedSide != nil
        let isSpeaking = viewModel.speakingSide != nil
        let isDragging = dragState.isDragging
        let activeSide: BondSide? = isDragging ? previewBondSide : bondedSide
        let hairlineBorder = GlassStyleResolver.hairlineBorderColor(for: colorScheme)

        GlassEffectContainer(spacing: 15) {
            HStack(spacing: baseSpacing) {
                // 左侧胶囊：复制
                Button {
                    bondAndExecute(.copy)
                } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: isCopied ? .semibold : .regular))
                        .foregroundStyle(
                            isCopied
                                ? Color.green
                                : (activeSide == .copy ? .primary : .secondary)
                        )
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(glassStyle.interactive(), in: .circle)
                .glassEffectID("jellyCopy", in: jellyNS)
                .overlay(
                    actionCapsuleOverlay(
                        isHighlighted: isCopied,
                        isBonded: activeSide == .copy,
                        highlightColor: .green,
                        bondColor: theme.primaryColor,
                        hairlineBorder: hairlineBorder
                    )
                )
                .scaleEffect(activeSide == .copy && isDragging ? 1.08 : 1.0)
                .help(L10n.t(effectiveSelectedLangSide == .source ? .tooltipCopySource : .tooltipCopyTarget))

                // 中间胶囊：源语言 | 目标语言（可点选 + 可左右像果冻一样拖拽粘连到两侧）
                languageJellyPill(srcLabel: srcLabel, dstLabel: dstLabel, hairlineBorder: hairlineBorder)
                    .offset(x: liveOffsetX)
                    .scaleEffect(
                        x: 1.0 + stretchFactor * 0.055,
                        y: 1.0 - stretchFactor * 0.04
                    )
                    .zIndex(2)

                // 右侧胶囊：发音（默认粘连侧）
                Button {
                    bondAndExecute(.speak)
                } label: {
                    MiniWaveIcon(isPlaying: isSpeaking)
                        .foregroundStyle(
                            isSpeaking
                                ? theme.primaryColor
                                : (activeSide == .speak ? .primary : .secondary)
                        )
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(glassStyle.interactive(), in: .circle)
                .glassEffectID("jellySpeak", in: jellyNS)
                .overlay(
                    actionCapsuleOverlay(
                        isHighlighted: isSpeaking,
                        isBonded: activeSide == .speak,
                        highlightColor: theme.primaryColor,
                        bondColor: theme.primaryColor,
                        hairlineBorder: hairlineBorder
                    )
                )
                .scaleEffect(activeSide == .speak && isDragging ? 1.08 : 1.0)
                .help(L10n.t(effectiveSelectedLangSide == .source ? .tooltipSpeakSource : .tooltipSpeakTarget))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
        .background(PreventWindowDragView())
        .animation(.spring(response: 0.36, dampingFraction: 0.66), value: bondedSide)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: effectiveSelectedLangSide)
        .animation(.spring(response: 0.26, dampingFraction: 0.76), value: isDragging)
        .onAppear {
            lastCompletedTranslation = viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
            selectedLangSide = viewModel.primarySpeechSide
        }
        .onChange(of: viewModel.isTranslating) { _, _ in
            resetSelectionIfNewTranslationCompleted()
        }
        .onChange(of: viewModel.translatedText) { _, _ in
            resetSelectionIfNewTranslationCompleted()
        }
        .onChange(of: viewModel.settings.nativeLanguage) { _, _ in
            selectedLangSide = viewModel.primarySpeechSide
        }
        .onDisappear {
            // @GestureState automatically cancels & resets on view teardown; also clear stale translation key
            lastCompletedTranslation = ""
        }
    }

    private func resetSelectionIfNewTranslationCompleted() {
        guard !viewModel.isTranslating else { return }
        let completed = viewModel.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !completed.isEmpty, completed != lastCompletedTranslation else { return }
        lastCompletedTranslation = completed
        selectedLangSide = viewModel.primarySpeechSide
        bondedSide = .speak
    }

    @ViewBuilder
    private func actionCapsuleOverlay(
        isHighlighted: Bool,
        isBonded: Bool,
        highlightColor: Color,
        bondColor: Color,
        hairlineBorder: Color
    ) -> some View {
        let isDark = colorScheme == .dark
        let fillColor: Color = if isHighlighted {
            highlightColor.opacity(isDark ? 0.22 : 0.14)
        } else if isBonded {
            bondColor.opacity(isDark ? 0.13 : 0.08)
        } else {
            .clear
        }
        let strokeColor: Color = if isHighlighted {
            highlightColor.opacity(isDark ? 0.52 : 0.40)
        } else if isBonded {
            bondColor.opacity(isDark ? 0.36 : 0.26)
        } else {
            hairlineBorder
        }
        Circle()
            .fill(fillColor)
            .overlay(Circle().strokeBorder(strokeColor, lineWidth: isHighlighted ? 0.9 : 0.65))
            .allowsHitTesting(false)
    }

    private func languageJellyPill(
        srcLabel: String,
        dstLabel: String,
        hairlineBorder: Color
    ) -> some View {
        HStack(spacing: 2) {
            languageSegment(label: srcLabel, side: .source)
            languageSegment(label: dstLabel, side: .target)
        }
        .padding(3)
        .frame(height: 34)
        .glassEffect(glassStyle.interactive(), in: .capsule)
        .glassEffectID("jellyLang", in: jellyNS)
        .overlay(Capsule().strokeBorder(hairlineBorder, lineWidth: 0.65).allowsHitTesting(false))
        .contentShape(Capsule())
    }

    private func languageSegment(label: String, side: TranslationViewModel.SpeechSide) -> some View {
        let isSelected = effectiveSelectedLangSide == side
        let segmentTooltip = side == .source
            ? "\(L10n.t(.tooltipCopySource)) / \(L10n.t(.tooltipSpeakSource)) (\(label))"
            : "\(L10n.t(.tooltipCopyTarget)) / \(L10n.t(.tooltipSpeakTarget)) (\(label))"
        return Text(label)
            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular, design: .rounded))
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(minWidth: 36, minHeight: 28)
            .padding(.horizontal, 6)
            .background {
                if isSelected {
                    Capsule()
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.16)
                                : Color.black.opacity(0.085)
                        )
                        .matchedGeometryEffect(id: "activeLangPill", in: langSelectionNS)
                }
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($dragState) { value, state, _ in
                        let dx = value.translation.width
                        if state.isDragging || abs(dx) >= 5 {
                            state.isDragging = true
                            state.translationX = dx
                            state.activeLangSide = side
                        }
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        let predictedDx = value.predictedEndTranslation.width
                        if abs(dx) < 5 {
                            // 轻点：切换选中语种
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                selectedLangSide = side
                            }
                            return
                        }

                        // 中心取消死区与最小拖拽距离校验：拉回中心释放则优雅取消，不误触发动作
                        guard abs(dx) >= 10 || abs(predictedDx) >= 16 else { return }
                        let predictedOffset = restingOffset + predictedDx * 0.42
                        let targetSide: BondSide
                        if predictedOffset <= -cancelDeadZone {
                            targetSide = .copy
                        } else if predictedOffset >= cancelDeadZone {
                            targetSide = .speak
                        } else {
                            return
                        }

                        withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) {
                            selectedLangSide = side
                            bondedSide = targetSide
                        }

                        executeAction(for: targetSide)
                    }
            )
            .help(segmentTooltip)
    }

    private func bondAndExecute(_ side: BondSide) {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.64)) {
            bondedSide = side
        }
        executeAction(for: side)
    }

    private func executeAction(for side: BondSide) {
        switch side {
        case .copy:
            if selectedLangSide == .source {
                viewModel.copySource()
            } else {
                viewModel.copyTranslation()
            }
        case .speak:
            viewModel.speak(side: selectedLangSide)
        }
    }
}
