import Foundation

/// The first connection, step by step, so every problem can be named: is the address usable, is it
/// an Ito server, does it speak this app's protocol, and is the pairing code right.
public struct Connector: Sendable {
    /// The protocol this app speaks: the major version must match the server's.
    public static let protocolVersion = "1.0"

    let transport: any Transport

    public init(transport: any Transport = URLSessionTransport()) {
        self.transport = transport
    }

    /// Checks the address and what the server speaks.
    public func discover(_ address: String) async throws(ConnectError) -> ServerAddress {
        let server: ServerAddress
        do {
            server = try ServerAddress(address)
        } catch {
            throw .address(error)
        }
        let discovery: Wire.Discovery
        do {
            discovery = try await Ito(address: server, token: nil, transport: transport).discover()
        } catch {
            throw ConnectError(error)
        }
        guard discovery.product == "ito" else { throw .notIto }
        let major = Self.protocolVersion.prefix { $0 != "." }
        guard discovery.protocol.contains(where: { $0.prefix { $0 != "." } == major }) else {
            throw .protocolMismatch(server: discovery.protocol)
        }
        return server
    }

    /// Checks a token with a server ``discover(_:)`` approved.
    public func check(_ token: Token, at address: ServerAddress) async throws(ConnectError)
        -> Connection
    {
        do {
            let ito = Ito(address: address, token: token, transport: transport)
            return Connection(address: address, token: token, server: try await ito.readServer())
        } catch {
            throw ConnectError(error)
        }
    }

    /// Both steps, with a token from `ito token new`.
    public func connect(to address: String, token: Token) async throws(ConnectError) -> Connection {
        try await check(token, at: try await discover(address))
    }

    /// Pairs with the server at `address` using the code `ito pair` showed, which the server
    /// exchanges for a token of this device's own.
    public func pair(address: String, code: String, deviceName: String) async throws(ConnectError)
        -> Connection
    {
        let server = try await discover(address)
        let result: Wire.PairResult
        do {
            result = try await Ito(address: server, token: nil, transport: transport)
                .pair(Wire.Pair(code: code, deviceName: deviceName))
        } catch {
            if error.status == 401 { throw .pairingCodeRejected(error.problem?.title) }
            throw ConnectError(error)
        }
        return try await check(Token(result.token), at: server)
    }

    /// A pairing link from `ito pair`'s QR code: `ito://pair?address=…&code=…`.
    public static func pairing(from link: URL) -> PairingLink? {
        guard link.scheme == "ito", link.host() == "pair",
            let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
            let address = items.first(where: { $0.name == "address" })?.value,
            let code = items.first(where: { $0.name == "code" })?.value
        else { return nil }
        return PairingLink(address: address, code: code)
    }

    /// Whether text is a pairing code: 8 letters and digits, with or without a dash.
    public static func isPairingCode(_ text: String) -> Bool {
        let compact = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(
            of: "-", with: "")
        return compact.count == 8
            && compact.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

/// What `ito pair`'s QR code holds.
public struct PairingLink: Hashable, Sendable {
    public let address: String
    public let code: String

    public init(address: String, code: String) {
        self.address = address
        self.code = code
    }
}

/// A server Ari has reached with a token it accepted.
public struct Connection: Sendable, Equatable {
    public let address: ServerAddress
    public let token: Token
    public let server: Wire.ServerInfo

    public init(address: ServerAddress, token: Token, server: Wire.ServerInfo) {
        self.address = address
        self.token = token
        self.server = server
    }
}

/// Why a first connection failed, specifically enough to say so.
public enum ConnectError: Error, Equatable, Sendable {
    case address(ServerAddress.Problem)
    /// Nothing answered: the server is off, the address is wrong, or this device is offline.
    case unreachable(URLError.Code)
    /// Something answered, but not an Ito server.
    case notIto
    case protocolMismatch(server: [String])
    case tokenRejected(String?)
    /// The pairing code was wrong, used or had run out.
    case pairingCodeRejected(String?)
    case slowDown
    case refused(status: Int, title: String?)

    init(_ problem: ItoProblem) {
        switch problem {
        case .network(let code): self = .unreachable(code)
        case .refused(401, let given, _): self = .tokenRejected(given?.title)
        case .refused(404, _, _): self = .notIto
        case .refused(429, _, _): self = .slowDown
        case .refused(let status, let given, _):
            self = .refused(status: status, title: given?.title)
        case .unreadable: self = .notIto
        }
    }

    /// What to show, in a sentence.
    public var message: String {
        switch self {
        case .address(.empty): "Type your server's address."
        case .address(.notAnAddress): "That isn't a web address."
        case .address(.insecure): "Use https: a token mustn't cross the network unencrypted."
        case .unreachable:
            "Nothing answered there. Is the server on, and this phone on its network?"
        case .notIto: "Something answered, but it isn't an Ito server."
        case .protocolMismatch(let server):
            "The server speaks protocol \(server.joined(separator: ", ")), and this app \(Connector.protocolVersion): update the older one."
        case .tokenRejected(let title): title ?? "The server didn't accept this phone."
        case .pairingCodeRejected(let title):
            title ?? "That code didn't work. Run ito pair on the server for a new one."
        case .slowDown: "Too many wrong codes: wait a minute, then run ito pair again."
        case .refused(let status, let title): title ?? "The server said no (\(status))."
        }
    }
}
