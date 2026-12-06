import AriKit
import Foundation
import Observation

/// The Mac's side of Ito: the server it's connected to, the `Sync` that keeps its store current,
/// and the `Session` every window reads, as the phone's. The address and who answered are kept in
/// the defaults; the token only in the Keychain. The Mac keeps no extensions, so the token is the
/// app's alone.
@MainActor
@Observable
final class KumoModel {
    private(set) var sync: Sync?
    private(set) var session: Session?
    /// Who answered at the address, for Settings.
    private(set) var server: Wire.ServerInfo?
    /// The address to suggest on the connect window, such as after the token stopped working.
    private(set) var lastAddress = ""
    /// A pairing link from `ito pair`, opened on the Mac, for the connect window to use.
    var pairing: PairingLink?
    /// Where the main window is.
    var pane = Pane.chat
    /// Where in the main chat to go, from a thing in motion's "What changed".
    var openingPosition: Int?
    /// The reflection open over the main window, if any: a side thread shown as a page.
    var reflecting: String?
    /// Life's day and zoom, shared by Journal and Places.
    let finder = LifeFinder()
    /// Brings the main window forward, opening it again if it was closed: set by the first view
    /// that can, since only SwiftUI can open its windows.
    @ObservationIgnored var showMainWindow: (() -> Void)?

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let transport = URLSessionTransport()
    @ObservationIgnored private var address: ServerAddress?

    init(tokens: any TokenStore = KeychainTokenStore(), defaults: UserDefaults = .standard) {
        self.tokens = tokens
        self.defaults = defaults
        guard let saved = Saved.load(from: defaults) else { return }
        address = saved.address
        lastAddress = saved.address.description
        server = saved.server
        if let token = try? tokens.token(for: saved.address) {
            open(saved.address, token: token)
            sync?.start()
        }
        #if DEBUG
            openDebugPane()
        #endif
    }

    #if DEBUG
        /// `ARI_PANE` opens part of the window (`journal`, `places`, `people`, `made`, or
        /// `reflect`), for checking it.
        private func openDebugPane() {
            switch ProcessInfo.processInfo.environment["ARI_PANE"] {
            case "journal": pane = .journal
            case "places": pane = .places
            case "people": pane = .people
            case "made": pane = .made
            case "reflect": reflect()
            default: break
            }
        }
    #endif

    /// The connect window reached a server that accepted the token or code.
    func connected(_ connection: Connection) {
        pairing = nil
        if let previous = address, previous != connection.address {
            (try? LocalCopy.applicationSupport(for: previous))?.clear()
        }
        try? tokens.save(connection.token, for: connection.address)
        Saved(address: connection.address, server: connection.server).save(to: defaults)
        address = connection.address
        lastAddress = connection.address.description
        server = connection.server
        sync?.close()
        open(connection.address, token: connection.token)
        sync?.start()
        #if DEBUG
            openDebugPane()
        #endif
    }

    /// Back to the connect window, forgetting the token, as when the server stopped accepting it.
    func connectAgain() {
        if let address {
            try? tokens.delete(for: address)
            (try? LocalCopy.applicationSupport(for: address))?.clear()
        }
        AttachmentCache.forThisApp().clear()
        sync?.close()
        sync = nil
        session = nil
        pane = .chat
        reflecting = nil
    }

    /// A link Kumo was opened with: a pairing link from `ito pair`.
    func open(_ url: URL) {
        if let link = Connector.pairing(from: url) { pairing = link }
    }

    /// Asks the server who it is again, so Settings shows what it runs now.
    func refreshServer() {
        guard let address, let ito = sync?.ito else { return }
        Task {
            guard let info = try? await ito.readServer(), info != server else { return }
            server = info
            Saved(address: address, server: info).save(to: defaults)
        }
    }

    /// Starts a reflection: a side thread of its own, shown as a page until you send its first
    /// words, when the server makes the thread.
    func reflect() {
        guard let session else { return }
        reflecting = session.startThread(replyingTo: nil)
    }

    private func open(_ address: ServerAddress, token: Token) {
        let ito = Ito(address: address, token: token, transport: transport)
        let sync = Sync(
            ito: ito, copy: StoreCopy.forServer(address), outbox: Outbox.forServer(address))
        sync.attachmentCache = AttachmentCache.forThisApp()
        self.sync = sync
        session = Session(sync: sync)
    }

    private struct Saved: Codable {
        let address: ServerAddress
        let server: Wire.ServerInfo?

        static func load(from defaults: UserDefaults) -> Saved? {
            defaults.data(forKey: "server").flatMap {
                try? JSONDecoder().decode(Saved.self, from: $0)
            }
        }

        func save(to defaults: UserDefaults) {
            defaults.set(try? JSONEncoder().encode(self), forKey: "server")
        }
    }
}

/// Where the main window is: the main chat, a side thread, or a part of Life.
enum Pane: Hashable {
    case chat
    case thread(String)
    case journal
    case places
    case people
    case made

    /// The side thread on screen, if one is.
    var thread: String? {
        if case .thread(let id) = self { id } else { nil }
    }
}
