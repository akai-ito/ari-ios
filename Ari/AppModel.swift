import AriKit
import Foundation
import Observation
import UIKit
import UserNotifications

/// The app's connection to its server: the address and token it keeps, and the ``Sync`` that keeps
/// the store current while it's connected.
@MainActor
@Observable
final class AppModel {
    private(set) var sync: Sync?
    /// What the screens ask of the server and the store, through ``sync``: the chat, the Desk, Life.
    private(set) var session: Session?
    /// A pairing link opened from the Camera or a QR code, to pair with at once.
    var pairing: PairingLink?
    private(set) var lastAddress: String
    /// Ito is on screen: notifications about what it already shows stay in the list.
    var isLooking = false
    /// A thread a notification opened, for the chat to show.
    var opening: String?
    /// A page of memory Spotlight opened, for Life to show.
    var openingPage: String?
    /// Where in the chat to go, from a thing in motion's "What changed".
    var openingPosition: Int?
    /// Whether Ari may offer to tell you when Kumo's done: until you've answered, once.
    private(set) var offersNotifications = false
    /// Whether Ari tells you when it's done or needs you: you allowed it, and haven't turned it off.
    private(set) var notificationsOn = false
    /// Why iOS wouldn't register for notifications, such as a build without the push entitlement.
    var notificationProblem: String?
    /// The server's name and version, once read.
    private(set) var server: Wire.ServerInfo?

    /// Where you've been, sent to the server in batches: visits and big moves always, live GPS
    /// only while you're on the move.
    let places: PlacesCollector
    /// Where the phone roughly is, for Kumo's clock and the weather on the Desk.
    let whereabouts: WhereaboutsReporter
    /// Places' first-run ask is up on the Desk.
    var asksPlaces = false
    /// You've answered places' first-run ask, either way.
    private(set) var answeredPlacesAsk = false
    /// You closed the Desk's offer to show the weather.
    private(set) var declinedWeather = false
    @ObservationIgnored let photoSeeding = PhotoSeeding()
    @ObservationIgnored private let trailCarrier = DirectTrailCarrier()

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let transport = URLSessionTransport()

    private static let addressKey = "server-address"

    @ObservationIgnored let group = AppGroup.forThisApp()

    init(tokens: any TokenStore = AppGroup.forThisApp().tokens, defaults: UserDefaults = .standard)
    {
        self.tokens = tokens
        self.defaults = defaults
        let queue =
            (try? TrailQueue.applicationSupport())
            ?? TrailQueue(directory: URL.temporaryDirectory.appending(path: "trail"))
        places = PlacesCollector(
            uploads: TrailUploads(queue: queue, carrier: trailCarrier, defaults: defaults),
            log: nil,
            defaults: defaults)
        whereabouts = WhereaboutsReporter(places: places)
        answeredPlacesAsk = defaults.bool(forKey: "placesOffered")
        declinedWeather = defaults.bool(forKey: "declinedWeather")
        lastAddress = defaults.string(forKey: Self.addressKey) ?? ""
        if let address = try? ServerAddress(lastAddress),
            let token = try? tokens.token(for: address)
        {
            open(address: address, token: token)
        }
    }

