import AriKit
import Foundation
import Observation

/// The Mac's side of Ito: the box it's connected to, its session, and what every window shares.
/// The address and who answered are kept in the defaults; the token only in the Keychain. The Mac
/// keeps no extensions, so the token is the app's alone.
@MainActor
@Observable
final class KumoModel {
    private(set) var session: Session?
    /// Who answered at the address, for Settings.
    private(set) var server: ServerInfo?
    /// The address to suggest on the connect window, such as after the token stopped working.
    private(set) var lastAddress = ""
    /// A pairing link from `ito pair`, opened on the Mac, for the connect window to use.
    var pairing: PairingLink?
    /// What the windows read: places, people, memory, what's in motion, the made pages, the dream.
    private(set) var stores: Stores?
    /// Where the main window is.
    var pane = Pane.chat
    /// Where in the main chat to go, from a thing in motion's "What changed".
    var openingPosition: Int?
    /// The reflection open over the main window, if any: a side thread shown as a page.
    var reflecting: ThreadID?
    /// Brings the main window forward, opening it again if it was closed: set by the first view
    /// that can, since only SwiftUI can open its windows.
    @ObservationIgnored var showMainWindow: (() -> Void)?

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var address: ServerAddress?

    init(tokens: any TokenStore = KeychainTokenStore(), defaults: UserDefaults = .standard) {
        self.tokens = tokens
        self.defaults = defaults
        #if DEBUG
            // The phone's samples, with no server: `ARI_STILL` names the moment.
            if let still = DeskStills.server {
                address = DeskStills.address
                LeadName.remember("Kumo")
                use(
                    Session(
                        address: DeskStills.address, token: DeskStills.token,
                        outbox: OutboxStore(
                            directory: FileManager.default.temporaryDirectory.appending(
                                path: "Stills")),
                        transport: still),
                    client: ItoClient(
                        address: DeskStills.address, token: DeskStills.token, transport: still))
                openDebugPane()
                return
            }
        #endif
        guard let saved = Saved.load(from: defaults) else { return }
        address = saved.address
        lastAddress = saved.address.description
        server = saved.server
        if let server = saved.server { LeadName.remember(server.lead.name) }
        if let token = try? tokens.token(for: saved.address) {
            open(saved.address, token: token)
        }
        #if DEBUG
            openDebugPane()
        #endif
    }

    #if DEBUG
        /// `ARI_PANE` opens part of the window (`journal`, `places`, `people`, `made`, or
        /// `reflect`), for checking it against its still.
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

    /// The connect window reached a box that accepted the token or code.
    func connected(_ connection: Connection) {
        pairing = nil
        if let previous = address, previous != connection.address {
            Self.forgetCopy(of: previous, session: session)
        }
        try? tokens.save(connection.token, for: connection.address)
        Saved(address: connection.address, server: connection.server).save(to: defaults)
        address = connection.address
        lastAddress = connection.address.description
        server = connection.server
        LeadName.remember(connection.server.lead.name)
        session?.close()
        open(connection.address, token: connection.token)
        session?.start()
        #if DEBUG
            openDebugPane()
        #endif
    }

    /// Back to the connect window, forgetting the token, as when the box stopped accepting it.
    func connectAgain() {
        if let address {
            try? tokens.delete(for: address)
            Self.forgetCopy(of: address, session: session)
        }
        session?.close()
        session = nil
        stores = nil
        pane = .chat
        reflecting = nil
    }

    /// A link Kumo was opened with: a pairing link from `ito pair`, or a thread to open.
    func open(_ url: URL) {
        if let thread = ThreadLink.thread(from: url) {
            pane = .thread(thread)
            return
        }
        guard let link = Connector.pairing(from: url) else { return }
        pairing = PairingLink(address: link.address, code: link.code)
    }

    /// Asks the box who it is again, so Settings shows what it runs now.
    func refreshServer() {
        guard let address, let client = client() else { return }
        Task {
            guard let info = try? await client.server(), info != server else { return }
            server = info
            LeadName.remember(info.lead.name)
            Saved(address: address, server: info).save(to: defaults)
        }
    }

