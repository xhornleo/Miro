import AppKit
import Carbon
import SwiftUI

/// 深浅色自适应的微光棱镜核心徽章
struct PrismOrbView: View {
    let theme: PrismAccentTheme
    let isActive: Bool
    var size: CGFloat = 28

    @Environment(\.colorScheme) private var colorScheme
    @State private var phase: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            theme.primaryColor.opacity(isActive ? 0.45 : (colorScheme == .dark ? 0.26 : 0.22)),
                            theme.secondaryColor.opacity(isActive ? 0.20 : 0.06),
                            .clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: size * 0.72
                    )
                )
                .frame(width: size * 1.32, height: size * 1.32)
                .blur(radius: isActive ? 4 : 2)

            Circle()
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(red: 0.09, green: 0.14, blue: 0.25), Color(red: 0.05, green: 0.08, blue: 0.16)]
                            : [Color.white.opacity(0.95), Color(red: 0.90, green: 0.95, blue: 1.0)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(
                            AngularGradient(
                                colors: theme.spectrumColors,
                                center: .center,
                                angle: .degrees(phase)
                            ),
                            lineWidth: isActive ? 1.6 : 1.0
                        )
                        .opacity(isActive ? 0.95 : (colorScheme == .dark ? 0.55 : 0.48))
                )
                .shadow(
                    color: colorScheme == .dark ? .black.opacity(0.28) : theme.primaryColor.opacity(0.18),
                    radius: 4,
                    y: 1.5
                )

            MiroLensMark(
                primaryColor: theme.primaryColor,
                secondaryColor: theme.secondaryColor,
                size: size * 0.58
            )
            .scaleEffect(isActive ? 1.08 : 1.0)
            .animation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true), value: isActive)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.linear(duration: isActive ? 2.0 : 9.0).repeatForever(autoreverses: false)) {
                phase = 360
            }
        }
        .onChange(of: isActive) { _, active in
            withAnimation(.linear(duration: active ? 2.0 : 9.0).repeatForever(autoreverses: false)) {
                phase += 360
            }
        }
    }
}

/// 深浅色自适应的镜面与虹彩折射描边
struct PrismaticEdgeOverlay: View {
    let theme: PrismAccentTheme
    let isAnimating: Bool
    var cornerRadius: CGFloat = 28

    @Environment(\.colorScheme) private var colorScheme
    @State private var rotation: Double = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [
                                Color.white.opacity(0.42),
                                Color.white.opacity(0.10),
                                theme.primaryColor.opacity(0.16),
                                Color.white.opacity(0.26)
                            ]
                            : [
                                Color.white.opacity(0.90),
                                Color.black.opacity(0.08),
                                theme.primaryColor.opacity(0.18),
                                Color.black.opacity(0.10)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )

            if isAnimating {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        AngularGradient(
                            colors: theme.spectrumColors,
                            center: .center,
                            angle: .degrees(rotation)
                        ),
                        lineWidth: 1.65
                    )
                    .blur(radius: 0.35)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                rotation = 360
            }
        }
    }
}

/// 深浅色自适应立体玻璃物理键帽
struct GlassKeycap: View {
    let symbol: String
    var wide: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(symbol)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary.opacity(0.88))
            .frame(minWidth: wide ? 48 : 28, minHeight: 28)
            .padding(.horizontal, wide ? 8 : 5)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.18), Color.white.opacity(0.06)]
                                : [Color.white.opacity(0.90), Color.black.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.28) : Color.black.opacity(0.12),
                                lineWidth: 0.75
                            )
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.08), radius: 1.5, y: 1)
            )
    }
}

/// 极简声波律动指示器
struct MiniWaveIcon: View {
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1)
                    .fill(.primary)
                    .frame(width: 2, height: barHeight(idx))
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.42 + Double(idx) * 0.1).repeatForever(autoreverses: true)
                            : .easeOut(duration: 0.2),
                        value: isPlaying
                    )
            }
        }
        .frame(width: 14, height: 14)
    }

    private func barHeight(_ index: Int) -> CGFloat {
        if !isPlaying {
            return [6, 10, 7][index]
        }
        return [11, 5, 12][index]
    }
}

/// 手动录制全局快捷键的液态玻璃控件（录制期间自动挂起现有热键并检测冲突）
struct HotKeyRecorderButton: View {
    @ObservedObject private var settings = AppSettings.shared
    @Binding var shortcut: HotKeyShortcut
    var conflictingShortcut: HotKeyShortcut? = nil
    var onConflict: ((String?) -> Void)? = nil
    let theme: PrismAccentTheme

    @Environment(\.colorScheme) private var colorScheme
    @State private var isRecording = false
    @State private var localMonitor: Any?