    /// Connected for the first time, or again with a new token.
    func connected(_ connection: Connection) {
        try? tokens.save(connection.token, for: connection.address)
        defaults.set(connection.address.description, forKey: Self.addressKey)
        // The share extension reads the server from the app group.
        group.address = connection.address
        lastAddress = connection.address.description
        server = connection.server
        pairing = nil
        sync?.close()
        open(address: connection.address, token: connection.token)
        sync?.start()
        // Notifications allowed before pairing reach this server once it knows the phone.
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            if settings.authorizationStatus == .authorized {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    private func open(address: ServerAddress, token: Token) {
        let ito = Ito(address: address, token: token, transport: transport)
        let sync = Sync(
            ito: ito, copy: StoreCopy.forServer(address), outbox: Outbox.forServer(address))
        sync.attachmentCache = AttachmentCache.forThisApp()
        self.sync = sync
        session = Session(sync: sync)
        places.uploads.client = ito
        let device = deviceID
        whereabouts.report = { said in
            let body = Wire.Whereabouts(
                timeZone: said.timeZone,
                area: said.area.map {
                    Wire.Area(latitude: $0.latitude, longitude: $0.longitude, name: $0.name)
                })
            Task { try? await ito.whereabouts(body, device: device) }
        }
        whereabouts.reset()
    }

    /// Forgets where you were over some days, on the server and waiting on this phone; answers
    /// with what's left, or why it couldn't.
    func forgetPlaces(from: Date, to: Date) async -> String? {
        guard let ito = sync?.ito else { return nil }
        let first = from == .distantPast ? Day(rawValue: "1970-01-01") : Day(from)
        do throws(ItoProblem) {
            let held = try await ito.forgetPlaces(Wire.Forget(start: first, end: Day(to)))
            places.uploads.queue.removeAll()
            return "Deleted. Your box keeps \(held.samples) points and \(held.visits) visits."
        } catch {
            return error.title
        }
    }

    /// Back on screen: send what the trail holds, the time zone, shares that waited, and guesses at
    /// unnamed places.
    func cameBack() {
        if let ito = sync?.ito, let folder = group.waitingShares {
            Task { await WaitingShare.sendWaiting(in: folder, with: ito) }
        }
        whereabouts.refresh()
        Task { await places.uploads.send() }
        if let sync { PlaceGuesser.shared.guess(Array(sync.store.places.values), with: sync.ito) }
    }

    /// Forgets the server: its token, its offline copy and what waited to be sent.
    func disconnect() {
        guard let sync else { return }
        sync.close()
        try? tokens.delete(for: sync.ito.address)
        LocalCopy.forgetAll()
        AttachmentCache.forThisApp().clear()
        self.sync = nil
        session = nil
    }

    /// The server stopped taking this phone's token: back to connecting, at the same address.
    func connectAgain() {
        sync?.close()
        sync = nil
        session = nil
    }

    /// Reads where notifications stand: whether you allowed them and haven't turned them off, and
    /// whether Ari may still offer them, once, after a turn ran long.
    func refreshNotificationOffer() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let allowed = settings.authorizationStatus == .authorized
        notificationsOn = allowed && defaults.bool(forKey: Self.onKey)
        offersNotifications =
            settings.authorizationStatus == .notDetermined
            && !defaults.bool(forKey: Self.offeredKey)
        if notificationsOn { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// You said yes to notifications: ask iOS, then register with the push service. Returns
    /// whether iOS allows them.
    @discardableResult
    func turnOnNotifications() async -> Bool {
        defaults.set(true, forKey: Self.offeredKey)
        offersNotifications = false
        let allowed =
            (try? await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge])) ?? false
        defaults.set(allowed, forKey: Self.onKey)
        notificationsOn = allowed
        if allowed { UIApplication.shared.registerForRemoteNotifications() }
        return allowed
    }

    /// Not now: Ari doesn't offer again; Settings can still turn them on.
    func declineNotifications() {
        defaults.set(true, forKey: Self.offeredKey)
        offersNotifications = false
    }

    /// Settings turned them off: the server forgets this phone, so nothing more comes.
    func turnOffNotifications() {
        defaults.set(false, forKey: Self.onKey)
        notificationsOn = false
        if let ito = sync?.ito {
            let device = deviceID
            Task { try? await ito.forgetDevice(device: device) }
        }
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    /// The server's name and version, for Settings, read again as Settings opens.
    func refreshServer() {
        guard let ito = sync?.ito else { return }
        Task {
            guard let info = try? await ito.readServer(), info != server else { return }
            server = info
        }
    }

    private static let onKey = "notifications"
    private static let offeredKey = "offered-notifications"

    /// Places' honest ask comes up once, after getting started, unless location is already
    /// enough or you've answered it.
    func offerPlaces() {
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

    /// You closed the Desk's offer to show the weather: it doesn't come back. Settings can still
    /// allow rough location.
    func declineWeather() {
        declinedWeather = true
        defaults.set(true, forKey: "declinedWeather")
    }

    /// This phone's id with the server, made once.
    private var deviceID: String {
        if let known = defaults.string(forKey: "device-id") { return known }
        let made = UUID().uuidString.lowercased()
        defaults.set(made, forKey: "device-id")
        return made
    }

    /// Tells the server where to send this phone's notifications.
    func register(pushToken token: String) {
        guard let ito = sync?.ito else { return }
        #if DEBUG
            let environment = Wire.Environment.sandbox
        #else
            let environment = Wire.Environment.production
        #endif
        let device = deviceID
        Task {
            _ = try? await ito.registerDevice(
                Wire.DeviceRegistration(token: token, environment: environment), device: device)
        }
    }

    /// An answer typed into a notification goes where the ask is, and keeps in the outbox.
    func answerFromNotification(_ text: String, in thread: String) {
        sync?.send(
            Wire.NewMessage(id: "msg-\(UUID().uuidString.lowercased())", thread: thread, text: text)
        )
    }

    /// An `ito://pair` link pairs; anything else is ignored.
    func open(_ url: URL) {
        if let link = Connector.pairing(from: url) { pairing = link }
    }
}
