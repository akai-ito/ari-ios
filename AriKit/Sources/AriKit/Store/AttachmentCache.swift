import Foundation

/// Photos' and files' bytes kept on this device, by attachment id. An attachment's bytes never
/// change on the server, so whatever is kept here stays right, and what you've seen shows without a
/// connection; the system may clear the folder when space runs low, and they're fetched again.
public struct AttachmentCache: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Caches/Attachments in the app's container.
    public static func forThisApp() -> AttachmentCache {
        AttachmentCache(
            directory: URL.cachesDirectory.appending(
                path: "Attachments", directoryHint: .isDirectory))
    }

    @concurrent
    public func bytes(of attachment: String) async -> Data? {
        try? Data(contentsOf: file(for: attachment))
    }

    @concurrent
    public func keep(_ bytes: Data, for attachment: String) async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? bytes.write(to: file(for: attachment), options: Self.writing)
    }

    /// Forgets every attachment kept, as when you leave the server.
    public func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Your photos and files are personal: readable only once the phone has been unlocked since
    /// it started.
    private static var writing: Data.WritingOptions {
        #if os(iOS)
            [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
            [.atomic]
        #endif
    }

    private func file(for attachment: String) -> URL {
        // Ids are the app's or the server's; anything else is kept out of the path.
        let name = attachment.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return directory.appending(path: name)
    }
}

/// A photo or file you've attached that the server doesn't have yet.
public struct PendingAttachment: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let mediaType: String
    public let bytes: Data

    public init(
        id: String = "att-\(UUID().uuidString.lowercased())", name: String, mediaType: String,
        bytes: Data
    ) {
        self.id = id
        self.name = name
        self.mediaType = mediaType
        self.bytes = bytes
    }

    /// What it'll be once uploaded: an image if it's a photo Kumo can see.
    public var attachment: Wire.Attachment {
        let images = ["image/jpeg", "image/png", "image/gif", "image/webp"]
        let kind: Wire.AttachmentKind =
            images.contains(mediaType)
            ? .image : mediaType.hasPrefix("audio/") ? .recording : .file
        return Wire.Attachment(
            id: id, name: name, mediaType: mediaType, kind: kind, size: bytes.count, at: .now)
    }
}
