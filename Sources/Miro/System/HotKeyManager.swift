import Carbon
import Combine
import Foundation

@MainActor
final class HotKeyManager {
    enum Action: UInt32 {
        case selectionTranslate = 1
        case togglePanel = 2
    }

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var cancellables = Set<AnyCancellable>()
    private let onTrigger: (Action) -> Void

    init(settings: AppSettings? = nil, onTrigger: @escaping (Action) -> Void) {
        let resolvedSettings = settings ?? AppSettings.shared
        self.onTrigger = onTrigger
        installHandler()
        reload(
            toggle: resolvedSettings.togglePanelShortcut,
            selection: resolvedSettings.selectionTranslateShortcut
        )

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
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func reload(toggle: HotKeyShortcut, selection: HotKeyShortcut) {
        unregisterAll()
        register(keyCode: toggle.keyCode, modifiers: toggle.carbonModifiers, id: Action.togglePanel.rawValue)
        register(keyCode: selection.keyCode, modifiers: selection.carbonModifiers, id: Action.selectionTranslate.rawValue)
    }

    func suspendTemporarily() {
        unregisterAll()
    }

    func resume(settings: AppSettings? = nil) {
        let resolvedSettings = settings ?? AppSettings.shared
        reload(
            toggle: resolvedSettings.togglePanelShortcut,
            selection: resolvedSettings.selectionTranslateShortcut
        )
    }

    private func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref { UnregisterEventHotKey(ref) }
        }
        hotKeyRefs.removeAll()
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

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
                guard status == noErr, let action = Action(rawValue: hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                DispatchQueue.main.async {
                    manager.onTrigger(action)
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: UInt32) {
        var ref: EventHotKeyRef?
        let signature = OSType(0x4D49524F) // 'MIRO'
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            hotKeyRefs.append(ref)
        } else {
            print("[Miro] Failed to register hotkey id=\(id), status=\(status)")
        }
    }
}
