import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    static let standard = Shortcut(keyCode: UInt16(kVK_ANSI_P), flags: [.control, .option], key: "p")
    private static let mask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    let keyCode: UInt16
    private let rawFlags: UInt
    private let key: String
    private var flags: NSEvent.ModifierFlags { .init(rawValue: rawFlags) }

    private init(keyCode: UInt16, flags: NSEvent.ModifierFlags, key: String) {
        self.keyCode = keyCode
        self.rawFlags = flags.rawValue
        self.key = key.lowercased()
    }

    init?(event: NSEvent) {
        guard let key = event.characters(byApplyingModifiers: []) else { return nil }
        self.init(keyCode: event.keyCode, flags: event.modifierFlags.intersection(Self.mask), key: key)
        guard isValid else { return nil }
    }

    var isValid: Bool {
        // Keep single modifiers and Shift combinations like ⇧⌘Z available to apps.
        flags.intersection([.control, .option, .command]).rawValue.nonzeroBitCount >= 2 &&
            key.count == 1 && key.allSatisfy { $0.isLetter || $0.isNumber }
    }

    var label: String {
        var result = ""
        if flags.contains(.control) { result += "⌃" }
        if flags.contains(.option) { result += "⌥" }
        if flags.contains(.shift) { result += "⇧" }
        if flags.contains(.command) { result += "⌘" }
        return result + key.uppercased()
    }

    var carbonFlags: UInt32 {
        var result = 0
        if flags.contains(.control) { result |= controlKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.shift) { result |= shiftKey }
        if flags.contains(.command) { result |= cmdKey }
        return UInt32(result)
    }

    func matches(_ event: NSEvent) -> Bool {
        keyCode == event.keyCode && flags == event.modifierFlags.intersection(Self.mask)
    }
}

/// Register one shortcut without monitoring unrelated keystrokes.
final class HotKey {
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let pressed: () -> Void

    init?(_ shortcut: Shortcut = .standard, pressed: @escaping () -> Void) {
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
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonFlags,
                                         id, GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &key)
        guard status == noErr else { return nil }
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

@MainActor
final class HotKeyController {
    private let defaults: UserDefaults
    private let pressed: () -> Void
    private var shortcut: Shortcut
    private var registration: HotKey?

    init(defaults: UserDefaults = .standard, pressed: @escaping () -> Void) {
        self.defaults = defaults
        self.pressed = pressed
        if let data = defaults.data(forKey: "shortcut"),
           let stored = try? PropertyListDecoder().decode(Shortcut.self, from: data), stored.isValid {
            shortcut = stored
        } else {
            shortcut = .standard
        }
        registration = HotKey(shortcut, pressed: pressed)
    }

    var label: String { shortcut.label }
    var isRegistered: Bool { registration != nil }

    func matches(_ event: NSEvent) -> Bool {
        isRegistered && shortcut.matches(event)
    }

    func apply(_ candidate: Shortcut) -> Bool {
        if isRegistered && shortcut == candidate { return true }
        // Acquire the replacement before releasing the working shortcut.
        guard candidate.isValid, let registration = HotKey(candidate, pressed: pressed),
              let data = try? PropertyListEncoder().encode(candidate) else { return false }
        self.registration = registration
        shortcut = candidate
        defaults.set(data, forKey: "shortcut")
        return true
    }

    func configure(on panel: NSPanel, completion: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = "Keyboard Shortcut"
        alert.informativeText = "Press a letter or number with at least two of Control, Option and Command. You can also hold Shift."
        let display = NSTextField(labelWithString: label)
        display.alignment = .center
        display.font = .systemFont(ofSize: 18, weight: .medium)
        display.frame.size = NSSize(width: 260, height: 28)
        alert.accessoryView = display
        let save = alert.addButton(withTitle: "Save")
        save.isEnabled = false
        alert.addButton(withTitle: "Use Default (\(Shortcut.standard.label))")
        alert.addButton(withTitle: "Cancel")

        var candidate: Shortcut?
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === alert.window,
                  ![kVK_Escape, kVK_Return, kVK_Tab, kVK_Space].contains(Int(event.keyCode)) else { return event }
            candidate = Shortcut(event: event)
            save.isEnabled = candidate != nil
            display.stringValue = candidate?.label ?? "Try another shortcut"
            return nil
        }
        alert.beginSheetModal(for: panel) { [self] response in
            if let monitor { NSEvent.removeMonitor(monitor) }
            let selected = response == .alertSecondButtonReturn ? .standard : candidate
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn,
                  let selected, !apply(selected) else { return completion() }
            let warning = NSAlert()
            warning.messageText = "\(selected.label) is unavailable"
            warning.informativeText = "Your shortcut hasn’t changed. Choose another combination or free it in the other app."
            warning.beginSheetModal(for: panel) { _ in completion() }
        }
    }
}
