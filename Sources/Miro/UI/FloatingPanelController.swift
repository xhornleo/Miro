import AppKit
import SwiftUI

final class LiquidGlassPanel: NSPanel {
    var onEscapeKey: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscapeKey?()
    }
}

/// 面板交互状态对象：直接注入 TranslatorPopoverView，避免 AnyView 全树重建
@MainActor
final class PanelUIState: ObservableObject {
    @Published var isPinned: Bool = false {
        didSet { onPinnedChange?(isPinned) }
    }
    @Published var focusToken: Int = 0
    @Published var forceEditSourceToken: Int = 0

    var onPinnedChange: ((Bool) -> Void)?
}

@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    let viewModel: TranslationViewModel
    let settings: AppSettings

    private let panelState = PanelUIState()
    private var panel: LiquidGlassPanel?
    private var hostingView: NSHostingView<TranslatorPopoverView>?
    nonisolated(unsafe) private var globalClickMonitor: Any?
    private var visibilityGeneration: UInt64 = 0
    private var isHiding: Bool = false
    private var previouslyActiveAppPID: pid_t?

    private let panelWidth: CGFloat = 532
    private let horizontalShadowInset: CGFloat = 42
    private let verticalShadowInset: CGFloat = 36

    var onOpenSettings: (() -> Void)?

    init(viewModel: TranslationViewModel, settings: AppSettings? = nil) {
        self.viewModel = viewModel
        self.settings = settings ?? AppSettings.shared
        super.init()
        panelState.onPinnedChange = { [weak self] pinned in
            guard let self else { return }
            if pinned {
                self.removeOutsideClickMonitor()
            } else if self.isVisible {
                self.installOutsideClickMonitor()
            }
        }
    }

    deinit {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    var isVisible: Bool {
        panel?.isVisible == true && !isHiding
    }

    private var hasExpandedStageContent: Bool {
        !viewModel.translatedText.isEmpty
            || viewModel.errorMessage != nil
            || viewModel.isTranslating
            || !viewModel.dictionaryEntries.isEmpty
    }

    func showNearCursorAndTranslate(text: String, showAccessibilityHint: Bool = false) {
        ensurePanel()
        viewModel.accessibilityHintVisible = showAccessibilityHint
        viewModel.translate(text: text)
        positionPanel(preferNearCursor: settings.panelPositionMode == .nearCursor)
        presentPanel(focusInput: false, expandSourceForEditing: false)
    }

    /// 快捷键唤出或隐藏面板；唤出时始终自动聚焦到输入框（方便直接盲打）
    func toggleQuickLookup() {
        if let panel, panel.isVisible && !isHiding {
            hide(restorePreviousApp: true)
            return
        }
        ensurePanel()
        viewModel.accessibilityHintVisible = false
        positionPanel(preferNearCursor: false)
        presentPanel(focusInput: true, expandSourceForEditing: hasExpandedStageContent)
    }

    func showQuickLookupWithText(_ text: String, focusInput: Bool = true, showAccessibilityHint: Bool = false) {
        ensurePanel()
        viewModel.accessibilityHintVisible = showAccessibilityHint
        if !text.isEmpty {
            viewModel.translate(text: text)
        }
        positionPanel(preferNearCursor: false)
        presentPanel(focusInput: focusInput, expandSourceForEditing: false)
    }

    func restoreAfterSettings() {
        let wasNil = (panel == nil)
        ensurePanel()
        if wasNil {
            positionPanel(preferNearCursor: false)
        }
        viewModel.accessibilityHintVisible = false
        presentPanel(focusInput: !hasExpandedStageContent, expandSourceForEditing: false)
    }

    func hide(restorePreviousApp: Bool = false) {
        removeOutsideClickMonitor()
        guard let panel, panel.isVisible, !isHiding else { return }
        isHiding = true
        visibilityGeneration &+= 1
        let expectedGen = visibilityGeneration

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self, weak panel] in
            Task { @MainActor in
                guard let self, self.visibilityGeneration == expectedGen else { return }
                self.isHiding = false
                panel?.orderOut(nil)
                panel?.alphaValue = 1
                if restorePreviousApp {
                    self.restorePreviousAppFocusIfNeeded()
                }
            }
        }
    }

    /// 通过 Esc / 关闭按钮 / 快捷键收起浮窗后，主动把系统焦点归还给先前活跃应用，
    /// 避免 `.accessory` 应用收起最后窗口后仍滞留 `NSApp.isActive == true` 导致下一次外部窗口双击失效
    private func restorePreviousAppFocusIfNeeded() {
        let prevPID = previouslyActiveAppPID
        previouslyActiveAppPID = nil

        guard NSApp.isActive else { return }
        // 仅检查用户可见且可获焦的真实窗口（设置窗、更新窗等），排除 NSStatusBarWindow 与无焦点浮标面板
        let hasOtherVisibleWindow = NSApp.windows.contains { window in
            window.isVisible
                && window !== panel
                && window.canBecomeKey
                && window.level.rawValue < NSWindow.Level.statusBar.rawValue
        }
        guard !hasOtherVisibleWindow else { return }

        if let prevPID,
           prevPID != ProcessInfo.processInfo.processIdentifier,
           let prev = NSRunningApplication(processIdentifier: prevPID),
           !prev.isTerminated {
            prev.activate(options: [])
        } else {
            NSApp.hide(nil)
        }
    }

    // MARK: - Transparent Multi-Island Stage Panel

    private func ensurePanel() {
        guard panel == nil else { return }

        let panel = LiquidGlassPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 110),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.delegate = self
        panel.onEscapeKey = { [weak self] in self?.hide(restorePreviousApp: true) }

        let rootView = TranslatorPopoverView(
            viewModel: viewModel,
            settings: settings,
            panelState: panelState,
            onOpenSettings: { [weak self] in self?.onOpenSettings?() },
            onClose: { [weak self] in self?.hide(restorePreviousApp: true) },
            onContentHeightChange: { [weak self] in self?.resizePanelKeepingTopEdge(toHeight: $0) }
        )

        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(x: 0, y: 0, width: panelWidth, height: 110)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        panel.contentView = host
        self.panel = panel
        self.hostingView = host
    }

    private func resizePanelKeepingTopEdge(toHeight rawHeight: CGFloat) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel else { return }
            let visible = (panel.screen ?? NSScreen.main)?.visibleFrame
            let maxHeight: CGFloat = visible.map { min(max($0.height - 24, 660), 780) } ?? 780
            let targetHeight = min(max(ceil(rawHeight), 130), maxHeight)

            let currentFrame = panel.frame
            guard abs(currentFrame.height - targetHeight) > 1 else { return }

            var nextFrame = currentFrame
            nextFrame.size.width = self.panelWidth
            nextFrame.origin.y = currentFrame.maxY - targetHeight
            nextFrame.size.height = targetHeight

            if let visible {
                let minAllowedY = visible.minY - self.verticalShadowInset + 10
                let maxAllowedTopY = visible.maxY + self.verticalShadowInset - 10
                if nextFrame.minY < minAllowedY {
                    nextFrame.origin.y = minAllowedY
                }
                if nextFrame.maxY > maxAllowedTopY {
                    nextFrame.origin.y = maxAllowedTopY - nextFrame.size.height
                }
                if nextFrame.minY < minAllowedY {
                    nextFrame.origin.y = minAllowedY
                }
            }

            if panel.isVisible {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.12
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().setFrame(nextFrame, display: true)
                }
            } else {
                panel.setFrame(nextFrame, display: true, animate: false)
            }
        }
    }

    private func presentPanel(focusInput: Bool, expandSourceForEditing: Bool) {
        guard let panel else { return }
        let wasActivelyVisible = panel.isVisible && !isHiding
        isHiding = false
        visibilityGeneration &+= 1
        let expectedGen = visibilityGeneration

        if !panel.isVisible { panel.alphaValue = 0 }

        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previouslyActiveAppPID = front.processIdentifier
        }

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        if focusInput {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.visibilityGeneration == expectedGen else { return }
                if expandSourceForEditing {
                    self.panelState.forceEditSourceToken += 1
                } else {
                    self.panelState.focusToken += 1
                }
            }
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = wasActivelyVisible ? 0.08 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        if !panelState.isPinned {
            installOutsideClickMonitor()
        }
    }

    private func positionPanel(preferNearCursor: Bool) {
        guard let panel else { return }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }

        let width = panelWidth
        let height = max(panel.frame.size.height, 140)

        var origin: NSPoint = preferNearCursor
            ? NSPoint(x: mouse.x - width * 0.28, y: mouse.y - height + verticalShadowInset - 12)
            : NSPoint(x: visible.midX - width / 2, y: visible.maxY - visible.height * 0.24 - height / 2)

        origin.x = min(max(origin.x, visible.minX - horizontalShadowInset + 10), visible.maxX - width + horizontalShadowInset - 10)
        origin.y = min(max(origin.y, visible.minY - verticalShadowInset + 10), visible.maxY - height + verticalShadowInset - 10)
        panel.setFrameOrigin(origin)
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.panelState.isPinned, let panel = self.panel, panel.isVisible else { return }
                if !panel.frame.contains(NSEvent.mouseLocation) {
                    self.hide()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !panelState.isPinned else { return }
        let gen = visibilityGeneration
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard let self,
                  self.visibilityGeneration == gen,
                  !self.isHiding,
                  !self.panelState.isPinned,
                  let panel = self.panel,
                  panel.isVisible else { return }
            if !NSApp.isActive {
                self.hide()
            }
        }
    }
}
