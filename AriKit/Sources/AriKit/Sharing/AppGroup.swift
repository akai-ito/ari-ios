import Foundation

/// What Ito shares with its extensions: the server's address, its token in the group's Keychain,
/// and shares that waited for a connection.
public struct AppGroup: Sendable {
    public let identifier: String

    public init(identifier: String) {
        self.identifier = identifier
    }

    /// The group for the app, from its bundle id, or from the app's own when an extension asks.
    public static func forThisApp(_ bundle: Bundle = .main) -> AppGroup {
        var identifier = bundle.bundleIdentifier ?? "io.github.akai-ito.ari"
        if bundle.bundleURL.pathExtension == "appex", let dot = identifier.lastIndex(of: ".") {
            identifier = String(identifier[..<dot])
        }
        return AppGroup(identifier: "group." + identifier)
    }

    public var defaults: UserDefaults? { UserDefaults(suiteName: identifier) }

    public var address: ServerAddress? {
        get { defaults?.string(forKey: "address").flatMap { try? ServerAddress($0) } }
        nonmutating set { defaults?.set(newValue?.description, forKey: "address") }
    }

    public var tokens: KeychainTokenStore { KeychainTokenStore(accessGroup: identifier) }

    /// Where shares wait while the server can't be reached, one file each.
    public var waitingShares: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)?
            .appending(path: "Shares", directoryHint: .isDirectory)
    }

    /// An Ito for the server the app is paired with, if it is.
    public func ito() -> Ito? {
        guard let address, let token = try? tokens.token(for: address) else { return nil }
        return Ito(address: address, token: token, transport: URLSessionTransport())
    }
}

/// A share kept until it can go: its words, link and attachments' bytes.
public struct WaitingShare: Codable, Sendable {
    public var share: Wire.NewShare
    public var files: [File]

    public struct File: Codable, Sendable {
        public var id: String
        public var name: String
        public var type: String
        public var bytes: Data

        public init(id: String, name: String, type: String, bytes: Data) {
            self.id = id
            self.name = name
            self.type = type
            self.bytes = bytes
        }
    }

    public init(share: Wire.NewShare, files: [File]) {
        self.share = share
        self.files = files
    }

    /// Sends it: its files first, then the share itself. Sending again is safe: both are by id.
    public func send(with ito: Ito) async throws(ItoProblem) {
        for file in files {
            _ = try await ito.putAttachment(
                file.bytes, type: file.type, attachment: file.id, name: file.name)
        }
        _ = try await ito.share(share)
    }

    public func keep(in folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Wire.encode(self) {
            try? data.write(to: folder.appending(path: "\(share.id).json"), options: .atomic)
        }
    }

    /// Sends every share that waited; each that goes is forgotten.
    @concurrent
    public static func sendWaiting(in folder: URL, with ito: Ito) async {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                let waiting = try? Wire.decodeNow(WaitingShare.self, from: data)
            else { continue }
            do {
                try await waiting.send(with: ito)
                try? FileManager.default.removeItem(at: file)
            } catch {
                if error.isTemporary { return }
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
