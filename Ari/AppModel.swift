import AriKit
import Foundation
import Observation
import UIKit
import UserNotifications

/// The server Ari is connected to, if any, and its session. The address and who answered are kept
/// in the defaults; the token only ever in the Keychain.
@Observable
final class AppModel {
    private(set) var session: Session?
    /// Big files on their way, such as a recorded conversation, carried by iOS in the background.
    private(set) var uploads: BigUploads?
    /// The address to suggest on the connect screen, such as after the token stopped working.
    private(set) var lastAddress: String = ""
    /// Who answered at the address: the server's name, version and protocol, for Settings.
    private(set) var server: ServerInfo?
    /// Whether Ari tells you when it's done or needs you: you allowed it, and haven't turned it off.
    private(set) var notificationsOn = false
    /// Why iOS wouldn't register for notifications, such as a build without the push entitlement.
    private(set) var notificationProblem: String?
    /// Whether Ari may still offer notifications: never asked, never answered.
    private(set) var offersNotifications = false
    /// A reply to open the conversation at, from a tapped notification.
    var opening: MessageID?
    /// Where in the chat to go, from a thing in motion's "What changed".
    var openingPosition: Int?
    /// A side thread to open, from a tapped notification about it.
    var openingThread: ThreadID?
    /// Whether to open straight into a takeover, from a tapped notification that Kumo needs your
    /// hand.
    var openingTakeover = false
    /// Kumo's hands on the web, following the session's browser.
    private(set) var hands: Hands?
    /// Whether you're reading the chat here: Ari in front, on the Chat tab. Its notifications then
    /// show no banner.
    private(set) var isLooking = false
    /// A pairing link from `ito pair`'s QR code, opened from the Camera or another app, for the
    /// connect screen to use.
    var pairing: PairingLink?

    @ObservationIgnored let notifications = NotificationStore.forThisApp()
    /// Where you go, as a trail for the box, once you allow Always and Precise Location. Made at
    /// launch, so a visit that relaunches Ito in the background is heard.
    let places: PlacesCollector
    /// Where the phone roughly is, for the box: its time zone, and its town once you allow it.
    let whereabouts: WhereaboutsReporter
    /// Your past places, from where and when your photos were taken.
    let photoSeeding = PhotoSeeding()
    /// Whether to show places' first-run ask: once, until you've answered it.
    private(set) var asksPlaces = false
    /// Whether you've answered places' first-run ask, either way.
    private(set) var answeredPlacesAsk = false
    /// Whether you closed the Desk's offer to show the weather, so it doesn't come back.
    private(set) var declinedWeather = false
    @ObservationIgnored private var pushToken: String?

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var address: ServerAddress?

    /// Shared with the extensions: on the iPhone, the share extension reads the address and token.
    @ObservationIgnored private let group = AppGroup.forThisApp()

    /// iOS carries the trail to the box in this background session, one for the app's whole life.
    @ObservationIgnored private let trailCarrier: BackgroundTrailCarrier

    init(tokens: (any TokenStore)? = nil, defaults: UserDefaults = .standard) {
        let appGroup = AppGroup.forThisApp()
        self.tokens = tokens ?? appGroup.tokens
        self.defaults = defaults
        trailCarrier = BackgroundTrailCarrier(identifier: appGroup.identifier + ".places")
        let queue =
            (try? TrailQueue.applicationSupport())
            ?? TrailQueue(
                directory: FileManager.default.temporaryDirectory.appending(path: "Trail"))
        let uploads = TrailUploads(queue: queue, carrier: trailCarrier, defaults: defaults)
        trailCarrier.uploads = uploads
        places = PlacesCollector(uploads: uploads, log: try? LiveLog.applicationSupport())
        whereabouts = WhereaboutsReporter(places: places)
        declinedWeather = defaults.bool(forKey: "declinedWeather")
        answeredPlacesAsk = defaults.bool(forKey: "placesOffered")
        let notifications = notifications
        whereabouts.report = { [weak self] place in
            self?.session?.report(place, device: notifications.deviceID)
        }
        #if DEBUG
            // The Desk's stills: a server of samples in place of yours.
            if let still = DeskStills.server {
                address = DeskStills.address
                // With places' ask on cue, the weather's offer follows it as it would for you.
                declinedWeather = !DebugScript.asksPlaces
                LeadName.remember("Kumo")
                session = Session(
                    address: DeskStills.address, token: DeskStills.token,
                    outbox: OutboxStore(
                        directory: FileManager.default.temporaryDirectory.appending(path: "Stills")),
                    transport: still)
                return
            }
        #endif
        guard let saved = Saved.load(from: defaults) else { return }
        group.address = saved.address
        address = saved.address
        lastAddress = saved.address.description
        server = saved.server
        if let server = saved.server { LeadName.remember(server.lead.name) }
        if let token = try? self.tokens.token(for: saved.address) {
            session = Self.session(at: saved.address, token: token)
            makeUploads(at: saved.address, token: token)
            attachHands()
            places.uploads.client = ItoClient(
                address: saved.address, token: token, transport: URLSessionTransport())
        }
    }

