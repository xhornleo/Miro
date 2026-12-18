import AppKit
import ApplicationServices

@MainActor
enum AXHelper {
    private static let systemWide = AXUIElementCreateSystemWide()
    private static var enhancedAppPIDs = Set<pid_t>()

    /// 支持通过标准 AXEnhancedUserInterface 暴露完整无障碍选区的浏览器与 Electron 应用前缀
    private static let enhancedAXBundlePrefixes: [String] = [
        "com.google.Chrome", "company.thebrowser.Browser", "com.microsoft.edgemac",
        "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
        "org.mozilla.firefox", "app.zen-browser", "com.microsoft.VSCode",
        "com.todesktop", "com.electron", "md.obsidian",
        "notion.id", "com.larksuite", "com.bytedance.feishu"
    ]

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
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef else {
            return nil
        }
        return (focusedRef as! AXUIElement)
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
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success,
              let parentRef else {
            return nil
        }
        return (parentRef as! AXUIElement)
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
        let pid = app.processIdentifier
        guard !enhancedAppPIDs.contains(pid),
              let bundleID = app.bundleIdentifier,
              enhancedAXBundlePrefixes.contains(where: { bundleID.localizedCaseInsensitiveContains($0) }) else {
            return
        }

        if enhancedAppPIDs.count > 128 {
            let livePIDs = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
            enhancedAppPIDs.formIntersection(livePIDs)
            if enhancedAppPIDs.count > 128 {
                enhancedAppPIDs.removeAll(keepingCapacity: true)
            }
        }

        let appElement = AXUIElementCreateApplication(pid)
        let status = AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        if status != .apiDisabled {
            enhancedAppPIDs.insert(pid)
        }
    }
}
