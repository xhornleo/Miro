import AppKit
import ApplicationServices
import Carbon
import Combine
import SwiftUI

/// 原生 activeAlways 追踪视图：即使 App 处于非激活状态，鼠标滑入光珠也能实时收到 mouseEntered/mouseExited 与单击
final class HoverTrackingView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    var onClicked: (() -> Void)?

    private static let hitSize: CGFloat = 38
    private var trackingArea: NSTrackingArea?

    private var orbHitRect: NSRect {
        NSRect(
            x: (bounds.width - Self.hitSize) / 2,
            y: (bounds.height - Self.hitSize) / 2,
            width: Self.hitSize,
            height: Self.hitSize
        )
    }

    private func isPointInsideOrb(_ point: NSPoint) -> Bool {
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        return hypot(point.x - center.x, point.y - center.y) <= Self.hitSize / 2
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        // 只追踪中央 38x38 的实际光珠热区，忽略外围透明投影留白
        let area = NSTrackingArea(rect: orbHitRect, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        return isPointInsideOrb(localPoint) ? super.hitTest(point) : nil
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
        let localPoint = convert(event.locationInWindow, from: nil)
        guard isPointInsideOrb(localPoint) else { return }
        onClicked?()
    }
}

@MainActor
private final class OrbHoverState: ObservableObject {
    @Published var isHovered = false
}

enum SelectionGestureKind: Sendable, Equatable {
    case multiClick
    case drag
    case shiftRangeClick
}

enum SelectionGestureEvaluator {
    /// 识别可能产生文本选区的鼠标释放手势：
    /// 1. 双击 / 三击选词选段；2. 拖拽划选（>=6pt，最长 30s）；3. Shift+单击扩展选区
    static func classifyMouseUp(
        clickCount: Int,
        dragDistance: CGFloat?,
        duration: TimeInterval,
        hasDisallowedModifiers: Bool,
        hasShiftModifier: Bool
    ) -> SelectionGestureKind? {
        guard !hasDisallowedModifiers else { return nil }
        if clickCount >= 2 { return .multiClick }
        if let dragDistance, dragDistance >= 6, duration >= 0, duration <= 30.0 {
            return .drag
        }
        if hasShiftModifier && clickCount == 1 {
            return .shiftRangeClick
        }
        return nil
    }

    /// 为双击（clickCount == 2）预留三击连击窗口，避免双击后立刻弹窗或发模拟 Cmd+C 打断连续三击选中整句/整条 URL；
    /// 拖拽、Shift 扩展选区以及已完成三击（clickCount >= 3）仍保持即时响应。
    static func verificationDelayMilliseconds(
        for gesture: SelectionGestureKind,
        clickCount: Int,
        doubleClickInterval: TimeInterval
    ) -> Int {
        switch gesture {
        case .drag, .shiftRangeClick:
            return 25
        case .multiClick:
            if clickCount == 2 {
                let clamped = min(max(doubleClickInterval * 0.68, 0.26), 0.38)
                return Int((clamped * 1000).rounded())
            }
            return 35
        }
    }

    /// 过滤触控板轻触惯性微滚，避免抬手瞬间的 1~3px 抖动误杀刚发起的划词验真
    static func shouldDismissOnScroll(
        deltaX: CGFloat,
        deltaY: CGFloat,
        isOrbVisible: Bool,
        isMomentumPhase: Bool
    ) -> Bool {
        let magnitude = hypot(deltaX, deltaY)
        if !isOrbVisible {
            return !isMomentumPhase && magnitude >= 12
        }
        return magnitude >= 4
    }

    /// 校验经过双击防抖/选区验真后是否仍应弹出光珠：
    /// 兼容“从 Miro 或其他非激活窗口直接双击目标窗口（点击瞬时前台进程尚未切完）”的合法场景，同时拦截中途切走或切回 Miro/Finder
    static func shouldProceedAfterVerificationWait(
        isMiroActive: Bool,
        ownPID: pid_t,
        clickedWindowPID: pid_t?,
        initialFrontPID: pid_t?,
        currentFrontPID: pid_t?,
        currentFrontBundleID: String?,
        ignoredBundleIDs: Set<String>
    ) -> Bool {
        guard !isMiroActive, let currentFrontPID, currentFrontPID != ownPID else {
            return false
        }
        if let currentFrontBundleID, ignoredBundleIDs.contains(currentFrontBundleID) {
            return false
        }
        if let clickedWindowPID, clickedWindowPID != ownPID {
            return currentFrontPID == clickedWindowPID
        }
        if let initialFrontPID, initialFrontPID != ownPID {
            return currentFrontPID == initialFrontPID
        }
        return true
    }
}

