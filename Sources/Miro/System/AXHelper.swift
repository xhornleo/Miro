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

    /// 支持通过标准 AXEnhancedUserInterface 暴露完整无障碍选区的浏览器与 Electron 应用前缀
    private static let enhancedAXBundlePrefixes: [String] = [
        "com.google.Chrome", "company.thebrowser.Browser", "com.microsoft.edgemac",
        "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
        "org.mozilla.firefox", "app.zen-browser", "com.microsoft.VSCode",
        "com.todesktop", "com.electron", "md.obsidian",
        "notion.id", "com.larksuite", "com.bytedance.feishu"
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
        guard let mainHeight = NSScreen.screens.first?.frame.height else { return nil }
        return CGPoint(x: cocoaPoint.x, y: mainHeight - cocoaPoint.y)
    }

    static func elementAtPosition(_ cocoaPoint: NSPoint) -> AXUIElement? {
        guard let point = quartzPoint(from: cocoaPoint) else { return nil }
        var hitRef: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hitRef) == .success else {
            return nil
        }
        return hitRef
    }

    static func focusedElement() -> AXUIElement? {
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success else {
            return nil
        }
        return asAXUIElement(focusedRef)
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

    static func extractSelectedTextWalkingUp(from startElement: AXUIElement, maxDepth: Int = 4) -> String? {
        var current: AXUIElement? = startElement
        for _ in 0..<maxDepth {
            guard let element = current else { break }
            if let raw = copyStringAttribute(kAXSelectedTextAttribute, from: element) {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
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
        let status = AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        if status == .success {
            enhancedAppIdentities.insert(identity)
        }
    }
}
