import AppKit
import ApplicationServices
import SwiftUI

/// 原生 activeAlways 追踪视图：即使 App 处于非激活状态，鼠标滑入光珠也能 100% 实时收到 mouseEntered/mouseExited 与单击
final class HoverTrackingView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    var onClicked: (() -> Void)?

    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        // 只追踪中央 38x38 的实际光珠热区，忽略外围透明投影留白
        let hitSize: CGFloat = 38
        let hitRect = NSRect(
            x: (bounds.width - hitSize) / 2,
            y: (bounds.height - hitSize) / 2,
            width: hitSize,
            height: hitSize
        )
        let area = NSTrackingArea(
            rect: hitRect,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }

    override func mouseDown(with event: NSEvent) {
        onClicked?()
    }
}

/// 划词后在鼠标旁浮现的微型液态棱镜触发光珠：严格校验确实存在选中文本后才出现，杜绝滑条、滚动条、目录、按钮等一切误触
@MainActor
final class SelectionOrbController {
    private let settings: AppSettings
    private let selectionManager: SelectionCaptureManager
    private let onTriggerWithText: (String) -> Void

    private var orbPanel: NSPanel?
    private var trackingView: HoverTrackingView?
    private var hostingView: NSHostingView<SelectionTriggerOrbView>?

    private var mouseDownMonitor: Any?
    private var mouseUpMonitor: Any?
    private var mouseMoveMonitor: Any?
    private var dismissEventMonitor: Any?

    private var mouseDownLocation: NSPoint?
    private var mouseDownTime: Date = .distantPast
    private var orbCenterLocation: NSPoint = .zero
    private var cachedSelectedText: String?
    private var verifyTask: Task<Void, Never>?
    private var autoDismissTask: Task<Void, Never>?
    private var hoverTriggerTask: Task<Void, Never>?
    private var isHovered: Bool = false

    private let panelSize: CGFloat = 68

