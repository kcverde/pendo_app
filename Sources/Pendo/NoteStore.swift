import Foundation

/// Own one UTF-8 file. Never replace a note we couldn't read or that changed on disk.
final class NoteStore {
    static let defaultURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Pendo/Note.md")

    static func selected(in defaults: UserDefaults) -> NoteStore {
        if let path = defaults.string(forKey: "notePath") {
            return NoteStore(url: URL(fileURLWithPath: path), requiresFile: true)
        }
        return NoteStore(url: defaultURL)
    }

    enum Failure: LocalizedError {
        case unreadable, changed, invalidName, nameTaken

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Pendo couldn't read the saved note."
            case .changed: return "The file changed on disk."
            case .invalidName: return "Enter a filename without a slash."
            case .nameTaken: return "That name is already in use. Choose a different filename."
            }
        }
    }

    let url: URL
    private let requiresFile: Bool
    private var saved: Data?
    private var loadedTarget: URL?

    // A failed refresh invalidates writes, but the last readable text can still be copied.
    var hasReadableCopy: Bool { loadedTarget != nil || saved != nil }

    init(url: URL, requiresFile: Bool = false) {
        self.url = url
        self.requiresFile = requiresFile
    }

    private func read(at target: URL) throws -> Data? {
        do {
            return try Data(contentsOf: target)
        } catch CocoaError.fileReadNoSuchFile where !requiresFile && saved == nil {
            // A dangling link is not an empty slot for a new default note.
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw Failure.unreadable
            }
            return nil
        }
    }

    static func copyDestination(in folder: URL, named filename: String) throws -> URL {
        let name = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
            throw Failure.invalidName
        }
        var destination = folder.appendingPathComponent(name, isDirectory: false)
        if destination.pathExtension.isEmpty { destination.appendPathExtension("md") }
        if FileManager.default.fileExists(atPath: destination.path) ||
            (try? FileManager.default.destinationOfSymbolicLink(atPath: destination.path)) != nil {
            throw Failure.nameTaken
        }
        return destination
    }

    static func createCopy(at destination: URL, text: String) throws -> NoteStore {
        let data = Data(text.utf8)
        try coordinatedWrite(at: destination) { url in
            try data.write(to: url, options: .withoutOverwriting)
        }
        let copy = NoteStore(url: destination, requiresFile: true)
        copy.saved = data
        copy.loadedTarget = destination.resolvingSymlinksInPath()
        return copy
    }

    func load() throws -> String {
        loadedTarget = nil
        let target = url.resolvingSymlinksInPath()
        let data = try read(at: target)
        guard let text = String(data: data ?? Data(), encoding: .utf8) else {
            throw Failure.unreadable
        }
        saved = data
        loadedTarget = target
        return text
    }

    func save(_ text: String) throws {
        guard let target = loadedTarget else { throw Failure.unreadable }
        let data = Data(text.utf8)
        if saved == nil {
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }

        // Check the version and replace the actual file in the same coordinated write.
        try Self.coordinatedWrite(at: target) { destination in
            guard url.resolvingSymlinksInPath() == target,
                  destination.resolvingSymlinksInPath() == target,
                  try read(at: destination) == saved else { throw Failure.changed }
            guard data != saved else { return }
            try data.write(to: destination, options: .atomic)
        }
        saved = data
    }

    private static func coordinatedWrite(at url: URL, _ write: (URL) throws -> Void) throws {
        var error: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { destination in
            result = Result { try write(destination) }
        }
        if let error { throw error }
        guard let result else { throw Failure.unreadable }
        try result.get()
    }
}
