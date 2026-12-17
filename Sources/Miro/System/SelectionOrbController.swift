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
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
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

/// 划词后在鼠标旁浮现的微型液态棱镜触发光珠：仅在真正选中文本时出现，彻底过滤 Finder 双击目录、桌面拖框与普通控件点击
@MainActor
final class SelectionOrbController {
    private let settings: AppSettings
    private let onTriggerCapture: () -> Void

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
    private var autoDismissTask: Task<Void, Never>?
    private var hoverTriggerTask: Task<Void, Never>?
    private var isHovered: Bool = false

    private let panelSize: CGFloat = 46

    /// 不需要划词浮标的系统/文件管理类应用
    private static let ignoredBundleIDs: Set<String> = [
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.systempreferences",
        "com.apple.SystemSettings",
        "com.apple.loginwindow",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui"
    ]

    /// 命中这些非文本控件角色时绝不弹出浮标（例如按钮、图标、目录行、侧边栏、滚动条、窗口框架）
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
        "AXScrollBar",
        "AXSplitGroup",
        "AXSplitter",
        "AXWindow",
        "AXTitleBar",
        "AXGrowArea",
        "AXDisclosureTriangle"
    ]

    init(settings: AppSettings? = nil, onTriggerCapture: @escaping () -> Void) {
        self.settings = settings ?? AppSettings.shared
        self.onTriggerCapture = onTriggerCapture
        installMonitors()
    }

    deinit {
        if let m = mouseDownMonitor { NSEvent.removeMonitor(m) }
        if let m = mouseUpMonitor { NSEvent.removeMonitor(m) }
        if let m = mouseMoveMonitor { NSEvent.removeMonitor(m) }
        if let m = dismissEventMonitor { NSEvent.removeMonitor(m) }
    }

    func hide() {
        autoDismissTask?.cancel()
        hoverTriggerTask?.cancel()
        isHovered = false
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

        // 按住 Command / Option / Control 修饰键的操作（例如多选、画布缩放、跳定义）不触发划词浮标
        let blockingMods = event.modifierFlags.intersection([.command, .option, .control])
        if !blockingMods.isEmpty {
            mouseDownLocation = nil
            return
        }

        // 1. 过滤 Finder、Dock、系统设置等非阅读场景，杜绝双击打开目录或桌面框选误弹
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

        // 2. 使用 Accessibility 核验鼠标落点元素与选中状态，过滤目录行/图标/按钮/空白区域双击与拖动
        guard shouldShowOrbForCurrentSelection(at: upLoc, isDoubleClick: isDoubleClickWord) else {
            return
        }

        showOrb(near: upLoc)
    }

    /// 检查当前光标落点与焦点元素是否真的是文本选区，彻底杜绝非文本场景误弹
    private func shouldShowOrbForCurrentSelection(at cocoaPoint: NSPoint, isDoubleClick: Bool) -> Bool {
        guard SelectionCaptureManager.hasAccessibilityPermission(prompt: false) else {
            return false
        }

        let systemWide = AXUIElementCreateSystemWide()

        // 情况 A：直接读到了焦点元素的真实选中文本 -> 100% 是有效划词
        if let selected = readSelectedText(from: systemWide), !selected.isEmpty {
            return true
        }

        // 情况 B：检查鼠标落点正下方的 UI 元素角色（将 Cocoa 左下坐标系转为 Quartz 左上坐标系）
        if let mainScreenHeight = NSScreen.screens.first?.frame.height {
            let quartzPoint = CGPoint(x: cocoaPoint.x, y: mainScreenHeight - cocoaPoint.y)
            var hitRef: AXUIElement?
            if AXUIElementCopyElementAtPosition(systemWide, Float(quartzPoint.x), Float(quartzPoint.y), &hitRef) == .success,
               let hitElement = hitRef {
                if let role = readStringAttribute(hitElement, attribute: kAXRoleAttribute as CFString) {
                    if Self.nonTextAXRoles.contains(role) {
                        return false
                    }
                    // 对双击动作要求更严格：必须落在文本/网页区域（防止在普通画布或文件列表空白处双击误弹）
                    if isDoubleClick {
                        let textLikeRoles: Set<String> = [
                            "AXStaticText", "AXTextArea", "AXTextField", "AXWebArea", "AXLink", "AXHeading", "AXGroup"
                        ]
                        if !textLikeRoles.contains(role) {
                            return false
                        }
                    }
                }

                // 若落点元素本身支持 kAXSelectedTextAttribute 但内容为空，说明并未真正选中任何文字
                var selectedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(hitElement, kAXSelectedTextAttribute as CFString, &selectedRef) == .success {
                    let sel = (selectedRef as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    return !sel.isEmpty
                }
            }
        }

        // 情况 C：Chrome / Electron 等网页引擎不暴露逐节点 kAXSelectedTextAttribute 时，检查焦点元素角色
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
           let focused = focusedRef {
            let focusedEl = focused as! AXUIElement
            if let role = readStringAttribute(focusedEl, attribute: kAXRoleAttribute as CFString),
               Self.nonTextAXRoles.contains(role) {
                return false
            }
        }

        // 仅允许浏览器/文档阅读器/常见文本应用走无 AXSelectedText 兜底
        guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else {
            return false
        }
        let webAndEditorAllowlist = [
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
            "dev.warp.Warp-Stable",
            "com.mitchellh.ghostty",
            "com.googlecode.iterm2",
            "com.apple.Terminal",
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
        return webAndEditorAllowlist.contains(where: { bundleID.localizedCaseInsensitiveContains($0) })
    }

    private func readSelectedText(from systemWide: AXUIElement) -> String? {
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef else {
            return nil
        }
        let element = focusedRef as! AXUIElement
        var selectedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selectedRef) == .success,
              let text = selectedRef as? String else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func readStringAttribute(_ element: AXUIElement, attribute: CFString) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else { return nil }
        return ref as? String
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
            try? await Task.sleep(for: .milliseconds(95))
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
        hide()
        onTriggerCapture()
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
            x: mouse.x + 12,
            y: mouse.y + 8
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
        ZStack {
            if isHovered {
                Circle()
                    .fill(settings.prismTheme.primaryColor.opacity(0.32))
                    .frame(width: 36, height: 36)
                    .blur(radius: 4)
            }

            let baseGlass: Glass = colorScheme == .light
                ? (settings.glassAppearance == .regular ? .regular.tint(Color.white.opacity(0.62)) : .clear.tint(Color.white.opacity(0.34)))
                : settings.glassAppearance.swiftUIGlass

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
                            ? Color.white.opacity(isHovered ? 0.55 : 0.26)
                            : Color.black.opacity(isHovered ? 0.16 : 0.10),
                        lineWidth: 0.75
                    )
            )
            .scaleEffect(isHovered ? 1.14 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.72), value: isHovered)
        }
        .frame(width: 46, height: 46)
        .allowsHitTesting(false)
    }
}