    private static let ignoredBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.systempreferences",
        "com.apple.SystemSettings",
        "com.apple.loginwindow",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui"
    ]

    /// 命中这些非文本控件角色时立刻否决，绝不触发探测或浮标（滑条、滑块指示器、滚动条、按钮、目录行等）
    private static let nonTextAXRoles: Set<String> = [
        "AXButton",
        "AXCheckBox",
        "AXRadioButton",
        "AXPopUpButton",
        "AXMenuButton",
        "AXMenuItem",
        "AXMenu",
        "AXToolbar",
        "AXTabGroup",
        "AXTabButton",
        "AXImage",
        "AXIcon",
        "AXRow",
        "AXCell",
        "AXOutline",
        "AXList",
        "AXBrowser",
        "AXSlider",
        "AXValueIndicator",
        "AXIncrementor",
        "AXScrollBar",
        "AXSplitGroup",
        "AXSplitter",
        "AXWindow",
        "AXTitleBar",
        "AXGrowArea",
        "AXDisclosureTriangle"
    ]

    /// 允许在 AX 无法直读选区时执行无痕复制验真的阅读/浏览器/文档应用列表
    private static let silentProbeAllowlist: [String] = [
        "com.google.Chrome",
        "com.apple.Safari",
        "company.thebrowser.Browser",
        "app.zen-browser",
        "com.kagi.kagimacOS",
        "com.microsoft.edgemac",
        "org.mozilla.firefox",
        "com.brave.Browser",
        "com.operasoftware.Opera",
        "com.vivaldi.Vivaldi",
        "com.electron",
        "com.microsoft.VSCode",
        "com.todesktop",
        "com.jetbrains",
        "md.obsidian",
        "notion.id",
        "com.larksuite",
        "com.bytedance.feishu",
        "com.tinyspeck.slackmacgap",
        "com.hnc.Discord",
        "ru.keepcoder.Telegram",
        "com.apple.Preview",
        "com.apple.Notes",
        "com.tencent.xinWeChat"
    ]

    init(
        settings: AppSettings? = nil,
        selectionManager: SelectionCaptureManager,
        onTriggerWithText: @escaping (String) -> Void
    ) {
        self.settings = settings ?? AppSettings.shared
        self.selectionManager = selectionManager
        self.onTriggerWithText = onTriggerWithText
        installMonitors()
    }

    deinit {
        if let m = mouseDownMonitor { NSEvent.removeMonitor(m) }
        if let m = mouseUpMonitor { NSEvent.removeMonitor(m) }
        if let m = mouseMoveMonitor { NSEvent.removeMonitor(m) }
        if let m = dismissEventMonitor { NSEvent.removeMonitor(m) }
    }

    func hide() {
        verifyTask?.cancel()
        autoDismissTask?.cancel()
        hoverTriggerTask?.cancel()
        isHovered = false
        cachedSelectedText = nil
        guard let panel = orbPanel, panel.isVisible else { return }
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    // MARK: - Global Selection Gesture Detection

    private func installMonitors() {
        mouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let loc = NSEvent.mouseLocation
                if let panel = self.orbPanel, panel.isVisible, !panel.frame.contains(loc) {
                    self.hide()
                }
                self.verifyTask?.cancel()
                self.mouseDownLocation = loc
                self.mouseDownTime = Date()
            }
        }

        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalMouseUp(event: event)
            }
        }

        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleGlobalMouseMoved()
            }
        }

        dismissEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .scrollWheel, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        }
    }

    private func handleGlobalMouseUp(event: NSEvent) {
        guard settings.selectionOrbEnabled else { return }
        guard !NSApp.isActive else { return }

        let blockingMods = event.modifierFlags.intersection([.command, .option, .control])
        if !blockingMods.isEmpty {
            mouseDownLocation = nil
            return
        }

        if let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           Self.ignoredBundleIDs.contains(frontBundle) {
            mouseDownLocation = nil
            return
        }

        let upLoc = NSEvent.mouseLocation
        let downLoc = mouseDownLocation
        mouseDownLocation = nil

        let isDoubleClickWord = event.clickCount == 2
        var isDragSelection = false

        if let downLoc {
            let distance = hypot(upLoc.x - downLoc.x, upLoc.y - downLoc.y)
            let duration = Date().timeIntervalSince(mouseDownTime)
            if distance >= 12 && duration >= 0.06 && duration <= 5.0 {
                isDragSelection = true
            }
        }

        guard isDoubleClickWord || isDragSelection else { return }

        if let screen = NSScreen.screens.first(where: { NSMouseInRect(upLoc, $0.frame, false) }) {
            if upLoc.y > screen.visibleFrame.maxY - 8 {
                return
            }
        }

        // 先快速排查起点与终点是否落在滑条、滚动条、按钮等非文本控件上
        if let downLoc, isHitPointNonTextControl(at: downLoc) {
            return
        }
        if isHitPointNonTextControl(at: upLoc) {
            return
        }

        let frontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let allowSilentCopy = Self.silentProbeAllowlist.contains {
            frontBundleID.localizedCaseInsensitiveContains($0)
        }

        // 严格验真：必须实打实拿到非空选中文本，才允许弹出浮标！
        verifyTask?.cancel()
        verifyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // 给目标应用一点极短时间完成双击/拖选高亮提交
            try? await Task.sleep(for: .milliseconds(35))
            guard !Task.isCancelled, !NSApp.isActive else { return }

            guard let verifiedText = await self.selectionManager.verifyRealSelectedText(
                at: upLoc,
                allowSilentCopyProbe: allowSilentCopy
            ), !verifiedText.isEmpty else {
                return
            }

            guard !Task.isCancelled, !NSApp.isActive else { return }
            self.cachedSelectedText = verifiedText
            self.showOrb(near: upLoc)
        }
    }

    private func isHitPointNonTextControl(at cocoaPoint: NSPoint) -> Bool {
        guard SelectionCaptureManager.hasAccessibilityPermission(prompt: false),
              let mainScreenHeight = NSScreen.screens.first?.frame.height else {
            return false
        }

        let systemWide = AXUIElementCreateSystemWide()
        let quartzPoint = CGPoint(x: cocoaPoint.x, y: mainScreenHeight - cocoaPoint.y)
        var hitRef: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(quartzPoint.x), Float(quartzPoint.y), &hitRef) == .success,
              let hitElement = hitRef else {
            return false
        }

        // 检查落点元素及直接父级角色，拦截嵌套在滑条里的 thumb/knob 子元素
        var current: AXUIElement? = hitElement
        for _ in 0..<3 {
            guard let el = current else { break }
            var roleRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &roleRef) == .success,
               let role = roleRef as? String,
               Self.nonTextAXRoles.contains(role) {
                return true
            }
            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parentRef) == .success,
                  let parentRef else {
                break
            }
            current = (parentRef as! AXUIElement)
        }

        return false
    }

    private func handleGlobalMouseMoved() {
        guard let panel = orbPanel, panel.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let dist = hypot(mouse.x - orbCenterLocation.x, mouse.y - orbCenterLocation.y)

        if !isHovered && dist > 180 {
            hide()
        }
    }

    private func handleHoverStateChanged(_ hovered: Bool) {
        guard let panel = orbPanel, panel.isVisible else { return }
        isHovered = hovered
        updateOrbView()

        if hovered {
            autoDismissTask?.cancel()
            if settings.selectionOrbHoverTrigger {
                scheduleHoverFire()
            }
        } else {
            hoverTriggerTask?.cancel()
            scheduleAutoDismiss(seconds: 2.5)
        }
    }

    private func scheduleHoverFire() {
        hoverTriggerTask?.cancel()
        hoverTriggerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self, self.isHovered else { return }
            self.triggerNow()
        }
    }

    private func scheduleAutoDismiss(seconds: Double) {
        autoDismissTask?.cancel()
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            if self?.isHovered == false {
                self?.hide()
            }
        }
    }

    private func triggerNow() {
        let text = cachedSelectedText
        hide()
        if let text, !text.isEmpty {
            onTriggerWithText(text)
        }
    }

    // MARK: - Orb Panel Presentation

    private func showOrb(near mouse: NSPoint) {
        ensureOrbPanel()
        guard let panel = orbPanel else { return }

        isHovered = false
        updateOrbView()

        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var origin = NSPoint(
            x: mouse.x + 12 - (panelSize - 32) / 2,
            y: mouse.y + 8 - (panelSize - 32) / 2
        )
        origin.x = min(max(origin.x, visible.minX + 6), visible.maxX - panelSize - 6)
        origin.y = min(max(origin.y, visible.minY + 6), visible.maxY - panelSize - 6)

        panel.setFrameOrigin(origin)
        orbCenterLocation = NSPoint(x: origin.x + panelSize / 2, y: origin.y + panelSize / 2)

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        scheduleAutoDismiss(seconds: 4.2)
    }

    private func ensureOrbPanel() {
        guard orbPanel == nil else { return }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelSize, height: panelSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let tracker = HoverTrackingView(frame: NSRect(x: 0, y: 0, width: panelSize, height: panelSize))
        tracker.autoresizingMask = [.width, .height]
        tracker.onHoverChanged = { [weak self] hovered in
            Task { @MainActor [weak self] in
                self?.handleHoverStateChanged(hovered)
            }
        }
        tracker.onClicked = { [weak self] in
            Task { @MainActor [weak self] in
                self?.triggerNow()
            }
        }

        let host = NSHostingView(rootView: makeOrbView())
        host.frame = tracker.bounds
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        tracker.addSubview(host)
        panel.contentView = tracker

        self.orbPanel = panel
        self.trackingView = tracker
        self.hostingView = host
    }

    private func makeOrbView() -> SelectionTriggerOrbView {
        SelectionTriggerOrbView(
            settings: settings,
            isHovered: isHovered
        )
    }

    private func updateOrbView() {
        hostingView?.rootView = makeOrbView()
    }
}