    /// A client for the box, for what isn't the conversation.
    func client() -> ItoClient? {
        #if DEBUG
            if let still = DeskStills.server {
                return ItoClient(
                    address: DeskStills.address, token: DeskStills.token, transport: still)
            }
        #endif
        guard let address, let token = try? tokens.token(for: address) else { return nil }
        return ItoClient(
            address: address, token: token, transport: URLSessionTransport(),
            copies: try? LocalCopy.applicationSupport(for: address))
    }

    /// Starts a reflection: a side thread of its own, shown as a page until you send its first
    /// words, when the box names it.
    func reflect() {
        guard let session else { return }
        reflecting = session.startThread(replyingTo: nil)
    }

    private func open(_ address: ServerAddress, token: Token) {
        let outbox =
            (try? OutboxStore.applicationSupport(for: address))
            ?? OutboxStore(
                directory: FileManager.default.temporaryDirectory.appending(path: "Outbox"))
        let copies = try? LocalCopy.applicationSupport(for: address)
        use(
            Session(
                address: address, token: token, outbox: outbox, cache: .forThisApp(),
                copies: copies),
            client: ItoClient(
                address: address, token: token, transport: URLSessionTransport(), copies: copies))
    }

    private func use(_ session: Session, client: ItoClient) {
        self.session = session
        let stores = Stores(session: session, client: client)
        self.stores = stores
        Task { await stores.refresh() }
    }

    /// You left the box, or its token stopped working: the copy kept to read offline goes.
    private static func forgetCopy(of address: ServerAddress, session: Session?) {
        let copies = try? LocalCopy.applicationSupport(for: address)
        Task {
            await session?.forgetCopy()
            copies?.clear()
            AttachmentCache.forThisApp().clear()
        }
    }

    private struct Saved: Codable {
        let address: ServerAddress
        let server: ServerInfo?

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
    case thread(ThreadID)
    case journal
    case places
    case people
    case made

    /// The side thread on screen, if one is.
    var thread: ThreadID? {
        if case .thread(let id) = self { id } else { nil }
    }
}

/// What the windows read besides the conversation, made once for the session, as the phone's main
/// view makes them. Each follows the session's stream where the phone's do.
@MainActor
final class Stores {
    let places: LifePlaces
    let people: LifePeople
    let summaries: LifeSummaries
    let search = LifeSearch()
    let memory: Memory
    let motions: Motions
    let made: MadePages
    let dreams: Dreams
    let understanding: UnderstandingYou
    let hands: Hands
    /// Life's day and zoom, shared by Journal and Places.
    let finder = LifeFinder()

    init(session: Session, client: ItoClient) {
        places = LifePlaces(client: client)
        people = LifePeople(client: client)
        summaries = LifeSummaries(client: client)
        search.source = ServerSearch(client: client)
        memory = Memory(client: client)
        motions = Motions(client: client)
        made = MadePages(client: client)
        dreams = Dreams(client: client)
        understanding = UnderstandingYou(client: client)
        hands = Hands(backend: client)
        session.motions = motions
        session.made = made
        session.dreams = dreams
        session.understanding = understanding
        session.hands = hands
    }

    /// Everything once, when the session starts: what was kept on the device first, read away
    /// from the main thread, then the server's answers.
    func refresh() async {
        async let keptMotions: Void = motions.restore()
        async let keptMade: Void = made.restore()
        async let keptMemory: Void = memory.restore()
        async let keptPeople: Void = people.restore()
        async let keptSummaries: Void = summaries.restore()
        _ = await (keptMotions, keptMade, keptMemory, keptPeople, keptSummaries)
        async let motions: Void = motions.refresh()
        async let made: Void = made.refresh()
        async let dreams: Void = dreams.refresh()
        async let memory: Void = memory.refresh()
        async let people: Void = people.refresh()
        _ = await (motions, made, dreams, memory, people)
    }
}
