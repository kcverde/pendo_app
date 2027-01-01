import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Pendo

final class HotKeyTests: XCTestCase {
    @MainActor
    private func event(_ key: String, _ code: Int, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
            isARepeat: false, keyCode: UInt16(code)))
    }

    @MainActor
    func testShortcutValidationAndMatching() throws {
        _ = NSApplication.shared
        XCTAssertNil(try Shortcut(event: event("p", kVK_ANSI_P, [])))
        XCTAssertNil(try Shortcut(event: event("0", kVK_ANSI_0, .command)))
        XCTAssertNil(try Shortcut(event: event("Z", kVK_ANSI_Z, [.command, .shift])))
        let flags: NSEvent.ModifierFlags = [.command, .control, .shift]
        let shortcut = try XCTUnwrap(Shortcut(event: event("K", kVK_ANSI_K, flags)))
        XCTAssertEqual(shortcut.carbonFlags, UInt32(cmdKey | controlKey | shiftKey))
        XCTAssertTrue(try shortcut.matches(event("K", kVK_ANSI_K, flags.union(.capsLock))))
        XCTAssertFalse(try shortcut.matches(event("k", kVK_ANSI_K, [.command, .control])))
        XCTAssertFalse(try shortcut.matches(event("L", kVK_ANSI_L, flags)))
    }

    @MainActor
    func testChangingShortcutPersistsAndConflictPreservesWorkingShortcut() throws {
        _ = NSApplication.shared
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        defer { defaults.removePersistentDomain(forName: id) }
        let flags: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
        let key = try event("K", kVK_ANSI_K, flags)
        let custom = try XCTUnwrap(Shortcut(event: key))
        let busy = try XCTUnwrap(Shortcut(event: event("L", kVK_ANSI_L, flags)))
        do {
            let controller = HotKeyController(defaults: defaults) {}
            XCTAssertEqual(controller.label, "⌃⌥P")
            guard HotKey(custom, pressed: {}) != nil, let other = HotKey(busy, pressed: {}) else {
                throw XCTSkip("Test shortcut is already registered by another app.")
            }
            defer { withExtendedLifetime(other) {} }
            XCTAssertTrue(controller.apply(custom))
            XCTAssertTrue(controller.apply(custom))
            XCTAssertFalse(controller.apply(busy))
            XCTAssertTrue(controller.matches(key))
            XCTAssertEqual(controller.label, custom.label)
        }
        let restored = HotKeyController(defaults: defaults) {}
        XCTAssertTrue(restored.matches(key))
        XCTAssertEqual(restored.label, custom.label)
        XCTAssertFalse(restored.matches(try event("p", kVK_ANSI_P, [.control, .option])))
        if HotKey(pressed: {}) != nil {
            XCTAssertTrue(restored.apply(.standard))
            XCTAssertEqual(restored.label, "⌃⌥P")
        }
    }

    @MainActor
    func testRegistrationAndDispatch() throws {
        _ = NSApplication.shared
        let idString = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: idString))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(idString)
        let panel = EditorPanel(store: NoteStore(url: url), defaults: defaults)
        defer {
            panel.orderOut(nil)
            defaults.removePersistentDomain(forName: idString)
        }
        guard let shortcut = HotKey(pressed: { panel.toggle() }) else {
            throw XCTSkip("Quit Pendo or free ⌃⌥P to test shortcut registration.")
        }
        defer { withExtendedLifetime(shortcut) {} }
        var raw: EventRef?
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                                   GetCurrentEventTime(), 0, &raw), noErr)
        let event = try XCTUnwrap(raw)
        defer { ReleaseEvent(event) }
        var id = EventHotKeyID(signature: 0x50454E44, id: 1)
        XCTAssertEqual(SetEventParameter(event, EventParamName(kEventParamDirectObject),
                                         EventParamType(typeEventHotKeyID),
                                         MemoryLayout<EventHotKeyID>.size, &id), noErr)
        XCTAssertEqual(SendEventToEventTarget(event, GetApplicationEventTarget()), noErr)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.firstResponder is NSTextView)
        XCTAssertEqual(SendEventToEventTarget(event, GetApplicationEventTarget()), noErr)
        XCTAssertFalse(panel.isVisible)
    }
}