private struct SelectionTriggerOrbView: View {
    @ObservedObject var settings: AppSettings
    let isHovered: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let baseGlass: Glass = colorScheme == .light
            ? (settings.glassAppearance == .regular ? .regular.tint(Color.white.opacity(0.68)) : .clear.tint(Color.white.opacity(0.38)))
            : settings.glassAppearance.swiftUIGlass

        return ZStack {
            if isHovered {
                Circle()
                    .fill(settings.prismTheme.primaryColor.opacity(0.32))
                    .frame(width: 36, height: 36)
                    .blur(radius: 4)
            }

            MiroLensMark(
                primaryColor: settings.prismTheme.primaryColor,
                secondaryColor: settings.prismTheme.secondaryColor,
                size: 16
            )
            .frame(width: 32, height: 32)
            .glassEffect(
                isHovered
                    ? baseGlass.tint(settings.prismTheme.primaryColor.opacity(0.24))
                    : baseGlass,
                in: .circle
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(isHovered ? 0.55 : 0.28)
                            : Color.white.opacity(isHovered ? 0.85 : 0.65),
                        lineWidth: 0.75
                    )
            )
            .scaleEffect(isHovered ? 1.14 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.72), value: isHovered)
        }
        .frame(width: 68, height: 68)
        .allowsHitTesting(false)
    }
}
