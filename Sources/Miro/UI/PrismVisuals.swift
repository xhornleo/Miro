import AppKit
import Carbon
import SwiftUI

/// 共享的深浅色玻璃材质与微边框解析器
enum GlassStyleResolver {
    static func glass(
        for appearance: GlassAppearance,
        colorScheme: ColorScheme,
        lightRegularOpacity: Double = 0.68,
        lightClearOpacity: Double = 0.38
    ) -> Glass {
        guard colorScheme == .light else { return appearance.swiftUIGlass }
        return appearance == .regular
            ? .regular.tint(Color.white.opacity(lightRegularOpacity))
            : .clear.tint(Color.white.opacity(lightClearOpacity))
    }

    static func hairlineBorderColor(for colorScheme: ColorScheme) -> Color {
        subtleStroke(for: colorScheme, dark: 0.20, light: 0.09)
    }

    static func subtleFill(for colorScheme: ColorScheme, dark: Double = 0.06, light: Double = 0.045) -> Color {
        colorScheme == .dark ? Color.white.opacity(dark) : Color.black.opacity(light)
    }

    static func subtleStroke(for colorScheme: ColorScheme, dark: Double = 0.15, light: Double = 0.09) -> Color {
        colorScheme == .dark ? Color.white.opacity(dark) : Color.black.opacity(light)
    }
}

/// 复用的圆角液态玻璃表面底板（自动适配深浅色与高亮描边）
struct GlassSurfaceBox: View {
    var cornerRadius: CGFloat = 18
    var highlighted: Bool = false
    var accent: Color = .clear
    var fillOpacity: (dark: Double, light: Double) = (0.042, 0.030)
    var strokeOpacity: (dark: Double, light: Double) = (0.15, 0.08)
    var lineWidth: CGFloat = 0.7

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(GlassStyleResolver.subtleFill(
                for: colorScheme,
                dark: highlighted ? 0.075 : fillOpacity.dark,
                light: highlighted ? 0.055 : fillOpacity.light
            ))
            .overlay(
                shape.strokeBorder(
                    highlighted
                        ? accent.opacity(0.50)
                        : GlassStyleResolver.subtleStroke(for: colorScheme, dark: strokeOpacity.dark, light: strokeOpacity.light),
                    lineWidth: highlighted ? 1.1 : lineWidth
                )
            )
    }
}

/// 复用的玻璃卡片容器
struct GlassCard<Content: View>: View {
    var alignment: HorizontalAlignment = .leading
    var spacing: CGFloat = 12
    var padding: CGFloat = 16
    var highlighted: Bool = false
    var accent: Color = .clear
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: alignment, spacing: spacing, content: content)
            .padding(padding)
            .background(GlassSurfaceBox(highlighted: highlighted, accent: accent))
    }
}

extension View {
    /// 胶囊玻璃容器 + 细发丝描边
    func glassCapsuleSurface(_ glassStyle: Glass, border: Color, lineWidth: CGFloat = 0.65) -> some View {
        self
            .glassEffect(glassStyle, in: .capsule)
            .overlay(Capsule().strokeBorder(border, lineWidth: lineWidth).allowsHitTesting(false))
    }
}

/// 深浅色自适应的微光棱镜核心徽章
struct PrismOrbView: View {
    let theme: PrismAccentTheme
    let isActive: Bool
    var size: CGFloat = 28

