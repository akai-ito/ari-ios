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

    @ObservationIgnored private let tokens: any TokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let transport = URLSessionTransport()

    private static let addressKey = "server-address"

    init(tokens: any TokenStore = KeychainTokenStore(), defaults: UserDefaults = .standard) {
        self.tokens = tokens
        self.defaults = defaults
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
        Task { _ = try? await ito.registerDevice(Wire.DeviceRegistration(token: token, environment: environment), device: device) }
    }

    /// An answer typed into a notification goes where the ask is, and keeps in the outbox.
    func answerFromNotification(_ text: String, in thread: String) {
        sync?.send(Wire.NewMessage(id: "msg-\(UUID().uuidString.lowercased())", thread: thread, text: text))
    }

    /// An `ito://pair` link pairs; anything else is ignored.
    func open(_ url: URL) {
        if let link = Connector.pairing(from: url) { pairing = link }
    }
}
