import AppKit
import ApplicationServices
import Carbon
import Foundation

enum SelectionCaptureResult {
    case captured(String)
    case fallbackClipboard(String, needsPermission: Bool)
    case empty(needsPermission: Bool)
}

@MainActor
final class SelectionCaptureManager {
    /// 支持通过标准 AXEnhancedUserInterface 暴露完整无障碍选区的浏览器与 Electron 应用前缀
    private static let enhancedAXBundlePrefixes: [String] = [
        "com.google.Chrome",
        "company.thebrowser.Browser",
        "com.microsoft.edgemac",
        "com.brave.Browser",
        "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera",
        "org.mozilla.firefox",
        "app.zen-browser",
        "com.microsoft.VSCode",
        "com.todesktop",
        "com.electron",
        "md.obsidian",
        "notion.id",
        "com.larksuite",
        "com.bytedance.feishu"
    ]

    nonisolated static func hasAccessibilityPermission(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 快捷键触发取词（允许剪贴板兜底）

    func captureSelectedText() async -> SelectionCaptureResult {
        let pb = NSPasteboard.general
        let existingClipboard = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard Self.hasAccessibilityPermission(prompt: false) else {
            if !existingClipboard.isEmpty {
                return .fallbackClipboard(existingClipboard, needsPermission: true)
            }
            return .empty(needsPermission: true)
        }

        if let axText = readSelectedTextViaAccessibility(at: nil), !axText.isEmpty {
            return .captured(axText)
        }

        if let copiedText = await probeSelectedTextViaSilentCopy(initialDelayMs: 70), !copiedText.isEmpty {
            return .captured(copiedText)
        }

        if !existingClipboard.isEmpty {
            return .fallbackClipboard(existingClipboard, needsPermission: false)
        }
        return .empty(needsPermission: false)
    }

    // MARK: - 划词光珠严格验真：只返回“真正选定出来的非空文字”，绝不回退旧剪贴板

    func verifyRealSelectedText(at cocoaPoint: NSPoint, allowSilentCopyProbe: Bool) async -> String? {
        guard Self.hasAccessibilityPermission(prompt: false) else { return nil }

        // 1. 优先尝试零侵入 Accessibility API（支持原生应用、Safari、已启用无障碍树的 Chrome/Electron）
        if let axText = readSelectedTextViaAccessibility(at: cocoaPoint), !axText.isEmpty {
            return axText
        }

        // 2. 仅在明确允许探测的阅读/浏览器类应用中做一次无痕复制验真；若剪贴板未发生变化则返回 nil（彻底屏蔽滑条/画布拖动）
        guard allowSilentCopyProbe else { return nil }
        return await probeSelectedTextViaSilentCopy(initialDelayMs: 35)
    }

    // MARK: - Accessibility 深度读选区

    func readSelectedTextViaAccessibility(at cocoaPoint: NSPoint?) -> String? {
        ensureEnhancedAccessibilityIfNeeded()

        let systemWide = AXUIElementCreateSystemWide()

        // 路径 A：检查系统当前焦点元素及其父链
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
           let focusedRef {
            let focusedElement = focusedRef as! AXUIElement
            if let text = extractSelectedTextWalkingUp(from: focusedElement, maxDepth: 4) {
                return text
            }
        }

        // 路径 B：检查鼠标落点正下方的元素及其父链（解决某些网页焦点仍在旧元素但光标划选了新段落的情况）
        if let cocoaPoint, let mainHeight = NSScreen.screens.first?.frame.height {
            let quartzPoint = CGPoint(x: cocoaPoint.x, y: mainHeight - cocoaPoint.y)
            var hitRef: AXUIElement?
            if AXUIElementCopyElementAtPosition(systemWide, Float(quartzPoint.x), Float(quartzPoint.y), &hitRef) == .success,
               let hitElement = hitRef {
                if let text = extractSelectedTextWalkingUp(from: hitElement, maxDepth: 4) {
                    return text
                }
            }
        }

        return nil
    }

    private func ensureEnhancedAccessibilityIfNeeded() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier,
              Self.enhancedAXBundlePrefixes.contains(where: { bundleID.localizedCaseInsensitiveContains($0) }) else {
            return
        }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    private func extractSelectedTextWalkingUp(from startElement: AXUIElement, maxDepth: Int) -> String? {
        var current: AXUIElement? = startElement
        for _ in 0..<maxDepth {
            guard let el = current else { break }

            var selectedRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &selectedRef) == .success,
               let raw = selectedRef as? String {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }

            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXParentAttribute as CFString, &parentRef) == .success,
                  let parentRef else {
                break
            }
            current = (parentRef as! AXUIElement)
        }
        return nil
    }

    // MARK: - 无痕模拟 Cmd+C 探测（快照 -> 复制 -> 校验 changeCount -> 完整还原）

    private func probeSelectedTextViaSilentCopy(initialDelayMs: Int) async -> String? {
        let pb = NSPasteboard.general
        let snapshot = snapshotPasteboard(pb)
        let beforeCount = pb.changeCount

        if initialDelayMs > 0 {
            try? await Task.sleep(for: .milliseconds(initialDelayMs))
        }
        sendCommandC()

        var captured: String?
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(20))
            if pb.changeCount != beforeCount {
                captured = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        restorePasteboard(pb, snapshot: snapshot)

        guard let captured, !captured.isEmpty, captured.count <= 8000 else {
            return nil
        }
        return captured
    }

    private func sendCommandC() {
        let source = CGEventSource(stateID: .hidSystemState) ?? CGEventSource(stateID: .combinedSessionState)
        let keyCode = CGKeyCode(kVK_ANSI_C)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private struct PasteboardSnapshotItem {
        let dataByType: [NSPasteboard.PasteboardType: Data]
    }

    private func snapshotPasteboard(_ pb: NSPasteboard) -> [PasteboardSnapshotItem] {
        guard let items = pb.pasteboardItems else { return [] }
        return items.map { item in
            var map: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    map[type] = data
                }
            }
            return PasteboardSnapshotItem(dataByType: map)
        }
    }

    private func restorePasteboard(_ pb: NSPasteboard, snapshot: [PasteboardSnapshotItem]) {
        pb.clearContents()
        guard !snapshot.isEmpty else { return }
        let restoredItems: [NSPasteboardItem] = snapshot.map { saved in
            let item = NSPasteboardItem()
            for (type, data) in saved.dataByType {
                item.setData(data, forType: type)
            }
            return item
        }
        pb.writeObjects(restoredItems)
    }
}
