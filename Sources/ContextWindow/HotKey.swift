import Carbon
import Foundation

/// A system-wide hotkey via Carbon RegisterEventHotKey (needs no Accessibility permission).
/// Registered keys are consumed system-wide while the HotKey is alive; release it to give the key back.
final class HotKey {
    private static var nextID: UInt32 = 1
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let id: UInt32
    private let handler: () -> Void
    /// False when macOS refused the key (usually because another app has it).
    private(set) var isRegistered = false

    init(keyCode: UInt32, modifiers: [String], handler: @escaping () -> Void) {
        self.handler = handler
        id = Self.nextID
        Self.nextID += 1
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        // Every installed handler sees every hotkey press, so each one checks the id it registered.
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
            guard pressed.id == hotKey.id else { return OSStatus(eventNotHandledErr) }
            hotKey.handler()
            return noErr
        }, 1, &spec, me, &handlerRef)
        let status = RegisterEventHotKey(keyCode, Self.carbonModifiers(modifiers), EventHotKeyID(signature: OSType(0x4357_4B59), id: id),
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        isRegistered = status == noErr && hotKeyRef != nil
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    static func carbonModifiers(_ names: [String]) -> UInt32 {
        var flags: UInt32 = 0
        for name in names {
            switch name.lowercased() {
            case "control": flags |= UInt32(controlKey)
            case "option": flags |= UInt32(optionKey)
            case "command": flags |= UInt32(cmdKey)
            case "shift": flags |= UInt32(shiftKey)
            default: break
            }
        }
        return flags
    }
}
