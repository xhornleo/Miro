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
    nonisolated static func hasAccessibilityPermission(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 双引擎无痕取词（1. AXUIElement 直读 -> 2. 模拟 Cmd+C 快照还原）

    func captureSelectedText() async -> SelectionCaptureResult {
        let pb = NSPasteboard.general
        let existingClipboard = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard Self.hasAccessibilityPermission(prompt: false) else {
            if !existingClipboard.isEmpty {
                return .fallbackClipboard(existingClipboard, needsPermission: true)
            }
            return .empty(needsPermission: true)
        }

        // 引擎 1：优先尝试 Accessibility API 直接读取焦点元素选中文本（零剪贴板污染、毫秒级）
        if let axText = readSelectedTextViaAccessibility(), !axText.isEmpty {
            return .captured(axText)
        }

        // 引擎 2：Chrome / Electron / PDF 等回退至无痕模拟 Cmd+C + 剪贴板快照还原
        let snapshot = snapshotPasteboard(pb)
        let beforeCount = pb.changeCount

        try? await Task.sleep(for: .milliseconds(70))
        sendCommandC()

        var captured: String?
        for _ in 0..<18 {
            try? await Task.sleep(for: .milliseconds(22))
            if pb.changeCount != beforeCount {
                captured = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        restorePasteboard(pb, snapshot: snapshot)

        if let captured, !captured.isEmpty {
            return .captured(captured)
        }
        if !existingClipboard.isEmpty {
            return .fallbackClipboard(existingClipboard, needsPermission: false)
        }
        return .empty(needsPermission: false)
    }

    private func readSelectedTextViaAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let focusErr = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef)
        guard focusErr == .success, let focusedRef else { return nil }

        let focusedElement = focusedRef as! AXUIElement
        var selectedRef: CFTypeRef?
        let selErr = AXUIElementCopyAttributeValue(focusedElement, kAXSelectedTextAttribute as CFString, &selectedRef)
        guard selErr == .success, let text = selectedRef as? String else { return nil }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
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
