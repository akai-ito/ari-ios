import AriKit
import Foundation
import Observation

/// The app's connection to its server: the address and token it keeps, and the ``Sync`` that keeps
/// the store current while it's connected.
@MainActor
@Observable
final class AppModel {
    private(set) var sync: Sync?
    /// A pairing link opened from the Camera or a QR code, to pair with at once.
    var pairing: PairingLink?
    private(set) var lastAddress: String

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

    /// An `ito://pair` link pairs; anything else is ignored.
    func open(_ url: URL) {
        if let link = Connector.pairing(from: url) { pairing = link }
    }
}
