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
    /// A pairing link opened from the Camera or a QR code, to pair with at once.
    var pairing: PairingLink?
    private(set) var lastAddress: String
    /// Ito is on screen: notifications about what it already shows stay in the list.
    var isLooking = false
    /// A thread a notification opened, for the chat to show.
    var opening: String?
    /// A page of memory Spotlight opened, for Life to show.
    var openingPage: String?

    /// Where you've been, sent to the server in batches: visits and big moves always, live GPS
    /// only while you're on the move.
    let places: PlacesCollector
    @ObservationIgnored let whereabouts = WhereaboutsReporter()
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
        sync = Sync(
            ito: ito, copy: StoreCopy.forServer(address), outbox: Outbox.forServer(address))
        places.uploads.client = ito
        let device = deviceID
        whereabouts.report = { zone in Task { try? await ito.whereabouts(zone, device: device) } }
    }

    /// Forgets where you were over some days, on the server and waiting on this phone; answers
    /// with what's left, or why it couldn't.
    func forgetPlaces(from: Date, to: Date) async -> String? {
        guard let ito = sync?.ito else { return nil }
        let first = from == .distantPast ? Day(rawValue: "1970-01-01") : Day(from)
        do {
            let held = try await ito.forgetPlaces(Wire.Forget(start: first, end: Day(to)))
            places.uploads.queue.removeAll()
            return "Deleted. Your box keeps \(held.samples) points and \(held.visits) visits."
        } catch {
            return (error as? ItoProblem)?.title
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
        self.sync = nil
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
