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
}
