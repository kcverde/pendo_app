import AppKit
import XCTest
@testable import Pendo

final class EditorPanelTests: XCTestCase {
    @MainActor
    func testQuickCaptureAndRestart() throws {
        _ = NSApplication.shared
        let id = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let url = root.appendingPathComponent("Note.md")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }

        let panel = EditorPanel(store: NoteStore(url: url), defaults: defaults)
        defer { panel.orderOut(nil) }
        panel.showEditor()
        panel.contentView?.layoutSubtreeIfNeeded()
        let editor = try XCTUnwrap(panel.firstResponder as? NSTextView)
        XCTAssertGreaterThan(editor.visibleRect.width, 200)
        XCTAssertGreaterThan(editor.visibleRect.height, 60)
        editor.insertText("first 📝", replacementRange: editor.selectedRange())
        let escape = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        panel.sendEvent(escape)
        XCTAssertFalse(panel.isVisible)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "first 📝")

        panel.toggle()
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.firstResponder === editor)
        editor.insertText("\nsecond", replacementRange: editor.selectedRange())
        let deadline = Date().addingTimeInterval(2)
        while try String(contentsOf: url, encoding: .utf8) != editor.string && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), editor.string)
        panel.performClose(nil)
        XCTAssertFalse(panel.isVisible)
        let reopened = EditorPanel(store: NoteStore(url: url), defaults: defaults)
        defer { reopened.orderOut(nil) }
        reopened.showEditor()
        let restored = try XCTUnwrap(reopened.firstResponder as? NSTextView)
        XCTAssertEqual(restored.string, "first 📝\nsecond")
        XCTAssertEqual(restored.selectedRange().location, restored.string.utf16.count)

        try Data("changed elsewhere".utf8).write(to: url)
        restored.insertText("!", replacementRange: restored.selectedRange())
        reopened.performClose(nil)
        XCTAssertTrue(reopened.isVisible)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "changed elsewhere")
    }
}
