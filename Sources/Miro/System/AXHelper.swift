import AppKit
import ApplicationServices

@MainActor
enum AXHelper {
    private struct EnhancedAppIdentity: Hashable {
        let pid: pid_t
        let launchTimestamp: TimeInterval?

        init(app: NSRunningApplication) {
            self.pid = app.processIdentifier
            self.launchTimestamp = app.launchDate?.timeIntervalSinceReferenceDate
        }
    }

    private static let systemWide = AXUIElementCreateSystemWide()
    private static var enhancedAppIdentities = Set<EnhancedAppIdentity>()
    private static var nonEnhancedAppIdentities = Set<EnhancedAppIdentity>()
    private static var terminationObserver: NSObjectProtocol?

    /// 已知浏览器及 Electron/Chromium 应用包名前缀；同时辅以运行时 Frameworks 自动探测，避免漏掉新应用（原生 WebKit Safari 无需开启）
    nonisolated private static let enhancedAXBundlePrefixes: [String] = [
        "com.google.Chrome", "com.google.antigravity", "com.google.GeminiMacOS",
        "org.chromium", "company.thebrowser",
        "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "com.mozilla.firefox", "org.mozilla.firefox",
        "app.zen-browser", "com.kagi.kagimacOS", "com.openai.atlas", "com.openai.chat",
        "ai.perplexity.comet", "com.anthropic.claudefordesktop",
        "com.microsoft.VSCode", "com.todesktop", "com.electron", "com.cursor", "com.trae",
        "com.tinyspeck.slackmacgap", "com.hnc.Discord", "com.figma.Desktop", "com.linear",
        "md.obsidian", "notion.id", "com.larksuite", "com.bytedance.feishu",
        "com.tencent.xinWeChat", "dev.zed.Zed", "com.exafunction", "ego-browser", "com.ego"
    ]

    nonisolated static func isLikelyChromiumOrElectronBundle(
        bundleID: String?,
        frameworkNames: [String] = []
    ) -> Bool {
        if let bundleID, !bundleID.isEmpty {
            if enhancedAXBundlePrefixes.contains(where: { bundleID.localizedCaseInsensitiveContains($0) }) {
                return true
            }
        }
        return frameworkNames.contains { name in
            let lower = name.lowercased()
            return lower == "electron framework.framework"
                || lower == "chromium embedded framework.framework"
                || lower.contains("helper (renderer)")
                || lower.contains("chromium framework")
        }
    }

    private static func asAXUIElement(_ ref: CFTypeRef?) -> AXUIElement? {
        guard let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return (ref as! AXUIElement)
    }

