import Foundation

/// Messages you sent that the server hasn't taken yet, kept on the device so none is lost to a
/// dropped connection or a closed app. Sending the same id again is safe: the server keeps one.
public struct Outbox: Sendable {
    let file: URL

    public init(directory: URL) {
        file = directory.appending(path: "outbox.json")
    }

    public static func forServer(_ address: ServerAddress) -> Outbox? {
        (try? LocalCopy.applicationSupport(for: address)).map { Outbox(directory: $0.directory) }
    }

    @concurrent
    func load() async -> [Wire.NewMessage] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? Wire.decodeNow([Wire.NewMessage].self, from: data)) ?? []
    }

    @concurrent
    func save(_ waiting: [Wire.NewMessage]) async {
        if waiting.isEmpty {
            try? FileManager.default.removeItem(at: file)
            return
        }
        guard let data = try? Wire.encode(waiting) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}
