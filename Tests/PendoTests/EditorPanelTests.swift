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

extension EditorPanelTests {
    @MainActor
    private func withPanel(_ test: (EditorPanel, NSTextView, URL, UserDefaults) throws -> Void) throws {
        _ = NSApplication.shared
        let id = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: id))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        let url = root.appendingPathComponent("Sample.md")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let panel = EditorPanel(store: NoteStore(url: url), defaults: defaults)
        defer {
            panel.orderOut(nil)
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: root)
        }
        panel.showEditor()
        try test(panel, XCTUnwrap(panel.firstResponder as? NSTextView), url, defaults)
    }

    @MainActor
    func testSelectionAndCopyFeedback() throws {
        try withPanel { panel, editor, url, _ in
            let text = "Keep this 📝"
            editor.insertText(text, replacementRange: editor.selectedRange())
            let controls = try XCTUnwrap(panel.titlebarAccessoryViewControllers.first?.view as? NSStackView)
            let copy = try XCTUnwrap(controls.arrangedSubviews.first { $0.toolTip == "Copy entire note" } as? NSButton)
            XCTAssertTrue(panel.savePendingChanges())
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), text)
            XCTAssertFalse(controls.arrangedSubviews.contains { $0 is NSTextField })
            let pasteboard = NSPasteboard.withUniqueName()
            defer { pasteboard.releaseGlobally() }
            let original = copy.image
            panel.copyNote(to: pasteboard)
            XCTAssertEqual(pasteboard.string(forType: .string), text)
            XCTAssertNotEqual(copy.image, original)
            RunLoop.current.run(until: Date().addingTimeInterval(1.4))
            XCTAssertEqual(copy.image?.accessibilityDescription, original?.accessibilityDescription)

            editor.selectAll(nil)
            panel.performClose(nil)
            panel.showEditor()
            XCTAssertEqual(editor.selectedRange(), NSRange(location: text.utf16.count, length: 0))
            editor.insertText("!", replacementRange: editor.selectedRange())
            panel.performClose(nil)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), text + "!")
        }
    }

    @MainActor
    func testZoomAndPin() throws {
        try withPanel { panel, editor, url, defaults in
            @MainActor func press(_ key: String, flags: NSEvent.ModifierFlags = .command) throws {
                let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: flags, timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, characters: key,
                    charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0))
                XCTAssertTrue(panel.performKeyEquivalent(with: event))
            }
            try press("+", flags: [.command, .numericPad])
            XCTAssertEqual(editor.font?.pointSize, 17)
            try press("0", flags: [.command, .numericPad])
            XCTAssertEqual(editor.font?.pointSize, 16)
            try press("-", flags: [.command, .numericPad])
            XCTAssertEqual(editor.font?.pointSize, 15)
            try press("0")
            try press("+", flags: [.command, .shift])
            XCTAssertEqual(editor.font?.pointSize, 17)
            try press("-")
            try press("-")
            XCTAssertEqual(defaults.integer(forKey: "fontSize"), 15)
            let other = EditorPanel(store: NoteStore(url: url), defaults: defaults)
            defer { other.orderOut(nil) }
            other.showEditor()
            XCTAssertEqual((other.firstResponder as? NSTextView)?.font?.pointSize, 15)
            XCTAssertTrue(panel.isVisible)
            panel.showEditor()
            try press("0")
            XCTAssertEqual(editor.font?.pointSize, 16)

            let controls = try XCTUnwrap(panel.titlebarAccessoryViewControllers.first?.view as? NSStackView)
            let pin = try XCTUnwrap(controls.arrangedSubviews.first { $0.toolTip?.hasPrefix("Unpin") == true } as? NSButton)
            pin.performClick(nil)
            XCTAssertEqual(defaults.object(forKey: "pinned") as? Bool, false)
            editor.insertText("pending", replacementRange: editor.selectedRange())
            other.showEditor()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            XCTAssertFalse(panel.isVisible)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "pending")
        }
    }

    @MainActor
    func testFileSwitching() throws {
        try withPanel { panel, editor, url, defaults in
            let other = url.deletingLastPathComponent().appendingPathComponent("Other.md")
            let copy = url.deletingLastPathComponent().appendingPathComponent("Copy.md")
            try Data("existing".utf8).write(to: other)
            editor.insertText("original", replacementRange: editor.selectedRange())
            panel.switchNote(to: other)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "original")
            XCTAssertEqual(editor.string, "existing")
            XCTAssertFalse(editor.undoManager?.canUndo ?? false)
            XCTAssertEqual(NoteStore.selected(in: defaults).url, other)
            editor.insertText("!", replacementRange: editor.selectedRange())
            panel.switchNote(to: copy, copy: true)
            XCTAssertEqual(try NoteStore.selected(in: defaults).load(), "existing!")
            editor.insertText("?", replacementRange: editor.selectedRange())
            panel.performClose(nil)
            XCTAssertEqual(try String(contentsOf: other, encoding: .utf8), "existing!")
            XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "existing!?")
            try Data("external".utf8).write(to: copy)
            panel.showEditor()
            XCTAssertEqual(editor.string, "external")
            try Data([0xff]).write(to: other)
            panel.switchNote(to: other)
            panel.switchNote(to: other, copy: true)
            XCTAssertEqual(try Data(contentsOf: other), Data([0xff]))
            XCTAssertEqual(NoteStore.selected(in: defaults).url, copy)
            XCTAssertEqual(editor.string, "external")
            editor.insertText(" draft", replacementRange: editor.selectedRange())
            try Data("conflict".utf8).write(to: copy)
            panel.switchNote(to: url)
            XCTAssertEqual(editor.string, "external draft")
            XCTAssertEqual(NoteStore.selected(in: defaults).url, copy)
            XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "conflict")
            panel.switchNote(to: other, copy: true)
            XCTAssertFalse(panel.savePendingChanges())
            XCTAssertEqual(try Data(contentsOf: other), Data([0xff]))
            let rescue = url.deletingLastPathComponent().appendingPathComponent("Rescue.md")
            panel.switchNote(to: rescue, copy: true)
            XCTAssertTrue(panel.savePendingChanges())
            XCTAssertEqual(try NoteStore.selected(in: defaults).load(), "external draft")
            XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "conflict")
        }
    }

    @MainActor
    func testRescueAfterMoveOrUnreadableRefresh() throws {
        try withPanel { panel, editor, url, defaults in
            let folder = url.deletingLastPathComponent()
            let moved = folder.appendingPathComponent("Moved.md")
            let copy = folder.appendingPathComponent("Rescued.md")
            let restored = folder.appendingPathComponent("Restored.md")
            editor.insertText("keep 📝", replacementRange: editor.selectedRange())
            panel.performClose(nil)
            try FileManager.default.moveItem(at: url, to: moved)
            panel.showEditor()
            XCTAssertFalse(editor.isEditable)
            XCTAssertEqual(editor.string, "keep 📝")
            panel.switchNote(to: copy, copy: true)
            XCTAssertTrue(editor.isEditable)
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
            XCTAssertEqual(try NoteStore.selected(in: defaults).load(), "keep 📝")
            editor.insertText("!", replacementRange: editor.selectedRange())
            panel.performClose(nil)
            try Data([0xff]).write(to: copy)
            panel.showEditor()
            XCTAssertFalse(editor.isEditable)
            panel.switchNote(to: restored, copy: true)
            XCTAssertEqual(try Data(contentsOf: copy), Data([0xff]))
            XCTAssertEqual(try String(contentsOf: moved, encoding: .utf8), "keep 📝")
            XCTAssertEqual(try String(contentsOf: restored, encoding: .utf8), "keep 📝!")
        }
    }

    @MainActor
    func testNoBlankCopyAfterFailedFirstLoad() throws {
        try withPanel { _, _, url, defaults in
            try Data([0xff]).write(to: url)
            let panel = EditorPanel(store: NoteStore(url: url), defaults: defaults)
            defer { panel.orderOut(nil) }
            let copy = url.deletingLastPathComponent().appendingPathComponent("Empty.md")
            panel.saveNoteAs()
            XCTAssertNil(panel.attachedSheet)
            panel.switchNote(to: copy, copy: true)
            XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
            XCTAssertEqual(try Data(contentsOf: url), Data([0xff]))
        }
    }

    @MainActor
    func testSwitchWarningsClearButSaveFailuresStayVisible() throws {
        try withPanel { panel, editor, url, _ in
            let stack = try XCTUnwrap(panel.contentView as? NSStackView)
            let warning = try XCTUnwrap(stack.arrangedSubviews.compactMap { $0 as? NSTextField }.first)
            let missing = url.deletingLastPathComponent().appendingPathComponent("Missing.md")
            let save = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1))
            panel.switchNote(to: missing)
            XCTAssertFalse(warning.isHidden)
            XCTAssertTrue(panel.performKeyEquivalent(with: save))
            XCTAssertTrue(warning.isHidden)
            panel.switchNote(to: missing)
            XCTAssertFalse(warning.isHidden)
            panel.performClose(nil)
            panel.showEditor()
            XCTAssertTrue(warning.isHidden)

            editor.insertText("draft", replacementRange: editor.selectedRange())
            try Data("external".utf8).write(to: url)
            XCTAssertTrue(panel.performKeyEquivalent(with: save))
            XCTAssertFalse(warning.isHidden)
            panel.performClose(nil)
            XCTAssertTrue(panel.isVisible)
            XCTAssertFalse(warning.isHidden)
            XCTAssertEqual(editor.string, "draft")
        }
    }
}
