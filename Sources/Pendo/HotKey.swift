import Carbon.HIToolbox

/// Register one shortcut without monitoring unrelated keystrokes.
final class HotKey {
    static let keyCode = UInt16(kVK_ANSI_P)
    static let label = "⌃⌥P"
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let pressed: () -> Void

    init?(pressed: @escaping () -> Void) {
        self.pressed = pressed
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                    EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
                  id.signature == 0x50454E44, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue().pressed()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return nil }
        let id = EventHotKeyID(signature: 0x50454E44, id: 1) // PEND
        guard RegisterEventHotKey(UInt32(Self.keyCode), UInt32(controlKey | optionKey),
                                  id, GetApplicationEventTarget(), 0, &key) == noErr else { return nil }
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}
