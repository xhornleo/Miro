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
    private static var terminationObserver: NSObjectProtocol?

    /// 支持通过 AXEnhancedUserInterface / AXManualAccessibility 暴露完整无障碍选区的浏览器与 Electron/WebView 应用
    private static let enhancedAXBundlePrefixes: [String] = [
        "com.google.Chrome", "org.chromium", "company.thebrowser",
        "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "org.mozilla.firefox", "app.zen-browser",
        "com.kagi.kagimacOS", "com.openai.atlas", "ai.perplexity.comet",
        "com.microsoft.VSCode", "com.todesktop", "com.electron",
        "md.obsidian", "notion.id", "com.larksuite", "com.bytedance.feishu",
        "com.tencent.xinWeChat", "dev.zed.Zed", "com.exafunction", "ego-browser", "com.ego"
    ]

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

    static func extractSelectedTextWalkingUp(from startElement: AXUIElement, maxDepth: Int = 12) -> String? {
        var current: AXUIElement? = startElement
        for _ in 0..<maxDepth {
            guard let element = current else { break }
            if let text = copySelectedText(from: element) {
                return text
            }
            current = copyParent(of: element)
        }
        return nil
    }

    static func ensureEnhancedAccessibility(for app: NSRunningApplication) {
        installTerminationObserverIfNeeded()

        let identity = EnhancedAppIdentity(app: app)
        guard !enhancedAppIdentities.contains(identity),
              let bundleID = app.bundleIdentifier,
              enhancedAXBundlePrefixes.contains(where: { bundleID.localizedCaseInsensitiveContains($0) }) else {
            return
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
        }
    }
}
