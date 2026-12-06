import Foundation

/// ito-core's API: one typed call per operation, written into `Wire/Generated.swift` from the
/// protocol, all going through ``send(_:_:query:body:type:)``. A refusal becomes an
/// ``ItoProblem`` that says what went wrong and whether trying again is safe.
public struct Ito: Sendable, CustomStringConvertible {
    public let address: ServerAddress
    /// `nil` only for what's open: discovery and pairing.
    public let token: Token?
    let transport: any Transport

    public init(address: ServerAddress, token: Token?, transport: any Transport) {
        self.address = address
        self.token = token
        self.transport = transport
    }

    public var description: String { "Ito(\(address), token \(token?.lastFour ?? "none"))" }

    /// The same server with another token, as after pairing.
    public func with(token: Token) -> Ito {
        Ito(address: address, token: token, transport: transport)
    }

    func request(
        _ method: String, _ path: String, query: [(String, String?)] = [], body: Data? = nil,
        type: String = "application/json"
    ) -> HTTPRequest {
        var headers = ["Accept": "application/json"]
        if let token { headers["Authorization"] = "Bearer \(token.secret)" }
        if body != nil { headers["Content-Type"] = type }
        let pairs = query.compactMap { name, value in value.map { (name, $0) } }
        var full = path
        if !pairs.isEmpty {
            var parts = URLComponents()
            parts.queryItems = pairs.map { URLQueryItem(name: $0.0, value: $0.1) }
            full += "?" + (parts.percentEncodedQuery ?? "")
        }
        return HTTPRequest(
            HTTPRequest.Method(rawValue: method) ?? .get, full, headers: headers, body: body)
    }

    /// Sends one request and answers with its body, or the problem the server or the network gave.
    public func send(
        _ method: String, _ path: String, query: [(String, String?)] = [], body: Data? = nil,
        type: String = "application/json"
    ) async throws(ItoProblem) -> Data {
        let request = request(method, path, query: query, body: body, type: type)
        let response: HTTPResponse
        do {
            response = try await transport.send(request, to: address.url)
        } catch {
            throw ItoProblem(error)
        }
        guard (200..<300).contains(response.status) else {
            throw await ItoProblem.refusal(response)
        }
        return response.body
    }

    /// `GET /v1/changes?after=…`: every change after the cursor, then each new one as it's
    /// committed, as server-sent events.
    public func followChanges(after cursor: Int) async throws(ItoProblem) -> HTTPStream {
        var request = request("GET", "/v1/changes", query: [("after", String(cursor))])
        request.headers["Accept"] = "text/event-stream"
        let stream: HTTPStream
        do {
            stream = try await transport.open(request, to: address.url)
        } catch {
            throw ItoProblem(error)
        }
        guard stream.status == 200 else {
            throw .refused(status: stream.status, problem: nil, retryAfter: nil)
        }
        return stream
    }
}

/// What went wrong with a request: the network, a refusal (with the server's Problem Details
/// when it gave them), or an answer that didn't read.
public enum ItoProblem: Error, Equatable, Sendable {
    case network(URLError.Code)
    case refused(status: Int, problem: Wire.Problem?, retryAfter: Duration?)
    case unreadable(String)

    init(_ error: any Error) {
        if let problem = error as? ItoProblem {
            self = problem
        } else if let error = error as? URLError {
            self = .network(error.code)
        } else {
            self = .network(.unknown)
        }
    }

    @concurrent
    static func refusal(_ response: HTTPResponse) async -> ItoProblem {
        let problem = try? Wire.decodeNow(Wire.Problem.self, from: response.body)
        let after = response.headers["retry-after"].flatMap(Double.init).map {
            Duration.seconds($0)
        }
        return .refused(status: response.status, problem: problem, retryAfter: after)
    }

    /// Trying again later can work: the network, the server busy, or asked to slow down.
    public var isTemporary: Bool {
        switch self {
        case .network: true
        case .refused(let status, _, _): status == 429 || status >= 500
        case .unreadable: false
        }
    }

    public var status: Int? {
        if case .refused(let status, _, _) = self { status } else { nil }
    }

    public var problem: Wire.Problem? {
        if case .refused(_, let problem, _) = self { problem } else { nil }
    }

    public var retryAfter: Duration? {
        if case .refused(_, _, let after) = self { after } else { nil }
    }

    /// The token was turned away: only pairing again helps.
    public var isTokenRejected: Bool {
        problem?.code == .tokenRejected || problem?.code == .tokenMissing
    }

    /// One plain line to show.
    public var title: String {
        switch self {
        case .network(.notConnectedToInternet), .network(.networkConnectionLost):
            "You're offline."
        case .network(.timedOut): "The server took too long to answer."
        case .network(.cannotFindHost), .network(.cannotConnectToHost):
            "Can't reach your server."
        case .network: "Can't reach your server."
        case .refused(_, let problem?, _): problem.title
        case .refused(let status, nil, _): "The server said no (\(status))."
        case .unreadable: "The server's answer didn't make sense to this version of Ito."
        }
    }
}

extension Ito {
    /// What the server said to a batch of where you've been, sent in the background.
    static func trailAnswer(status: Int, headers: [String: String], body: Data) -> Result<
        Void, ItoProblem
    > {
        if (200..<300).contains(status) { return .success(()) }
        let problem = try? Wire.decodeNow(Wire.Problem.self, from: body)
        let after = headers.first { $0.key.lowercased() == "retry-after" }.flatMap {
            Double($0.value)
        }
        return .failure(
            .refused(status: status, problem: problem, retryAfter: after.map { .seconds($0) }))
    }
}
