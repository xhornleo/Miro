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

    @State private var bondedSide: BondSide = .speak
    @State private var selectedLangSide: TranslationViewModel.SpeechSide = .source
    @State private var dragTranslationX: CGFloat = 0
    @State private var isDragging: Bool = false
    @State private var hasPickedDragLang: Bool = false

    // 精确调校的果冻粘连几何参数：
    // GlassEffectContainer(spacing: 15) 下，间距 ~5.5pt 产生恰到好处的一点点液态粘连，~22.5pt 彻底分离
    private let baseSpacing: CGFloat = 14
    private let restShift: CGFloat = 8.5
    private let maxDragShift: CGFloat = 13.5

    private var restingOffset: CGFloat {
        bondedSide == .speak ? restShift : -restShift
    }

    /// 带橡胶阻尼的实时水平位移
    private var liveOffsetX: CGFloat {
        let raw = restingOffset + dragTranslationX * 0.42
        if raw > maxDragShift {
            return maxDragShift + (raw - maxDragShift) * 0.22
        } else if raw < -maxDragShift {
            return -maxDragShift + (raw + maxDragShift) * 0.22
        }
        return raw
    }

    /// 拖拽过中线时的实时预览吸附方向
    private var previewBondSide: BondSide {
        liveOffsetX < 0 ? .copy : .speak
    }

    /// 轻微的果冻形变拉伸系数
    private var stretchFactor: CGFloat {
        guard isDragging else { return 0 }
        let normalized = min(abs(dragTranslationX) / 48.0, 1.0)
        return normalized
    }

    var body: some View {
        let srcLabel = viewModel.speechShortLabel(for: .source)
        let dstLabel = viewModel.speechShortLabel(for: .target)

        let isCopied = viewModel.copiedSide != nil
        let isSpeaking = viewModel.speakingSide != nil
        let activeSide = isDragging ? previewBondSide : bondedSide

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
                .glassEffect(
                    isCopied
                        ? glassStyle.tint(.green.opacity(0.24)).interactive()
                        : (activeSide == .copy
                            ? glassStyle.tint(theme.primaryColor.opacity(colorScheme == .dark ? 0.14 : 0.10)).interactive()
                            : glassStyle.interactive()),
                    in: .circle
                )
                .glassEffectID("jellyCopy", in: jellyNS)
                .scaleEffect(activeSide == .copy && isDragging ? 1.08 : 1.0)
                .help("复制所选语言（也可将中间语言向左拖至此处）")

                // 中间胶囊：源语言 | 目标语言（可点选 + 可左右像果冻一样拖拽粘连到两侧）
                languageJellyPill(srcLabel: srcLabel, dstLabel: dstLabel, activeSide: activeSide)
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
                .glassEffect(
                    isSpeaking
                        ? glassStyle.tint(theme.primaryColor.opacity(0.24)).interactive()
                        : (activeSide == .speak
                            ? glassStyle.tint(theme.primaryColor.opacity(colorScheme == .dark ? 0.14 : 0.10)).interactive()
                            : glassStyle.interactive()),
                    in: .circle
                )
                .glassEffectID("jellySpeak", in: jellyNS)
                .scaleEffect(activeSide == .speak && isDragging ? 1.08 : 1.0)
                .help("朗读所选语言（也可将中间语言向右拖至此处）")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
        .background(PreventWindowDragView())
        .animation(.spring(response: 0.36, dampingFraction: 0.66), value: bondedSide)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: selectedLangSide)
        .animation(.spring(response: 0.26, dampingFraction: 0.76), value: isDragging)
        .onChange(of: viewModel.sourceText) { _, _ in
            // 切换新查词时，自动回归默认：选中源语言 + 粘连右侧发音
            selectedLangSide = .source
            bondedSide = .speak
        }
    }

    private func languageJellyPill(
        srcLabel: String,
        dstLabel: String,
        activeSide: BondSide
    ) -> some View {
        HStack(spacing: 2) {
            languageSegment(label: srcLabel, side: .source)
            languageSegment(label: dstLabel, side: .target)
        }
        .padding(3)
        .frame(height: 34)
        .glassEffect(glassStyle.interactive(), in: .capsule)
        .glassEffectID("jellyLang", in: jellyNS)
        .contentShape(Capsule())
    }

    private func languageSegment(label: String, side: TranslationViewModel.SpeechSide) -> some View {
        let isSelected = selectedLangSide == side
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
                    .onChanged { value in
                        let dx = value.translation.width
                        if !isDragging && abs(dx) >= 5 {
                            isDragging = true
                            selectedLangSide = side
                        }
                        if isDragging {
                            dragTranslationX = dx
                        }
                    }
                    .onEnded { value in
                        let dx = value.translation.width
                        if !isDragging && abs(dx) < 5 {
                            // 轻点：切换选中语种
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.76)) {
                                selectedLangSide = side
                            }
                            return
                        }

                        // 拖拽结束：根据方向弹性吸附粘连到左（复制）或右（发音）并立刻执行动作
                        let predictedX = restingOffset + (value.predictedEndTranslation.width * 0.48)
                        let targetSide: BondSide = predictedX < 0 ? .copy : .speak

                        withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) {
                            isDragging = false
                            dragTranslationX = 0
                            hasPickedDragLang = false
                            selectedLangSide = side
                            bondedSide = targetSide
                        }

                        executeAction(for: targetSide)
                    }
            )
            .help(side == .source ? "点选源语言 (\(label))，或向左拖复制、向右拖发音" : "点选目标语言 (\(label))，或向左拖复制、向右拖发音")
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