    private var recorderFillColor: Color {
        if isRecording {
            return theme.primaryColor.opacity(0.14)
        }
        return colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.035)
    }

    private var recorderStrokeColor: Color {
        if isRecording {
            return theme.primaryColor.opacity(0.65)
        }
        return colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)
    }

    var body: some View {
        Button {
            if isRecording {
                stopRecording(shouldResumeHotKeys: true)
            } else {
                startRecording()
            }
        } label: {
            recorderLabel
        }
        .buttonStyle(.plain)
        .help(isRecording ? "按下带修饰键的组合键保存，按 Esc 取消" : "点击录制自定义快捷键")
        .onDisappear {
            if isRecording {
                stopRecording(shouldResumeHotKeys: true)
            }
        }
    }

    private var recorderLabel: some View {
        let caps = shortcut.keycaps
        return HStack(spacing: 4) {
            if isRecording {
                Circle()
                    .fill(theme.primaryColor)
                    .frame(width: 6, height: 6)
                Text(L10n.t(.pressShortcut))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.primaryColor)
            } else {
                ForEach(0..<caps.count, id: \.self) { idx in
                    let key = caps[idx]
                    GlassKeycap(symbol: key, wide: key.count > 2)
                }
            }
        }
        .padding(.horizontal, isRecording ? 12 : 6)
        .frame(minWidth: 96, minHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(recorderFillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(recorderStrokeColor, lineWidth: isRecording ? 1.2 : 0.7)
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func startRecording() {
        stopRecording(shouldResumeHotKeys: false)
        onConflict?(nil)
        HotKeyManager.active?.suspendTemporarily()
        isRecording = true

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording(shouldResumeHotKeys: true)
                return nil
            }

            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let carbonMods = HotKeyShortcut.carbonModifiers(from: flags)
            guard carbonMods != 0 else {
                NSSound.beep()
                onConflict?("快捷键至少需要包含 ⌘、⌥、⌃ 或 ⇧ 修饰键")
                return nil
            }

            let candidate = HotKeyShortcut(keyCode: UInt32(event.keyCode), carbonModifiers: carbonMods)
            if let conflictingShortcut, candidate == conflictingShortcut {
                NSSound.beep()
                onConflict?("该组合键 \(candidate.compactLabel) 已被另一项动作占用，请换一个")
                return nil
            }

            onConflict?(nil)
            shortcut = candidate
            stopRecording(shouldResumeHotKeys: true)
            return nil
        }
    }

    private func stopRecording(shouldResumeHotKeys: Bool) {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        isRecording = false
        if shouldResumeHotKeys {
            HotKeyManager.active?.resume()
        }
    }
}

/// 极简通透的 Lucid 玻璃胶囊按钮，彻底替代刺眼的系统荧光蓝按钮
struct LucidButtonStyle: ButtonStyle {
    enum Variant {
        case accent(PrismAccentTheme)
        case subtle
    }

    let variant: Variant
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, compact ? 11 : 14)
            .frame(height: compact ? 25 : 30)
            .background(
                Capsule()
                    .fill(backgroundColor(pressed: configuration.isPressed))
                    .overlay(
                        Capsule()
                            .strokeBorder(borderColor, lineWidth: 0.75)
                    )
            )
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        switch variant {
        case .accent(let theme):
            if theme == .monochrome {
                return .primary
            }
            return colorScheme == .dark ? Color.white.opacity(0.95) : theme.primaryColor
        case .subtle:
            return .primary.opacity(0.84)
        }
    }

    private func backgroundColor(pressed: Bool) -> Color {
        switch variant {
        case .accent(let theme):
            if theme == .monochrome {
                return colorScheme == .dark
                    ? Color.white.opacity(pressed ? 0.22 : 0.15)
                    : Color.black.opacity(pressed ? 0.14 : 0.09)
            }
            return theme.primaryColor.opacity(
                colorScheme == .dark
                    ? (pressed ? 0.36 : 0.26)
                    : (pressed ? 0.22 : 0.15)
            )
        case .subtle:
            return colorScheme == .dark
                ? Color.white.opacity(pressed ? 0.14 : 0.08)
                : Color.black.opacity(pressed ? 0.09 : 0.05)
        }
    }

    private var borderColor: Color {
        switch variant {
        case .accent(let theme):
            if theme == .monochrome {
                return colorScheme == .dark ? Color.white.opacity(0.28) : Color.black.opacity(0.14)
            }
            return theme.primaryColor.opacity(colorScheme == .dark ? 0.48 : 0.34)
        case .subtle:
            return colorScheme == .dark ? Color.white.opacity(0.15) : Color.black.opacity(0.09)
        }
    }
}

