import Foundation

/// Own one UTF-8 file. Never replace a note we couldn't read or that changed on disk.
final class NoteStore {
    enum Failure: LocalizedError {
        case unreadable, changed

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Pendo couldn't read the saved note."
            case .changed: return "The note changed on disk. Copy your draft before reopening Pendo."
            }
        }
    }

    let url: URL
    private var saved: Data?
    private var loaded = false

    init(url: URL) {
        self.url = url
    }

    private func read() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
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
