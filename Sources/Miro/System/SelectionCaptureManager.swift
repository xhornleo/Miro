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

    // MARK: - 快捷键触发取词（允许剪贴板兜底）

    func captureSelectedText() async -> SelectionCaptureResult {
        guard Self.hasAccessibilityPermission(prompt: false) else {
            return clipboardFallbackResult(needsPermission: true)
        }

        if let axText = readSelectedTextViaAccessibility(at: nil), !axText.isEmpty {
            return .captured(axText)
        }
        if let copiedText = await probeSelectedTextViaSilentCopy(initialDelayMs: 55), !copiedText.isEmpty {
            return .captured(copiedText)
        }
        return clipboardFallbackResult(needsPermission: false)
    }

    // MARK: - 划词光珠严格验真：只返回“真正选定出来的非空文字”，绝不回退旧剪贴板

    func verifyRealSelectedText(at cocoaPoint: NSPoint, allowSilentCopyProbe: Bool) async -> String? {
        guard Self.hasAccessibilityPermission(prompt: false) else { return nil }

        // 1. 优先尝试零侵入 Accessibility API（原生应用、Safari、已启用无障碍树的 Chrome/Electron）
        if let axText = readSelectedTextViaAccessibility(at: cocoaPoint), !axText.isEmpty {
            return axText
        }

        // 2. 仅在明确允许探测的应用中做一次无痕复制验真；若剪贴板未发生变化则返回 nil
        guard allowSilentCopyProbe else { return nil }
        return await probeSelectedTextViaSilentCopy(initialDelayMs: 25)
    }

    // MARK: - Accessibility 深度读选区

    func readSelectedTextViaAccessibility(at cocoaPoint: NSPoint?) -> String? {
        if let app = NSWorkspace.shared.frontmostApplication {
            AXHelper.ensureEnhancedAccessibility(for: app)
        }

        // 路径 A：检查系统当前焦点元素及其父链
        if let focused = AXHelper.focusedElement(),
           let text = AXHelper.extractSelectedTextWalkingUp(from: focused, maxDepth: 4) {
            return text
        }

        // 路径 B：检查鼠标落点正下方的元素及其父链
        if let cocoaPoint,
           let hit = AXHelper.elementAtPosition(cocoaPoint),
           let text = AXHelper.extractSelectedTextWalkingUp(from: hit, maxDepth: 4) {
            return text
        }

        return nil
    }

    // MARK: - 无痕模拟 Cmd+C 探测（快照 -> 复制 -> 校验 changeCount -> 按需还原）

    private func probeSelectedTextViaSilentCopy(initialDelayMs: Int) async -> String? {
        if initialDelayMs > 0 {
            try? await Task.sleep(for: .milliseconds(initialDelayMs))
            guard !Task.isCancelled else { return nil }
        }

        let pb = NSPasteboard.general
        let snapshot = snapshotPasteboard(pb)
        let beforeCount = pb.changeCount

        sendCommandC()

        var captured: String?
        for _ in 0..<18 {
            try? await Task.sleep(for: .milliseconds(12))
            if pb.changeCount != beforeCount {
                captured = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
            if Task.isCancelled { break }
        }

        if pb.changeCount != beforeCount {
            restorePasteboard(pb, snapshot: snapshot)
        }

        guard !Task.isCancelled, let captured, !captured.isEmpty, captured.count <= 8000 else {
            return nil
        }
        return captured
    }

    private func clipboardFallbackResult(needsPermission: Bool) -> SelectionCaptureResult {
        let existing = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return existing.isEmpty ? .empty(needsPermission: needsPermission) : .fallbackClipboard(existing, needsPermission: needsPermission)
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

    private func snapshotPasteboard(_ pb: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pb.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [:]) { map, type in
                if let data = item.data(forType: type) { map[type] = data }
            }
        }
    }

    private func restorePasteboard(_ pb: NSPasteboard, snapshot: [[NSPasteboard.PasteboardType: Data]]) {
        pb.clearContents()
        guard !snapshot.isEmpty else { return }
        let items = snapshot.map { saved -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in saved { item.setData(data, forType: type) }
            return item
        }
        pb.writeObjects(items)
    }
}