    /// The connect screen reached a server that accepted the token.
    func connected(_ connection: Connection) {
        pairing = nil
        // Another server: what Ari kept of the last one goes.
        if let previous = address, previous != connection.address {
            forgetCopy(of: previous, session: session)
        }
        try? tokens.save(connection.token, for: connection.address)
        Saved(address: connection.address, server: connection.server).save(to: defaults)
        group.address = connection.address
        address = connection.address
        lastAddress = connection.address.description
        server = connection.server
        LeadName.remember(connection.server.lead.name)
        if let previous = session, previous.address != connection.address {
            forgetDevice(at: previous.address)
        }
        session?.close()
        session = Self.session(at: connection.address, token: connection.token)
        makeUploads(at: connection.address, token: connection.token)
        attachHands()
        session?.start()
        registerDevice()
        whereabouts.reset()
        places.uploads.client = ItoClient(
            address: connection.address, token: connection.token, transport: URLSessionTransport())
        Task { await places.uploads.send() }
    }

    // MARK: - Places

    /// Once connected, places' first-run ask shows, once, unless places are already on.
    func offerPlaces() {
        #if DEBUG
            if DebugScript.asksPlaces {
                asksPlaces = true
                return
            }
            if DeskStills.server != nil { return }
        #endif
        guard !answeredPlacesAsk, !places.access.isEnough else { return }
        asksPlaces = true
    }

    /// You answered places' first-run ask, either way: Settings › Places can ask again.
    func answeredPlaces() {
        asksPlaces = false
        answeredPlacesAsk = true
        defaults.set(true, forKey: "placesOffered")
    }

    /// Where places' first-run ask stands, for the Desk's weather offer, which waits on it.
    var placesAsk: DeskReading.PlacesAsk {
        asksPlaces ? .showing : answeredPlacesAsk ? .answered : .notYet
    }

    /// Ito is in front: what the trail has waiting goes, and a photo seeding cut short carries on.
    func sendTrail() {
        Task { await places.uploads.send() }
        photoSeeding.resumeIfStopped(with: places.uploads.client)
    }

    func seedFromPhotos() {
        photoSeeding.start(with: places.uploads.client)
    }

