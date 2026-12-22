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
    private struct PendingPasteboardRestore {
        let generation: UInt64
        let beforeCount: Int
        let snapshot: [[NSPasteboard.PasteboardType: Data]]
    }

    /// 写入合成 CGEvent 的 eventSourceUserData 魔数（ASCII "MIRO"），用于精确区分自身发出的 Cmd+C 与用户真实按键
    static let syntheticCopyEventTag: Int64 = 0x4D49_524F
    private static let maxSnapshotPasteboardBytes = 24 * 1024 * 1024

    private(set) var isSendingSyntheticCopy = false

    private var isProbingSilentCopy = false
    private var probeGeneration: UInt64 = 0
    private var syntheticCopyResetTask: Task<Void, Never>?
    private var deferredRestoreWorkItem: DispatchWorkItem?
    private var pendingRestore: PendingPasteboardRestore?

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
        if let copiedText = await probeSelectedTextViaSilentCopy(initialDelayMs: 70), !copiedText.isEmpty {
            return .captured(copiedText)
        }
        return clipboardFallbackResult(needsPermission: false)
    }

    // MARK: - 划词光珠严格验真：只返回“真正选定出来的非空文字”，绝不回退旧剪贴板

    private static let maxOrbSelectionLength = 8000

    func verifyRealSelectedText(
        at cocoaPoint: NSPoint,
        fallbackPoint: NSPoint? = nil,
        allowSilentCopyProbe: Bool,
        axNewlyWarmed: Bool = false
    ) async -> String? {
        guard Self.hasAccessibilityPermission(prompt: false) else { return nil }

        let newlyWarmedNow = NSWorkspace.shared.frontmostApplication.map {
            AXHelper.ensureEnhancedAccessibility(for: $0)
        } ?? false
        let didNewlyWarmAX = axNewlyWarmed || newlyWarmedNow

        // 1. 优先尝试零侵入 Accessibility API（原生应用、Safari、已预热无障碍树的 Chrome/Electron）
        if let axText = readSelectedTextViaAccessibility(at: cocoaPoint, fallbackPoint: fallbackPoint), !axText.isEmpty {
            return axText.count <= Self.maxOrbSelectionLength ? axText : nil
        }

        // 首次开启 Chromium/Electron 增强无障碍树时多等一会儿（120ms），常规网页浮层提交等待 45ms
        let retryDelayMs = didNewlyWarmAX ? 120 : 45
        try? await Task.sleep(for: .milliseconds(retryDelayMs))
        guard !Task.isCancelled else { return nil }
        if let axText = readSelectedTextViaAccessibility(at: cocoaPoint, fallbackPoint: fallbackPoint), !axText.isEmpty {
            return axText.count <= Self.maxOrbSelectionLength ? axText : nil
        }

        // 2. 仅在明确允许探测的应用中做一次无痕复制验真；若剪贴板未发生变化则返回 nil
        guard allowSilentCopyProbe else { return nil }
        return await probeSelectedTextViaSilentCopy(initialDelayMs: 20)
    }

    // MARK: - Accessibility 深度读选区

    func readSelectedTextViaAccessibility(at cocoaPoint: NSPoint?, fallbackPoint: NSPoint? = nil) -> String? {
        let frontApp = NSWorkspace.shared.frontmostApplication
        if let frontApp {
            _ = AXHelper.ensureEnhancedAccessibility(for: frontApp)
        }

        // 路径 A：检查系统或前台应用当前焦点元素及其父链（深度 28 以穿透 React/Electron/VS Code 深层 DOM 到 AXWebArea）
        if let focused = AXHelper.focusedElement(for: frontApp),
           let text = AXHelper.extractSelectedTextWalkingUp(from: focused, maxDepth: 28) {
            return text
        }

        // 路径 B：检查鼠标释放点正下方的元素及其父链（关键：聊天气泡等只读区域焦点常留在输入框，必须靠命中点穿透到对应 AXWebArea）
        if let cocoaPoint,
           let hit = AXHelper.elementAtPosition(cocoaPoint),
           let text = AXHelper.extractSelectedTextWalkingUp(from: hit, maxDepth: 28) {
            return text
        }

        // 路径 C：若释放点滑出文本末尾或落到网页自带浮层上，回退检查划词起点元素
        if let fallbackPoint,
           let startHit = AXHelper.elementAtPosition(fallbackPoint),
           let text = AXHelper.extractSelectedTextWalkingUp(from: startHit, maxDepth: 28) {
            return text
        }

        return nil
    }

    // MARK: - 无痕模拟 Cmd+C 探测（快照 -> 复制 -> 校验 changeCount -> 按需还原）

    private func probeSelectedTextViaSilentCopy(initialDelayMs: Int) async -> String? {
        // 若上一次探测刚好处于收尾阶段，短暂等待最多 160ms，避免连续双击/改选被直接吞掉
        var waited = 0
        while isProbingSilentCopy && waited < 160 {
            try? await Task.sleep(for: .milliseconds(20))
            if Task.isCancelled { return nil }
            waited += 20
        }
        guard !isProbingSilentCopy else { return nil }
        isProbingSilentCopy = true
        defer { isProbingSilentCopy = false }

        if initialDelayMs > 0 {
            try? await Task.sleep(for: .milliseconds(initialDelayMs))
            guard !Task.isCancelled else { return nil }
        }

        let pb = NSPasteboard.general
        // 若上一轮被取消的探测尚未完成宽限还原且剪贴板已被其迟到的 Cmd+C 写入，先立即还原原剪贴板
        flushPendingRestoreIfNeeded(pb)

        // 若剪贴板正存有超大二进制内容（如高分截图 >8MB），跳过无痕复制探测，避免主线程拷贝卡顿或风险
        guard let snapshot = snapshotPasteboard(pb, maxTotalBytes: Self.maxSnapshotPasteboardBytes) else {
            return nil
        }

        probeGeneration &+= 1
        let currentGeneration = probeGeneration
        let beforeCount = pb.changeCount

        isSendingSyntheticCopy = true
        syntheticCopyResetTask?.cancel()
        sendCommandC()
        syntheticCopyResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            self.isSendingSyntheticCopy = false
        }

        var captured: String?
        for _ in 0..<18 {
            try? await Task.sleep(for: .milliseconds(16))
            if pb.changeCount != beforeCount {
                captured = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
            if Task.isCancelled { break }
        }

        if pb.changeCount != beforeCount {
            restorePasteboard(pb, snapshot: snapshot)
        } else {
            // Cmd+C 已发出但尚未落地（中途被取消或慢应用延迟），宽限窗口后兜底还原，避免剪贴板被污染
            scheduleDeferredRestore(generation: currentGeneration, beforeCount: beforeCount, snapshot: snapshot)
        }

        guard !Task.isCancelled, let captured, !captured.isEmpty, captured.count <= 8000 else {
            return nil
        }
        return captured
    }

    private func flushPendingRestoreIfNeeded(_ pb: NSPasteboard) {
        deferredRestoreWorkItem?.cancel()
        deferredRestoreWorkItem = nil
        if let pending = pendingRestore {
            pendingRestore = nil
            if pb.changeCount != pending.beforeCount {
                restorePasteboard(pb, snapshot: pending.snapshot)
            }
        }
    }

    private func scheduleDeferredRestore(
        generation: UInt64,
        beforeCount: Int,
        snapshot: [[NSPasteboard.PasteboardType: Data]]
    ) {
        deferredRestoreWorkItem?.cancel()
        pendingRestore = PendingPasteboardRestore(
            generation: generation,
            beforeCount: beforeCount,
            snapshot: snapshot
        )
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self,
                      self.probeGeneration == generation,
                      let pending = self.pendingRestore,
                      pending.generation == generation else { return }
                self.pendingRestore = nil
                self.deferredRestoreWorkItem = nil
                let pb = NSPasteboard.general
                if pb.changeCount != pending.beforeCount {
                    self.restorePasteboard(pb, snapshot: pending.snapshot)
                }
            }
        }
        deferredRestoreWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: workItem)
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
        keyDown.setIntegerValueField(.eventSourceUserData, value: Self.syntheticCopyEventTag)
        keyUp.setIntegerValueField(.eventSourceUserData, value: Self.syntheticCopyEventTag)
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func snapshotPasteboard(_ pb: NSPasteboard, maxTotalBytes: Int) -> [[NSPasteboard.PasteboardType: Data]]? {
        var totalBytes = 0
        var result: [[NSPasteboard.PasteboardType: Data]] = []
        for item in pb.pasteboardItems ?? [] {
            var map: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    totalBytes += data.count
                    if totalBytes > maxTotalBytes { return nil }
                    map[type] = data
                }
            }
            result.append(map)
        }
        return result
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
