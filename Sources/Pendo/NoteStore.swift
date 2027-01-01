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
        case unreadable, changed

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Pendo couldn't read the saved note."
            case .changed: return "The file changed on disk."
            }
        }
    }

    let url: URL
    private let requiresFile: Bool
    private var saved: Data?
    private var loaded = false

    init(url: URL, requiresFile: Bool = false) {
        self.url = url
        self.requiresFile = requiresFile
    }

    private func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile where !requiresFile && saved == nil {
            return nil
        }
    }

    static func createCopy(at destination: URL, text: String) throws -> NoteStore {
        let data = Data(text.utf8)
        try data.write(to: destination, options: .withoutOverwriting)
        let copy = NoteStore(url: destination, requiresFile: true)
        copy.saved = data
        copy.loaded = true
        return copy
    }

    func load() throws -> String {
        loaded = false
        let data = try read()
        guard let text = String(data: data ?? Data(), encoding: .utf8) else {
            throw Failure.unreadable
        }
        saved = data
        loaded = true
        return text
    }

    func save(_ text: String) throws {
        guard loaded else { throw Failure.unreadable }
        let data = Data(text.utf8)
        guard try read() == saved else { throw Failure.changed }
        guard data != saved else { return }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try data.write(to: url, options: .atomic)
        saved = data
    }
}