    /// Deletes days of places, here and on the box. What's waiting on the phone goes first, so it
    /// never leaves; the box is asked next. The answer is a line for Settings when the box couldn't
    /// be reached.
    func forgetPlaces(from: Date, to: Date) async -> String? {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: from)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        try? places.uploads.queue.remove(from: start, to: end)
        places.uploads.added()
        let first = Self.day(from)
        let last = Self.day(to)
        return await forgetOnBox(first == last ? .day(first) : .range(from: first, to: last))
    }

    func forgetPlaces(_ forget: ForgetLocation) async -> String? {
        if forget == .everything {
            places.uploads.queue.removeAll()
            places.uploads.added()
        }
        return await forgetOnBox(forget)
    }

    private func forgetOnBox(_ forget: ForgetLocation) async -> String? {
        guard let client = places.uploads.client else {
            return "Deleted what was waiting on this phone. Connect to your box to delete it there."
        }
        do throws(RequestError) {
            try await client.forgetLocation(forget)
            return "Deleted."
        } catch {
            return
                "Deleted what was waiting on this phone, but your box didn't answer: \(error.plainWords). Try again to delete it there."
        }
    }

    /// A local day as the box reads it: `2026-11-28`.
    private static func day(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// You closed the Desk's offer to show the weather: it doesn't come back. Settings can still
    /// allow rough location.
    func declineWeather() {
        declinedWeather = true
        defaults.set(true, forKey: "declinedWeather")
    }

    /// A link Ari was opened with: a pairing link, or a thread to open, from the share sheet's
    /// Open the thread.
    func open(_ url: URL) {
        if let thread = ThreadLink.thread(from: url) {
            openingThread = thread
            return
        }
        guard let link = Connector.pairing(from: url) else { return }
        pairing = PairingLink(address: link.address, code: link.code)
    }

    /// Whether the share inbox is being sent to, so coming back to Ari twice doesn't send it twice
    /// at once.
    @ObservationIgnored private var sendingShares = false

    /// Shares the share extension couldn't send, as when the phone was offline: they go now, in
    /// the order you shared them. Shares go to the server's share inbox, which puts each in its
    /// thread; a recording, shared before the inbox or carried in chunks, goes as a message.
    func collectShares() {
        if let outbox = group.shareOutbox(), !outbox.isEmpty, !sendingShares, let client = client()
        {
            sendingShares = true
            Task {
                _ = await ShareDelivery.deliver(outbox, with: client)
                sendingShares = false
            }
        }
        guard let session, let shares = group.shares() else { return }
        for attachment in shares.attachments() {
            session.attach(attachment)
            shares.removeAttachment(attachment.id)
        }
        for message in (try? shares.load()) ?? [] {
            session.send(message.text, id: message.id, attachments: message.attachments ?? [])
            try? shares.remove(message.id)
        }
    }

    // MARK: - Big uploads

    /// iOS carries Ari's own big uploads in this background session, one for the app's whole life:
    /// two sessions with the same name in one process don't work.
    @ObservationIgnored private lazy var carrier = BackgroundChunkCarrier(
        identifier: group.identifier + ".uploads.app", sharedContainer: group.identifier)
    /// Sessions iOS woke Ari for that the share extension started, until their events are handled.
    @ObservationIgnored private var wokenCarriers: [String: BackgroundChunkCarrier] = [:]

    private func makeUploads(at address: ServerAddress, token: Token) {
        let store =
            BigUploadStore.shared(group)
            ?? BigUploadStore(
                directory: FileManager.default.temporaryDirectory.appending(path: "Uploads"))
        let client = ItoClient(address: address, token: token, transport: URLSessionTransport())
        let made = BigUploads(store: store, client: client, carrier: carrier)
        carrier.uploads = made
        made.changed = { [weak self] upload in self?.session?.bigUploadChanged(upload) }
        session?.bigUploads = made
        uploads = made
    }

    /// Ari is in front: big uploads that stopped carry on, and recordings shared from Voice Memos
    /// or Files show in the chat with their messages, which go once they're up.
    func resumeUploads() {
        guard let uploads, let session else { return }
        Task { await uploads.resume() }
        for upload in uploads.uploads.values
        where upload.carriedBy == "share" && !upload.messageSent {
            guard let message = upload.message else { continue }
            session.bigUploadChanged(upload)
            session.send(message.text, id: message.id, attachments: message.attachments ?? [])
        }
    }

    func pauseUploads() {
        uploads?.pause()
    }

    /// iOS woke Ari because a background upload has news: Ari's own, or one the share extension
    /// started. `done` goes back to iOS once it's all handled.
    func handleUploadEvents(_ identifier: String, done: @escaping () -> Void) {
        if identifier == trailCarrier.identifier {
            trailCarrier.whenEventsAreHandled(done)
            return
        }
        guard uploads != nil else { return done() }
        if identifier == carrier.identifier {
            carrier.whenEventsAreHandled(done)
            return
        }
        let woken = BackgroundChunkCarrier(
            identifier: identifier, sharedContainer: group.identifier)
        woken.uploads = uploads
        wokenCarriers[identifier] = woken
        woken.whenEventsAreHandled { [weak self] in
            self?.wokenCarriers[identifier] = nil
            done()
        }
    }

    /// A client for the server Ari is connected to, for calls outside the conversation, such as
    /// Settings' capabilities.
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

    /// Asks the server who it is again, so Settings shows what it runs now rather than what it ran
    /// when you first connected.
    func refreshServer() {
        guard let address, let client = client() else { return }
        Task {
            guard let info = try? await client.server(), info != server else { return }
            server = info
            LeadName.remember(info.lead.name)
            Saved(address: address, server: info).save(to: defaults)
        }
    }

    /// Back to the connect screen, forgetting the token, as when the server stopped accepting it.
    func connectAgain() {
        if let address {
            forgetDevice(at: address)
            try? tokens.delete(for: address)
            forgetCopy(of: address, session: session)
        }
        group.address = nil
        session?.close()
        session = nil
        hands = nil
        // The trail waits on the phone for whichever box comes next.
        places.uploads.client = nil
    }

    /// Kumo's hands for the session, fed from its stream.
    private func attachHands() {
        guard let session, let client = client() else {
            hands = nil
            return
        }
        let hands = Hands(backend: client)
        session.hands = hands
        self.hands = hands
    }

    // MARK: - Notifications

    /// At launch: if you turned notifications on and still allow them, register again, so a new
    /// push token or a 30-day-old key reaches the server.
    func restoreNotifications() {
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            let allowed = settings.authorizationStatus == .authorized
            notificationsOn = allowed && defaults.bool(forKey: "notifications")
            offersNotifications =
                settings.authorizationStatus == .notDetermined
                && !defaults.bool(forKey: "notificationsOffered")
            if notificationsOn { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    /// You said yes to notifications: ask iOS, then register with the push service. Returns
    /// whether iOS allows them.
    @discardableResult
    func turnOnNotifications() async -> Bool {
        defaults.set(true, forKey: "notificationsOffered")
        offersNotifications = false
        let center = UNUserNotificationCenter.current()
        let allowed =
            (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        defaults.set(allowed, forKey: "notifications")
        notificationsOn = allowed
        if allowed { UIApplication.shared.registerForRemoteNotifications() }
        return allowed
    }

    /// Not now: Ari doesn't offer again; Settings can still turn them on.
    func declineNotifications() {
        defaults.set(true, forKey: "notificationsOffered")
        offersNotifications = false
    }

    /// You turned notifications off: the server forgets this device and its key goes.
    func turnOffNotifications() {
        defaults.set(false, forKey: "notifications")
        notificationsOn = false
        session?.unregister(device: notifications.deviceID)
        notifications.forgetKeys()
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    /// You left the server at `address`: it forgets this device, so it stops sending notifications
    /// here. Straight to the server rather than through the session, which closes at once.
    private func forgetDevice(at address: ServerAddress) {
        guard notificationsOn, let token = try? tokens.token(for: address) else { return }
        let client = ItoClient(address: address, token: token, transport: URLSessionTransport())
        let device = notifications.deviceID
        Task { try? await client.removeDevice(device) }
    }

    /// The push service gave this device its token.
    func didRegister(token: Data) {
        notificationProblem = nil
        pushToken = token.map { String(format: "%02x", $0) }.joined()
        registerDevice()
    }

    /// iOS wouldn't register for notifications. Settings says why, rather than nothing arriving.
    func failedToRegister(_ error: any Error) {
        notificationProblem = error.localizedDescription
    }

    /// You started or stopped reading the chat here. The server notifies every message whatever
    /// you're doing; this only decides whether one shows as a banner while Ari is in front.
    func setLooking(_ looking: Bool) {
        isLooking = looking
    }

    /// An answer given from a notification: it goes at once, even with Ari in the background.
    func answer(fromNotification text: String, in thread: ThreadID? = nil) async {
        guard let session else { return }
        await session.sendFromNotification(text, in: thread)
    }

    private func registerDevice() {
        guard notificationsOn, let pushToken, let session else { return }
        let registration = RegisterDevice(
            apnsToken: pushToken, environment: Self.pushEnvironment,
            notificationKey: notifications.currentKey().key)
        session.register(device: notifications.deviceID, registration)
    }

    /// Builds from Xcode talk to Apple's sandbox push service, and say so in their provisioning
    /// profile; TestFlight and App Store builds have none, and use production.
    private static let pushEnvironment: PushEnvironment = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
            let data = try? Data(contentsOf: url),
            let text = String(data: data, encoding: .isoLatin1),
            let key = text.range(of: "<key>aps-environment</key>")
        else { return .production }
        return text[key.upperBound...].prefix(80).contains("development") ? .sandbox : .production
    }()

    /// You left the server at `address`, or the token stopped working: the copy Ari kept to read
    /// offline goes, photos and all, once the session has written its last.
    private func forgetCopy(of address: ServerAddress, session: Session?) {
        let copies = try? LocalCopy.applicationSupport(for: address)
        Task {
            await session?.forgetCopy()
            copies?.clear()
            AttachmentCache.forThisApp().clear()
        }
    }

    private static func session(at address: ServerAddress, token: Token) -> Session {
        let outbox =
            (try? OutboxStore.applicationSupport(for: address))
            ?? OutboxStore(
                directory: FileManager.default.temporaryDirectory.appending(path: "Outbox"))
        #if DEBUG
            let network: any NetworkPath =
                DebugScript.offlineAfter.map { DebugScript.LosingNetwork(after: $0) }
                ?? SystemNetworkPath()
        #else
            let network = SystemNetworkPath()
        #endif
        // What you've read, kept to show at once on the next launch and without a connection.
        return Session(
            address: address, token: token, outbox: outbox, cache: .forThisApp(),
            copies: try? LocalCopy.applicationSupport(for: address), network: network)
    }

    private struct Saved: Codable {
        let address: ServerAddress
        /// `nil` when an older Ari saved it in a shape this one can't read, such as before a field
        /// was renamed: the address and token still connect, and coming on screen asks again.
        let server: ServerInfo?

        init(address: ServerAddress, server: ServerInfo) {
            self.address = address
            self.server = server
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            address = try container.decode(ServerAddress.self, forKey: .address)
            server = try? container.decode(ServerInfo.self, forKey: .server)
        }

        enum CodingKeys: String, CodingKey {
            case address, server
        }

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
