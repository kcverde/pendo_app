import XCTest
@testable import Pendo

final class NoteStoreTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var url: URL { root.appendingPathComponent("Pendo/Note.md") }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
        }
    }

    func testFirstLaunchRestartAndClear() throws {
        let store = NoteStore(url: url)
        XCTAssertEqual(try store.load(), "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let note = "# Hello 🍃\n\t- café  \n\n"
        try store.save(note)
        let reopened = NoteStore(url: url)
        XCTAssertEqual(try reopened.load(), note)
        try reopened.save("")
        XCTAssertEqual(try NoteStore(url: url).load(), "")
    }

    func testUnreadableNoteIsPreserved() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = Data([0xff, 0xff])
        try bytes.write(to: url)
        let store = NoteStore(url: url)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.save("replacement"))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testStaleWriterCannotOverwriteAnotherEdit() throws {
        let store = NoteStore(url: url)
        _ = try store.load()
        try store.save("first")
        try Data("external edit".utf8).write(to: url)
        XCTAssertThrowsError(try store.save("second"))
        XCTAssertThrowsError(try store.save("first"))
        XCTAssertEqual(try NoteStore(url: url).load(), "external edit")
    }

    func testMissingCustomFileIsNotRecreated() throws {
        let store = NoteStore(url: url, requiresFile: true)
        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try store.save("new"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let copy = try NoteStore.createCopy(at: url, text: "saved")
        try FileManager.default.removeItem(at: url)
        XCTAssertThrowsError(try copy.save("draft"))
        XCTAssertThrowsError(try copy.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testFailedWriteCanBeRetried() throws {
        let store = NoteStore(url: url)
        _ = try store.load()
        try Data().write(to: root)
        XCTAssertThrowsError(try store.save("draft"))
        try FileManager.default.removeItem(at: root)
        try store.save("draft")
        XCTAssertEqual(try NoteStore(url: url).load(), "draft")
    }

    func testConcurrentSavesDetectConflict() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("shared.md")
        try Data("original".utf8).write(to: file)
        let ready = expectation(description: "Both writers read the original")
        ready.expectedFulfillmentCount = 2
        let saved = expectation(description: "Only one save succeeds")
        let conflict = expectation(description: "Other save detects conflict")
        let start = DispatchSemaphore(value: 0)
        for text in ["first", "second"] {
            DispatchQueue.global().async {
                let store = NoteStore(url: file)
                do {
                    _ = try store.load()
                    ready.fulfill()
                    guard start.wait(timeout: .now() + 5) == .success else { return XCTFail("Timed out") }
                    try store.save(text)
                    saved.fulfill()
                } catch NoteStore.Failure.changed {
                    conflict.fulfill()
                } catch {
                    XCTFail(error.localizedDescription)
                }
            }
        }
        wait(for: [ready], timeout: 3)
        start.signal()
        start.signal()
        wait(for: [saved, conflict], timeout: 5)
        XCTAssertTrue(["first", "second"].contains(try String(contentsOf: file, encoding: .utf8)))
    }

    func testLinkedNoteUpdatesTargetAndRejectsRetargeting() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let target = root.appendingPathComponent("target.md")
        let link = root.appendingPathComponent("link.md")
        try Data("original".utf8).write(to: target)
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "target.md")
        let store = NoteStore(url: link, requiresFile: true)
        XCTAssertEqual(try store.load(), "original")
        try store.save("edit")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), "target.md")
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "edit")

        let other = root.appendingPathComponent("other.md")
        try fm.removeItem(at: link)
        try fm.createSymbolicLink(at: link, withDestinationURL: other)
        XCTAssertThrowsError(try NoteStore(url: link).load())
        try Data("edit".utf8).write(to: other)
        XCTAssertThrowsError(try store.save("wrong target"))
        XCTAssertEqual(try String(contentsOf: other, encoding: .utf8), "edit")
    }

    func testCopyNameAndLateCollision() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for invalid in ["", "  ", "..", "../file", "folder/note.md"] {
            XCTAssertThrowsError(try NoteStore.copyDestination(in: root, named: invalid))
        }
        let file = try NoteStore.copyDestination(in: root, named: "Inbox")
        XCTAssertEqual(file.lastPathComponent, "Inbox.md")
        try Data("existing".utf8).write(to: file)
        XCTAssertThrowsError(try NoteStore.copyDestination(in: root, named: "Inbox.md"))
        XCTAssertThrowsError(try NoteStore.createCopy(at: file, text: "draft"))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "existing")
    }
}