    private static func installTerminationObserverIfNeeded() {
        guard terminationObserver == nil else { return }
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let terminatedPID = app.processIdentifier
            MainActor.assumeIsolated {
                enhancedAppIdentities = enhancedAppIdentities.filter { $0.pid != terminatedPID }
                nonEnhancedAppIdentities = nonEnhancedAppIdentities.filter { $0.pid != terminatedPID }
            }
        }
    }

    static func quartzPoint(from cocoaPoint: NSPoint) -> CGPoint? {
        let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.screens.first
        guard let primaryMaxY = primary?.frame.maxY else { return nil }
        return CGPoint(x: cocoaPoint.x, y: primaryMaxY - cocoaPoint.y)
    }

    static func elementAtPosition(_ cocoaPoint: NSPoint) -> AXUIElement? {
        guard let point = quartzPoint(from: cocoaPoint) else { return nil }
        var hitRef: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hitRef) == .success else {
            return nil
        }
        return hitRef
    }

    static func pidAtPosition(_ cocoaPoint: NSPoint) -> pid_t? {
        guard let element = elementAtPosition(cocoaPoint) else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else { return nil }
        return pid
    }

    static func focusedElement(for app: NSRunningApplication? = nil) -> AXUIElement? {
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
           let element = asAXUIElement(focusedRef) {
            return element
        }
        // 部分 Chromium / WebKit 沙箱进程通过 systemWide 取焦点会失败，回退直查前台应用元素
        if let pid = (app ?? NSWorkspace.shared.frontmostApplication)?.processIdentifier {
            let appElement = AXUIElementCreateApplication(pid)
            var appFocusedRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &appFocusedRef) == .success,
               let element = asAXUIElement(appFocusedRef) {
                return element
            }
        }
        return nil
    }

    static func copyStringAttribute(_ attribute: String, from element: AXUIElement) -> String? {
        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &valueRef) == .success else {
            return nil
        }
        return valueRef as? String
    }

    static func copyParent(of element: AXUIElement) -> AXUIElement? {
        var parentRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success else {
            return nil
        }
        return asAXUIElement(parentRef)
    }

    /// 兼容 Safari / WebKit / Chromium 网页选区：除标准 kAXSelectedTextAttribute 外，
    /// 同步支持 AXSelectedTextMarkerRange -> AXStringForTextMarkerRange 参数化属性读取
    static func copySelectedText(from element: AXUIElement) -> String? {
        if let raw = copyStringAttribute(kAXSelectedTextAttribute, from: element) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }

        var markerRangeRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &markerRangeRef) == .success,
           let markerRange = markerRangeRef {
            var stringRef: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(
                element,
                "AXStringForTextMarkerRange" as CFString,
                markerRange,
                &stringRef
            ) == .success, let raw = stringRef as? String {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }

        return nil
    }

    static func extractSelectedTextWalkingUp(from startElement: AXUIElement, maxDepth: Int = 28) -> String? {
        var current: AXUIElement? = startElement
        for _ in 0..<maxDepth {
            guard let element = current else { break }
            if let text = copySelectedText(from: element) {
                return text
            }
            if let role = copyStringAttribute(kAXRoleAttribute, from: element),
               role == "AXWindow" || role == "AXApplication" {
                break
            }
            current = copyParent(of: element)
        }
        return nil
    }

    private static func frameworkEntryNames(for app: NSRunningApplication) -> [String] {
        guard let bundleURL = app.bundleURL else { return [] }
        let frameworksURL = bundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Frameworks", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: frameworksURL.path)) ?? []
    }

    /// 预热当前已打开的所有浏览器/Electron 应用，确保即使目标窗口在 Miro 启动前已打开，首次双击即可直读 AX 选区
    static func warmRunningEnhancedApps() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        for app in NSWorkspace.shared.runningApplications {
            guard app.processIdentifier != ownPID,
                  app.activationPolicy == .regular else { continue }
            _ = ensureEnhancedAccessibility(for: app)
        }
    }

    /// 返回值表示本次调用是否为该进程首次开启增强无障碍属性（Chromium/Electron 首次建树需要约 120ms）
    @discardableResult
    static func ensureEnhancedAccessibility(for app: NSRunningApplication) -> Bool {
        installTerminationObserverIfNeeded()

        let identity = EnhancedAppIdentity(app: app)
        guard !enhancedAppIdentities.contains(identity),
              !nonEnhancedAppIdentities.contains(identity) else {
            return false
        }

        let bundleID = app.bundleIdentifier
        let isEligible = isLikelyChromiumOrElectronBundle(bundleID: bundleID)
            || isLikelyChromiumOrElectronBundle(bundleID: nil, frameworkNames: frameworkEntryNames(for: app))

        guard isEligible else {
            if nonEnhancedAppIdentities.count > 256 {
                nonEnhancedAppIdentities.removeAll(keepingCapacity: true)
            }
            nonEnhancedAppIdentities.insert(identity)
            return false
        }

        if enhancedAppIdentities.count > 128 {
            let livePIDs = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
            enhancedAppIdentities = enhancedAppIdentities.filter { livePIDs.contains($0.pid) }
            if enhancedAppIdentities.count > 128 {
                enhancedAppIdentities.removeAll(keepingCapacity: true)
            }
        }

        let appElement = AXUIElementCreateApplication(identity.pid)
        let enhancedStatus = AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        let manualStatus = AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        if enhancedStatus == .success || manualStatus == .success {
            enhancedAppIdentities.insert(identity)
            return true
        }
        return false
    }
}
