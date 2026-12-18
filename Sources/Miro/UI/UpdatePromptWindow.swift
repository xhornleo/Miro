import AppKit
import Combine
import SwiftUI

// MARK: - 原生 Liquid Glass 自动更新弹窗

struct UpdatePromptView: View {
    @ObservedObject var updater: UpdateManager
    @ObservedObject var settings: AppSettings

    var onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var theme: PrismAccentTheme { settings.prismTheme }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RadialGradient(
                colors: [
                    theme.primaryColor.opacity(colorScheme == .dark ? 0.16 : 0.12),
                    theme.secondaryColor.opacity(colorScheme == .dark ? 0.06 : 0.04),
                    .clear
                ],
                center: .topLeading,
                startRadius: 0,
                endRadius: 300
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 18) {
                headerSection
                bodySection
                footerSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 22)
        }
        .frame(width: 472, height: 390)
        .onExitCommand {
            if !updater.state.isBusy {
                onClose()
            }
        }
    }

    // MARK: - 头部版本信息

    private var headerSection: some View {
        HStack(spacing: 14) {
            PrismOrbView(theme: theme, isActive: updater.state.isBusy, size: 42)

            VStack(alignment: .leading, spacing: 4) {
                Text(headerTitle)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                HStack(spacing: 8) {
                    if let candidate = updater.state.candidate {
                        Text("v\(updater.currentVersion) → v\(candidate.version)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.primaryColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(theme.primaryColor.opacity(0.14)))

                        if candidate.zipAsset.size > 0 {
                            Text(candidate.formattedSize)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("\(L10n.t(.updateCurrentVersion)) v\(updater.currentVersion)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()
        }
    }

    private var headerTitle: String {
        switch updater.state {
        case .available(let c), .downloading(let c, _, _, _), .verifying(let c), .installing(let c):
            return "\(L10n.t(.updateAvailableTitle)) v\(c.version)"
        case .checking:
            return L10n.t(.updateChecking)
        case .upToDate:
            return L10n.t(.updateUpToDate)
        case .failed:
            return L10n.t(.updateCardTitle)
        case .idle:
            return L10n.t(.updateCardTitle)
        }
    }

    // MARK: - 中间状态 / 更新日志区

    @ViewBuilder
    private var bodySection: some View {
        switch updater.state {
        case .checking:
            statusCard {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.t(.updateChecking))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }

        case .upToDate:
            statusCard {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.green)
                Text(L10n.t(.updateUpToDate))
                    .font(.system(size: 14, weight: .semibold))
                Text("Miro v\(updater.currentVersion)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

        case .available(let candidate):
            releaseNotesBox(candidate.releaseNotes)

        case .downloading(let candidate, let progress, let received, let total):
            VStack(alignment: .leading, spacing: 14) {
                releaseNotesBox(candidate.releaseNotes)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t(.updateDownloading))
                            .font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text("\(Int(progress * 100))% · \(formatBytes(received)) / \(formatBytes(total))")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress)
                        .tint(theme.primaryColor)
                }
            }

        case .verifying(let candidate):
            VStack(alignment: .leading, spacing: 14) {
                releaseNotesBox(candidate.releaseNotes)
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L10n.t(.updateVerifying))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

        case .installing(let candidate):
            VStack(alignment: .leading, spacing: 14) {
                releaseNotesBox(candidate.releaseNotes)
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L10n.t(.updateInstalling))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(theme.primaryColor)
                }
            }

        case .failed(let message, _):
            statusCard {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .idle:
            statusCard {
                Text("\(L10n.t(.updateCurrentVersion)) v\(updater.currentVersion)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func releaseNotesBox(_ notes: String) -> some View {
        let displayNotes = notes.isEmpty ? L10n.t(.updateNotesEmpty) : notes
        return ScrollView {
            Text(displayNotes)
                .font(.system(size: 12.5))
                .lineSpacing(4)
                .foregroundStyle(.primary.opacity(0.9))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlassSurfaceBox(cornerRadius: 14))
    }

    private func statusCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10) {
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
        .background(GlassSurfaceBox(cornerRadius: 14))
    }

    // MARK: - 底部操作栏

    @ViewBuilder
    private var footerSection: some View {
        HStack(spacing: 10) {
            switch updater.state {
            case .available(let candidate):
                Button(L10n.t(.updateSkipVersion)) {
                    updater.skipVersion(candidate.version)
                    onClose()
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle, compact: true))

                Spacer()

                Button(L10n.t(.updateLater), action: onClose)
                    .buttonStyle(LucidButtonStyle(variant: .subtle))

                Button(L10n.t(.updateInstallNow)) {
                    updater.startDownloadAndInstall(candidate)
                }
                .buttonStyle(LucidButtonStyle(variant: .accent(theme)))

            case .downloading:
                Spacer()
                Button(L10n.t(.updateCancel)) {
                    updater.cancelDownload()
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))

            case .verifying, .installing, .checking:
                Spacer()

            case .failed(_, let candidate):
                Button(L10n.t(.updateOpenInBrowser)) {
                    updater.openReleasePage(for: candidate)
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))

                Spacer()

                Button(L10n.t(.cancel), action: onClose)
                    .buttonStyle(LucidButtonStyle(variant: .subtle))

                Button(L10n.t(.updateRetry)) {
                    if let candidate {
                        updater.startDownloadAndInstall(candidate)
                    } else {
                        Task { await updater.checkForUpdates(userInitiated: true) }
                    }
                }
                .buttonStyle(LucidButtonStyle(variant: .accent(theme)))

            case .upToDate, .idle:
                Button(L10n.t(.updateOpenInBrowser)) {
                    updater.openReleasePage()
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))

                Spacer()

                Button(L10n.t(.updateCheckNow)) {
                    Task { await updater.checkForUpdates(userInitiated: true) }
                }
                .buttonStyle(LucidButtonStyle(variant: .subtle))

                Button(L10n.t(.tooltipClose), action: onClose)
                    .buttonStyle(LucidButtonStyle(variant: .accent(theme)))
            }
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(bytes, 0), countStyle: .file)
    }
}

// MARK: - 原生 Liquid Glass 更新窗口控制器

@MainActor
final class UpdateWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    func show() {
        if let window {
            if let glass = window.contentView as? NSGlassEffectView {
                Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)
            }
            bringToFront(window)
            return
        }

        let rect = NSRect(x: 0, y: 0, width: 472, height: 390)
        let window = NSWindow(
            contentRect: rect,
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
        window.delegate = self

        let glass = NSGlassEffectView(frame: window.contentView?.bounds ?? rect)
        glass.autoresizingMask = [.width, .height]
        glass.cornerRadius = 24
        Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)

        let rootView = UpdatePromptView(
            updater: .shared,
            settings: .shared,
            onClose: { [weak self] in self?.close() }
        )
        let host = NSHostingView(rootView: rootView)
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
                Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)
            }
            .store(in: &cancellables)

        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: RunLoop.main)
            .sink { [weak glass] _ in
                guard let glass else { return }
                Self.applyGlassAppearance(to: glass, style: AppSettings.shared.glassAppearance, colorMode: AppSettings.shared.colorMode)
            }
            .store(in: &cancellables)

        self.window = window
        bringToFront(window)
    }

    func close() {
        window?.close()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        switch UpdateManager.shared.state {
        case .verifying, .installing:
            return false
        default:
            return true
        }
    }

    func windowWillClose(_ notification: Notification) {
        if case .downloading = UpdateManager.shared.state {
            UpdateManager.shared.cancelDownload()
        }
    }

    private func bringToFront(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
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