/// 划词后在鼠标旁浮现的微型液态棱镜触发光珠：严格校验确实存在选中文本后才出现，杜绝滑条、滚动条、目录、按钮等误触
@MainActor
final class SelectionOrbController {
    private let settings: AppSettings
    private let selectionManager: SelectionCaptureManager
    private let onTriggerWithText: (String) -> Void
    private let orbState = OrbHoverState()

    private var orbPanel: NSPanel?
    private var trackingView: HoverTrackingView?
    private var hostingView: NSHostingView<SelectionTriggerOrbView>?

    private var mouseDownMonitor: Any?
    private var mouseUpMonitor: Any?
    private var mouseMoveMonitor: Any?
    private var dismissEventMonitor: Any?
    private var appActivateObserver: NSObjectProtocol?
    private var settingsCancellable: AnyCancellable?

    private var mouseDownLocation: NSPoint?
    private var mouseDownTime: Date = .distantPast
    private var orbCenterLocation: NSPoint = .zero
    private var cachedSelectedText: String?
    private var verifyTask: Task<Void, Never>?
    private var autoDismissTask: Task<Void, Never>?
    private var hoverTriggerTask: Task<Void, Never>?

    private let panelSize: CGFloat = 68

    private static let ignoredBundleIDs: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.systempreferences",
        "com.apple.SystemSettings", "com.apple.loginwindow",
        "com.apple.controlcenter", "com.apple.notificationcenterui"
    ]

    private static let noSilentCopyBundleKeywords: [String] = [
        "com.microsoft.rdc", "com.teamviewer", "tv.parsec",
        "com.parallels", "com.vmware", "com.utmapp"
    ]

    /// 明确属于文本元素的角色：命中后直接放行进入选区验真，绝不向上查父级误杀列表/表格里的文字
    private static let textElementAXRoles: Set<String> = [
        "AXStaticText", "AXTextArea", "AXTextField", "AXLink", "AXHeading", "AXWebArea"
    ]

    /// 拖拽起点专用拦截角色：仅拦截真正会产生假拖拽的滑条、滚动条、分割线、窗口标题栏与顶部工具栏/标签栏
    private static let dragControlAXRoles: Set<String> = [
        "AXSlider", "AXValueIndicator", "AXIncrementor", "AXScrollBar",
        "AXSplitter", "AXGrowArea", "AXTitleBar", "AXToolbar", "AXTabGroup"
    ]

    /// 点击专用交互控件角色：仅用于拦截双击按钮/工具栏，不拦截正常拖拽划选的释放点（避免知乎/网页自带工具条误杀）
    private static let clickControlAXRoles: Set<String> = [
        "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton",
        "AXMenuItem", "AXMenu", "AXToolbar", "AXTabButton", "AXDisclosureTriangle"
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
        installAppActivationWarmer()
        observeSelectionOrbSetting()
    }

    deinit {
        [mouseDownMonitor, mouseUpMonitor, mouseMoveMonitor, dismissEventMonitor]
            .compactMap { $0 }
            .forEach(NSEvent.removeMonitor)
        if let appActivateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(appActivateObserver)
        }
    }

    func hide() {
        verifyTask?.cancel()
        autoDismissTask?.cancel()
        hoverTriggerTask?.cancel()
        removeMouseMoveMonitor()
        orbState.isHovered = false
        cachedSelectedText = nil
        guard let panel = orbPanel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 1
        }
        panel.orderOut(nil)
    }

    // MARK: - Global Selection Gesture Detection

    private func installMonitors() {
        mouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            let loc = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                guard let self else { return }
                if let panel = self.orbPanel, panel.isVisible,
                   hypot(loc.x - self.orbCenterLocation.x, loc.y - self.orbCenterLocation.y) > 20 {
                    self.hide()
                }
                self.verifyTask?.cancel()
                self.mouseDownLocation = loc
                self.mouseDownTime = Date()
            }
        }

        mouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            let upLoc = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                self?.handleGlobalMouseUp(event: event, upLoc: upLoc)
            }
        }

        dismissEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .scrollWheel, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                // 精确忽略 SelectionCaptureManager 自身发出的带魔数标记的无痕 Cmd+C，绝不误吞用户真实按键
                if event.type == .keyDown {
                    if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == SelectionCaptureManager.syntheticCopyEventTag {
                        return
                    }
                    let isPlainCmdC = event.keyCode == UInt16(kVK_ANSI_C)
                        && event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
                    if self.selectionManager.isSendingSyntheticCopy && isPlainCmdC {
                        return
                    }
                }
                if event.type == .scrollWheel {
                    let isVisible = self.orbPanel?.isVisible ?? false
                    let isMomentum = !event.momentumPhase.isEmpty
                    if !SelectionGestureEvaluator.shouldDismissOnScroll(
                        deltaX: event.scrollingDeltaX,
                        deltaY: event.scrollingDeltaY,
                        isOrbVisible: isVisible,
                        isMomentumPhase: isMomentum
                    ) {
                        return
                    }
                }
                self.hide()
            }
        }
    }

    /// 启动时及切换应用时主动预热浏览器/Electron 应用的 AX 无障碍树，避免首次双击或划词时 AX 尚未就绪
    private func installAppActivationWarmer() {
        if settings.selectionOrbEnabled,
           SelectionCaptureManager.hasAccessibilityPermission(prompt: false) {
            AXHelper.warmRunningEnhancedApps()
        }

        appActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            MainActor.assumeIsolated {
                guard let self,
                      self.settings.selectionOrbEnabled,
                      SelectionCaptureManager.hasAccessibilityPermission(prompt: false) else { return }
                _ = AXHelper.ensureEnhancedAccessibility(for: app)
            }
        }
    }

    private func observeSelectionOrbSetting() {
        settingsCancellable = settings.$selectionOrbEnabled
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    if SelectionCaptureManager.hasAccessibilityPermission(prompt: false) {
                        AXHelper.warmRunningEnhancedApps()
                    }
                } else {
                    self.hide()
                }
            }
    }

    private func isPointInsideOwnVisibleWindow(_ cocoaPoint: NSPoint) -> Bool {
        NSApp.windows.contains { window in
            window.isVisible && window !== orbPanel && window.frame.contains(cocoaPoint)
        }
    }

    private func installMouseMoveMonitorIfNeeded() {
        guard mouseMoveMonitor == nil else { return }
        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            let mouse = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                self?.handleGlobalMouseMoved(mouse: mouse)
            }
        }
    }

    private func removeMouseMoveMonitor() {
        if let monitor = mouseMoveMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMoveMonitor = nil
        }
    }

    private func handleGlobalMouseUp(event: NSEvent, upLoc: NSPoint) {
        let downLoc = mouseDownLocation
        mouseDownLocation = nil

        // 注意：全局监听器只收到投递给其他应用的点击；这里不能在 mouseUp 瞬间用 !NSApp.isActive 直接丢弃，
        // 否则从 Miro 切回外部窗口的首次双击常因 AppKit 尚未完成失活切换而被误杀
        guard settings.selectionOrbEnabled, !isPointInsideOwnVisibleWindow(upLoc) else { return }

        let dragDistance = downLoc.map { hypot(upLoc.x - $0.x, upLoc.y - $0.y) }
        let duration = Date().timeIntervalSince(mouseDownTime)
        let disallowedMods = !event.modifierFlags.intersection([.command, .option, .control]).isEmpty
        guard let gesture = SelectionGestureEvaluator.classifyMouseUp(
            clickCount: event.clickCount,
            dragDistance: dragDistance,
            duration: duration,
            hasDisallowedModifiers: disallowedMods,
            hasShiftModifier: event.modifierFlags.contains(.shift)
        ) else {
            return
        }
        guard SelectionCaptureManager.hasAccessibilityPermission(prompt: false) else { return }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let rawHitPID = AXHelper.pidAtPosition(upLoc) ?? downLoc.flatMap(AXHelper.pidAtPosition)
        if rawHitPID == ownPID { return }

        let hitRunningApp = rawHitPID.flatMap { NSRunningApplication(processIdentifier: $0) }
        // 若命中点属于 XPC/Helper 子进程（非 .regular 应用），不拿子进程 PID 去和 frontmostApplication 硬比对
        let clickedWindowPID: pid_t? = (hitRunningApp?.activationPolicy == .regular) ? rawHitPID : nil

        let initialFrontApp = NSWorkspace.shared.frontmostApplication
        let initialFrontPID = initialFrontApp?.processIdentifier
        let clickedApp = (hitRunningApp?.activationPolicy == .regular) ? hitRunningApp : nil
        let targetBundle = clickedApp?.bundleIdentifier ?? initialFrontApp?.bundleIdentifier ?? ""
        let didNewlyWarmAX = clickedApp.map { AXHelper.ensureEnhancedAccessibility(for: $0) } ?? false
        guard !Self.ignoredBundleIDs.contains(targetBundle) else { return }

        if let screen = NSScreen.screens.first(where: { NSMouseInRect(upLoc, $0.frame, false) }),
           upLoc.y > screen.visibleFrame.maxY - 8 {
            return
        }

        // 精细化拦截：拖拽仅拦截起点落在滑条/滚动条/标题栏等拖拽控件，不拦截网页释放点附近按钮或浮层工具栏
        switch gesture {
        case .drag:
            if let downLoc, isHitPointControl(at: downLoc, roles: Self.dragControlAXRoles, checkParent: true) {
                return
            }
        case .multiClick, .shiftRangeClick:
            let clickRoles = Self.dragControlAXRoles.union(Self.clickControlAXRoles)
            if isHitPointControl(at: upLoc, roles: clickRoles, checkParent: false) {
                return
            }
        }

        let verifyDelayMs = SelectionGestureEvaluator.verificationDelayMilliseconds(
            for: gesture,
            clickCount: event.clickCount,
            doubleClickInterval: NSEvent.doubleClickInterval
        )

        // 严格验真：必须实打实拿到非空选中文本，才允许弹出浮标
        verifyTask?.cancel()
        let clickCount = event.clickCount
        verifyTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .milliseconds(verifyDelayMs))
            guard !Task.isCancelled else { return }

            let frontNow = NSWorkspace.shared.frontmostApplication
            guard SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
                isMiroActive: NSApp.isActive,
                ownPID: ownPID,
                clickedWindowPID: clickedWindowPID,
                initialFrontPID: initialFrontPID,
                currentFrontPID: frontNow?.processIdentifier,
                currentFrontBundleID: frontNow?.bundleIdentifier,
                ignoredBundleIDs: Self.ignoredBundleIDs
            ) else {
                return
            }

            // 若双击等待三击期间光标已大幅移走，说明用户已放弃该词，避免在远处闪现幽灵浮标
            if gesture == .multiClick && clickCount == 2 {
                let mouseAfterWait = NSEvent.mouseLocation
                if hypot(mouseAfterWait.x - upLoc.x, mouseAfterWait.y - upLoc.y) > 220 {
                    return
                }
            }

            let activeBundle = frontNow?.bundleIdentifier ?? targetBundle
            let allowSilentCopy = !Self.noSilentCopyBundleKeywords.contains {
                activeBundle.localizedCaseInsensitiveContains($0)
            }

            guard let verifiedText = await self.selectionManager.verifyRealSelectedText(
                at: upLoc,
                fallbackPoint: downLoc,
                allowSilentCopyProbe: allowSilentCopy,
                axNewlyWarmed: didNewlyWarmAX
            ), !verifiedText.isEmpty else {
                return
            }

            let frontAfterVerify = NSWorkspace.shared.frontmostApplication
            guard !Task.isCancelled,
                  SelectionGestureEvaluator.shouldProceedAfterVerificationWait(
                      isMiroActive: NSApp.isActive,
                      ownPID: ownPID,
                      clickedWindowPID: clickedWindowPID,
                      initialFrontPID: initialFrontPID,
                      currentFrontPID: frontAfterVerify?.processIdentifier,
                      currentFrontBundleID: frontAfterVerify?.bundleIdentifier,
                      ignoredBundleIDs: Self.ignoredBundleIDs
                  ) else {
                return
            }
            let currentMouse = NSEvent.mouseLocation
            // 若验真期间用户已将光标大幅移走（>220pt），不再在远处闪现浮标
            guard hypot(currentMouse.x - upLoc.x, currentMouse.y - upLoc.y) <= 220 else { return }
            self.cachedSelectedText = verifiedText
            let anchor = hypot(currentMouse.x - upLoc.x, currentMouse.y - upLoc.y) <= 140 ? currentMouse : upLoc
            self.showOrb(near: anchor)
        }
    }

    private func isHitPointControl(at cocoaPoint: NSPoint, roles: Set<String>, checkParent: Bool) -> Bool {
        guard let hitElement = AXHelper.elementAtPosition(cocoaPoint) else { return false }

        // 若直接命中文本/网页节点，立刻放行
        if let firstRole = AXHelper.copyStringAttribute(kAXRoleAttribute, from: hitElement) {
            if Self.textElementAXRoles.contains(firstRole) { return false }
            if roles.contains(firstRole) { return true }
        }

        // 仅在拖拽控件检查时再往上查 1 层直接父级，用于识别滑条/滚动条里的 thumb 子元素
        if checkParent,
           let parent = AXHelper.copyParent(of: hitElement),
           let parentRole = AXHelper.copyStringAttribute(kAXRoleAttribute, from: parent),
           roles.contains(parentRole) {
            return true
        }

        return false
    }

    private func handleGlobalMouseMoved(mouse: NSPoint) {
        guard let panel = orbPanel, panel.isVisible else { return }
        let dist = hypot(mouse.x - orbCenterLocation.x, mouse.y - orbCenterLocation.y)
        // 作为 NSTrackingArea 的确定性双保险：即便非激活面板偶发丢 mouseEntered/mouseExited，也能稳定触发悬停翻译
        if dist <= 19, !orbState.isHovered {
            handleHoverStateChanged(true)
            return
        }
        if dist > 22, orbState.isHovered {
            handleHoverStateChanged(false)
        }
        if !orbState.isHovered && dist > 180 {
            hide()
        }
    }

    private func handleHoverStateChanged(_ hovered: Bool) {
        guard let panel = orbPanel, panel.isVisible else { return }
        orbState.isHovered = hovered

        if hovered {
            autoDismissTask?.cancel()
            if settings.selectionOrbHoverTrigger { scheduleHoverFire() }
        } else {
            hoverTriggerTask?.cancel()
            scheduleAutoDismiss(seconds: 2.5)
        }
    }

    private func scheduleHoverFire() {
        hoverTriggerTask?.cancel()
        hoverTriggerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, let self, self.orbState.isHovered else { return }
            self.triggerNow()
        }
    }

    private func scheduleAutoDismiss(seconds: Double) {
        autoDismissTask?.cancel()
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, !self.orbState.isHovered else { return }
            self.hide()
        }
    }

    private func triggerNow() {
        let text = cachedSelectedText
        hide()
        if let text, !text.isEmpty { onTriggerWithText(text) }
    }

    // MARK: - Orb Panel Presentation

    private func showOrb(near mouse: NSPoint) {
        ensureOrbPanel()
        guard let panel = orbPanel else { return }

        orbState.isHovered = false

        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let marginOffset = (panelSize - 32) / 2
        let origin = NSPoint(
            x: min(max(mouse.x + 16 - marginOffset, visible.minX + 6), visible.maxX - panelSize - 6),
            y: min(max(mouse.y + 14 - marginOffset, visible.minY + 6), visible.maxY - panelSize - 6)
        )

        panel.setFrameOrigin(origin)
        trackingView?.updateTrackingAreas()
        orbCenterLocation = NSPoint(x: origin.x + panelSize / 2, y: origin.y + panelSize / 2)
        installMouseMoveMonitorIfNeeded()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 0
        }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        // 仅在光标主动移动进入热区时由 handleGlobalMouseMoved / NSTrackingArea 双保险触发，避免贴屏边缘划词时原地误触
        scheduleAutoDismiss(seconds: 4.2)
    }

    private func ensureOrbPanel() {
        guard orbPanel == nil else { return }

        let frame = NSRect(x: 0, y: 0, width: panelSize, height: panelSize)
        let panel = NSPanel(contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let tracker = HoverTrackingView(frame: frame)
        tracker.autoresizingMask = [.width, .height]
        tracker.onHoverChanged = { [weak self] hovered in
            Task { @MainActor [weak self] in self?.handleHoverStateChanged(hovered) }
        }
        tracker.onClicked = { [weak self] in
            Task { @MainActor [weak self] in self?.triggerNow() }
        }

        let host = NSHostingView(rootView: SelectionTriggerOrbView(settings: settings, state: orbState))
        host.frame = tracker.bounds
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor

        tracker.addSubview(host)
        panel.contentView = tracker

        orbPanel = panel
        trackingView = tracker
        hostingView = host
    }
}

private struct SelectionTriggerOrbView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: OrbHoverState

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hovered = state.isHovered
        let baseGlass: Glass = colorScheme == .light
            ? (settings.glassAppearance == .regular ? .regular.tint(Color.white.opacity(0.68)) : .clear.tint(Color.white.opacity(0.38)))
            : settings.glassAppearance.swiftUIGlass

        return ZStack {
            if hovered {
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
            .glassEffect(hovered ? baseGlass.tint(settings.prismTheme.primaryColor.opacity(0.24)) : baseGlass, in: .circle)
            .overlay(
                Circle().strokeBorder(
                    Color.white.opacity(colorScheme == .dark ? (hovered ? 0.55 : 0.28) : (hovered ? 0.85 : 0.65)),
                    lineWidth: 0.75
                )
            )
            .scaleEffect(hovered ? 1.14 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.72), value: hovered)
        }
        .frame(width: 68, height: 68)
        .allowsHitTesting(false)
    }
}