    @Environment(\.colorScheme) private var colorScheme
    @State private var phase: Double = 0
    @State private var isPulsing: Bool = false

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [
                        theme.primaryColor.opacity(isActive ? 0.45 : (isDark ? 0.26 : 0.22)),
                        theme.secondaryColor.opacity(isActive ? 0.20 : 0.06),
                        .clear
                    ],
                    center: .center, startRadius: 0, endRadius: size * 0.72
                ))
                .frame(width: size * 1.32, height: size * 1.32)
                .blur(radius: isActive ? 4 : 2)

            Circle()
                .fill(LinearGradient(
                    colors: isDark
                        ? [Color(red: 0.09, green: 0.14, blue: 0.25), Color(red: 0.05, green: 0.08, blue: 0.16)]
                        : [Color.white.opacity(0.95), Color(red: 0.90, green: 0.95, blue: 1.0)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(
                            AngularGradient(colors: theme.spectrumColors, center: .center, angle: .degrees(phase)),
                            lineWidth: isActive ? 1.6 : 1.0
                        )
                        .opacity(isActive ? 0.95 : (isDark ? 0.55 : 0.48))
                )
                .shadow(color: isDark ? .black.opacity(0.28) : theme.primaryColor.opacity(0.18), radius: 4, y: 1.5)

            MiroLensMark(primaryColor: theme.primaryColor, secondaryColor: theme.secondaryColor, size: size * 0.58)
                .scaleEffect(isPulsing ? 1.08 : 1.0)
        }
        .frame(width: size, height: size)
        .onAppear { updateAnimation(active: isActive) }
        .onChange(of: isActive) { _, active in updateAnimation(active: active) }
        .onDisappear {
            phase = 0
            isPulsing = false
        }
    }

    private func updateAnimation(active: Bool) {
        if active {
            phase = 0
            isPulsing = false
            withAnimation(.linear(duration: 2.0).repeatForever(autoreverses: false)) {
                phase = 360
            }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.24)) {
                phase = 0
                isPulsing = false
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
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.white.opacity(0.42), Color.white.opacity(0.10), theme.primaryColor.opacity(0.16), Color.white.opacity(0.26)]
                        : [Color.white.opacity(0.90), Color.black.opacity(0.08), theme.primaryColor.opacity(0.18), Color.black.opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: 0.85
            )
            if isAnimating {
                shape
                    .strokeBorder(AngularGradient(colors: theme.spectrumColors, center: .center, angle: .degrees(rotation)), lineWidth: 1.65)
                    .blur(radius: 0.35)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .onAppear { updateRotation(animating: isAnimating) }
        .onChange(of: isAnimating) { _, animating in updateRotation(animating: animating) }
        .onDisappear { rotation = 0 }
    }

    private func updateRotation(animating: Bool) {
        if animating {
            rotation = 0
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                rotation = 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                rotation = 0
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
        let isDark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: 7.5, style: .continuous)
        Text(symbol)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary.opacity(0.88))
            .frame(minWidth: wide ? 48 : 28, minHeight: 28)
            .padding(.horizontal, wide ? 8 : 5)
            .background(
                shape
                    .fill(LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.18), Color.white.opacity(0.06)]
                            : [Color.white.opacity(0.90), Color.black.opacity(0.04)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .overlay(shape.strokeBorder(GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.28, light: 0.12), lineWidth: 0.75))
                    .shadow(color: .black.opacity(isDark ? 0.18 : 0.08), radius: 1.5, y: 1)
            )
    }
}

/// 极简声波律动指示器
struct MiniWaveIcon: View {
    let isPlaying: Bool

    var body: some View {
        let heights: [CGFloat] = isPlaying ? [11, 5, 12] : [6, 10, 7]
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1)
                    .fill(.primary)
                    .frame(width: 2, height: heights[idx])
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
}

/// 协调所有快捷键录制控件的互斥生命周期，确保同一时刻最多只有一个录制器活跃且关闭窗口时必然恢复全局热键
@MainActor
final class HotKeyRecorderCoordinator {
    static let shared = HotKeyRecorderCoordinator()

    private var activeID: UUID?
    private var localMonitor: Any?
    private var onStopped: (() -> Void)?

    private init() {}

    var isRecordingAny: Bool {
        activeID != nil
    }

