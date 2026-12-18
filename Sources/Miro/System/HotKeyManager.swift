import Carbon
import Combine
import Foundation

@MainActor
final class HotKeyManager: ObservableObject {
    enum Action: UInt32 {
        case selectionTranslate = 1
        case togglePanel = 2
    }

    static weak var active: HotKeyManager?

    @Published private(set) var conflictWarning: String?

    nonisolated private static let hotKeySignature = OSType(0x4D49524F) // 'MIRO'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var cancellables = Set<AnyCancellable>()
    private let onTrigger: (Action) -> Void

    init(settings: AppSettings? = nil, onTrigger: @escaping (Action) -> Void) {
        let resolvedSettings = settings ?? AppSettings.shared
        self.onTrigger = onTrigger
        Self.active = self
        installHandler()
        resume(settings: resolvedSettings)

        Publishers.CombineLatest(
            resolvedSettings.$togglePanelShortcut,
            resolvedSettings.$selectionTranslateShortcut
        )
        .dropFirst()
        .receive(on: RunLoop.main)
        .sink { [weak self] toggle, selection in
            self?.reload(toggle: toggle, selection: selection)
        }
        .store(in: &cancellables)
    }

    deinit {
        hotKeyRefs.forEach { UnregisterEventHotKey($0) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }

    func reload(toggle: HotKeyShortcut, selection: HotKeyShortcut) {
        unregisterAll()
        let registrations: [(HotKeyShortcut, Action, String)] = [
            (toggle, .togglePanel, "唤出面板"),
            (selection, .selectionTranslate, "划词翻译")
        ]
        let failures = registrations.compactMap { shortcut, action, label in
            register(keyCode: shortcut.keyCode, modifiers: shortcut.carbonModifiers, id: action.rawValue)
                ? nil
                : "\(label) \(shortcut.compactLabel)"
        }
        conflictWarning = failures.isEmpty ? nil : "快捷键注册失败，可能已被系统或其他应用占用：\(failures.joined(separator: "、"))"
    }

    func suspendTemporarily() {
        unregisterAll()
    }

    func resume(settings: AppSettings? = nil) {
        let resolvedSettings = settings ?? AppSettings.shared
        reload(toggle: resolvedSettings.togglePanelShortcut, selection: resolvedSettings.selectionTranslateShortcut)
    }

    private func unregisterAll() {
        hotKeyRefs.forEach { UnregisterEventHotKey($0) }
        hotKeyRefs.removeAll(keepingCapacity: true)
    }

    private func installHandler() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr,
                      hotKeyID.signature == HotKeyManager.hotKeySignature,
                      let action = Action(rawValue: hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                DispatchQueue.main.async { manager.onTrigger(action) }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }

    @discardableResult
    private func register(keyCode: UInt32, modifiers: UInt32, id: UInt32) -> Bool {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: id)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
            return true
        }
        print("[Miro] Failed to register hotkey id=\(id), status=\(status)")
        return false
    }
}
