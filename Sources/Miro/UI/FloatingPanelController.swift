import AppKit
import Combine
import SwiftUI

final class LiquidGlassPanel: NSPanel {
    var onEscapeKey: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscapeKey?()
    }
}

@MainActor
final class FloatingPanelController: NSObject, NSWindowDelegate {
    let viewModel: TranslationViewModel
    let settings: AppSettings

    private var panel: LiquidGlassPanel?
    private var hostingView: NSHostingView<AnyView>?
    private var globalClickMonitor: Any?
    private var visibilityGeneration: UInt64 = 0

    private let panelWidth: CGFloat = 532
    private let horizontalShadowInset: CGFloat = 42
    private let verticalShadowInset: CGFloat = 36

    private var isPinned: Bool = false {
        didSet { updateRootView() }
    }
    private var focusToken: Int = 0 {
        didSet { updateRootView() }
    }
    private var forceEditSourceToken: Int = 0 {
        didSet { updateRootView() }
    }

    var onOpenSettings: (() -> Void)?

    init(viewModel: TranslationViewModel, settings: AppSettings? = nil) {
        self.viewModel = viewModel
        self.settings = settings ?? AppSettings.shared
        super.init()
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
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
        if let panel, panel.isVisible {
            hide()
            return
        }
        ensurePanel()
        viewModel.accessibilityHintVisible = false
        positionPanel(preferNearCursor: false)
        let hasExistingResult = !viewModel.translatedText.isEmpty || viewModel.errorMessage != nil
        presentPanel(focusInput: true, expandSourceForEditing: hasExistingResult)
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

    func hide() {
        removeOutsideClickMonitor()
        guard let panel, panel.isVisible else { return }
        visibilityGeneration &+= 1
        let expectedGen = visibilityGeneration

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self, weak panel] in
            Task { @MainActor in
                guard let self, self.visibilityGeneration == expectedGen else { return }
                panel?.orderOut(nil)
                panel?.alphaValue = 1
            }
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
        panel.onEscapeKey = { [weak self] in
            self?.hide()
        }

        let host = NSHostingView(rootView: makeRootView())
        host.frame = NSRect(x: 0, y: 0, width: panelWidth, height: 110)
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        panel.contentView = host

        self.panel = panel
        self.hostingView = host
    }

    private func makeRootView() -> AnyView {
        let pinnedBinding = Binding<Bool>(
            get: { [weak self] in self?.isPinned ?? false },
            set: { [weak self] newValue in
                self?.isPinned = newValue
                if newValue {
                    self?.removeOutsideClickMonitor()
                } else if self?.isVisible == true {
                    self?.installOutsideClickMonitor()
                }
            }
        )

        let focusBinding = Binding<Int>(
            get: { [weak self] in self?.focusToken ?? 0 },
            set: { [weak self] newValue in self?.focusToken = newValue }
        )

        let editBinding = Binding<Int>(
            get: { [weak self] in self?.forceEditSourceToken ?? 0 },
            set: { [weak self] newValue in self?.forceEditSourceToken = newValue }
        )

        return AnyView(
            TranslatorPopoverView(
                viewModel: viewModel,
                settings: settings,
                isPinned: pinnedBinding,
                focusToken: focusBinding,
                forceEditSourceToken: editBinding,
                onOpenSettings: { [weak self] in
                    self?.onOpenSettings?()
                },
                onClose: { [weak self] in
                    self?.hide()
                },
                onContentHeightChange: { [weak self] newHeight in
                    self?.resizePanelKeepingTopEdge(toHeight: newHeight)
                }
            )
        )
    }

    private func updateRootView() {
        hostingView?.rootView = makeRootView()
    }

    private func resizePanelKeepingTopEdge(toHeight rawHeight: CGFloat) {
        let targetHeight = min(max(ceil(rawHeight), 130), 660)
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel else { return }
            let currentFrame = panel.frame
            guard abs(currentFrame.height - targetHeight) > 1 else { return }

            var nextFrame = currentFrame
            nextFrame.size.width = self.panelWidth
            nextFrame.origin.y = currentFrame.maxY - targetHeight
            nextFrame.size.height = targetHeight

            if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame {
                let padding: CGFloat = 10
                if nextFrame.minY < visible.minY + padding {
                    nextFrame.origin.y = visible.minY + padding
                }
            }

            panel.setFrame(nextFrame, display: true, animate: panel.isVisible)
        }
    }

    private func presentPanel(focusInput: Bool, expandSourceForEditing: Bool) {
        guard let panel else { return }
        visibilityGeneration &+= 1

        let wasVisible = panel.isVisible
        if !wasVisible {
            panel.alphaValue = 0
        }

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        if focusInput {
            if expandSourceForEditing {
                forceEditSourceToken += 1
            } else {
                focusToken += 1
            }
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = wasVisible ? 0.08 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        if !isPinned {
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

        var origin: NSPoint
        if preferNearCursor {
            let x = mouse.x - width * 0.28
            let y = mouse.y - height + verticalShadowInset - 12
            origin = NSPoint(x: x, y: y)
        } else {
            let x = visible.midX - width / 2
            let y = visible.maxY - visible.height * 0.24 - height / 2
            origin = NSPoint(x: x, y: y)
        }

        let minX = visible.minX - horizontalShadowInset + 10
        let maxX = visible.maxX - width + horizontalShadowInset - 10
        let minY = visible.minY - verticalShadowInset + 10
        let maxY = visible.maxY - height + verticalShadowInset - 10
        origin.x = min(max(origin.x, minX), maxX)
        origin.y = min(max(origin.y, minY), maxY)

        panel.setFrameOrigin(origin)
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isPinned, let panel = self.panel, panel.isVisible else { return }
                let mouse = NSEvent.mouseLocation
                if !panel.frame.contains(mouse) {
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
        if !isPinned {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(120))
                guard let self, !self.isPinned, let panel = self.panel, panel.isVisible else { return }
                if !NSApp.isActive {
                    self.hide()
                }
            }
        }
    }
}