    func startRecording(
        id: UUID,
        onStopped: @escaping () -> Void,
        onKeyDown: @escaping (NSEvent) -> Void
    ) {
        let wasAlreadyRecording = (activeID != nil)
        if wasAlreadyRecording {
            teardownMonitorOnly()
        } else {
            HotKeyManager.active?.suspendTemporarily()
        }

        activeID = id
        self.onStopped = onStopped
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                onKeyDown(event)
            }
            return nil
        }
    }

    func stopRecording(id: UUID) {
        guard activeID == id else { return }
        teardownMonitorOnly()
        HotKeyManager.active?.resume()
    }

    func cancelAll() {
        guard activeID != nil else { return }
        teardownMonitorOnly()
        HotKeyManager.active?.resume()
    }

    private func teardownMonitorOnly() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        let stopCallback = onStopped
        activeID = nil
        onStopped = nil
        stopCallback?()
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
    @State private var recorderID = UUID()
    @State private var isRecording = false

    var body: some View {
        let caps = shortcut.keycaps
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button {
            isRecording ? stopRecording() : startRecording()
        } label: {
            HStack(spacing: 4) {
                if isRecording {
                    Circle().fill(theme.primaryColor).frame(width: 6, height: 6)
                    Text(L10n.t(.pressShortcut))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.primaryColor)
                } else {
                    ForEach(0..<caps.count, id: \.self) { idx in
                        GlassKeycap(symbol: caps[idx], wide: caps[idx].count > 2)
                    }
                }
            }
            .padding(.horizontal, isRecording ? 12 : 6)
            .frame(minWidth: 96, minHeight: 34)
            .background(
                shape
                    .fill(isRecording ? theme.primaryColor.opacity(0.14) : GlassStyleResolver.subtleFill(for: colorScheme, dark: 0.05, light: 0.035))
                    .overlay(shape.strokeBorder(
                        isRecording ? theme.primaryColor.opacity(0.65) : GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.14, light: 0.09),
                        lineWidth: isRecording ? 1.2 : 0.7
                    ))
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(L10n.t(isRecording ? .pressShortcut : .shortcutsSubtitle))
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        onConflict?(nil)
        let id = recorderID
        isRecording = true

        HotKeyRecorderCoordinator.shared.startRecording(
            id: id,
            onStopped: {
                isRecording = false
            },
            onKeyDown: { event in
                if event.keyCode == UInt16(kVK_Escape) {
                    HotKeyRecorderCoordinator.shared.stopRecording(id: id)
                    return
                }
                let carbonMods = HotKeyShortcut.carbonModifiers(from: event.modifierFlags.intersection([.command, .option, .control, .shift]))
                guard carbonMods != 0 else {
                    NSSound.beep()
                    onConflict?("快捷键至少需要包含 ⌘、⌥、⌃ 或 ⇧ 修饰键")
                    return
                }
                let candidate = HotKeyShortcut(keyCode: UInt32(event.keyCode), carbonModifiers: carbonMods)
                if let conflictingShortcut, candidate == conflictingShortcut {
                    NSSound.beep()
                    onConflict?("该组合键 \(candidate.compactLabel) 已被另一项动作占用，请换一个")
                    return
                }
                onConflict?(nil)
                shortcut = candidate
                HotKeyRecorderCoordinator.shared.stopRecording(id: id)
            }
        )
    }

    private func stopRecording() {
        HotKeyRecorderCoordinator.shared.stopRecording(id: recorderID)
        isRecording = false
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
        let style = resolvedColors(pressed: configuration.isPressed)
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(style.fg)
            .padding(.horizontal, compact ? 11 : 14)
            .frame(height: compact ? 25 : 30)
            .background(Capsule().fill(style.bg).overlay(Capsule().strokeBorder(style.border, lineWidth: 0.75)))
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }

    private func resolvedColors(pressed: Bool) -> (fg: Color, bg: Color, border: Color) {
        let isDark = colorScheme == .dark
        switch variant {
        case .accent(let theme) where theme == .monochrome:
            return (
                .primary,
                GlassStyleResolver.subtleFill(for: colorScheme, dark: pressed ? 0.22 : 0.15, light: pressed ? 0.14 : 0.09),
                GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.28, light: 0.14)
            )
        case .accent(let theme):
            return (
                isDark ? Color.white.opacity(0.95) : theme.primaryColor,
                theme.primaryColor.opacity(isDark ? (pressed ? 0.36 : 0.26) : (pressed ? 0.22 : 0.15)),
                theme.primaryColor.opacity(isDark ? 0.48 : 0.34)
            )
        case .subtle:
            return (
                .primary.opacity(0.84),
                GlassStyleResolver.subtleFill(for: colorScheme, dark: pressed ? 0.14 : 0.08, light: pressed ? 0.09 : 0.05),
                GlassStyleResolver.subtleStroke(for: colorScheme, dark: 0.15, light: 0.09)
            )
        }
    }
}
