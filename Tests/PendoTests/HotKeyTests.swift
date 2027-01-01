import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Pendo

final class HotKeyTests: XCTestCase {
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
