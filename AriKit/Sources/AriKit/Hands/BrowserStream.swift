import Foundation

// The browser's stream (`GET /v1/capabilities/browser/stream`): the live page down as JPEG
// pictures in base64 text while you hold it; your taps, scrolls, typing and keys up as JSON.

/// What you do to the page, as ito-core's stream carries it up: only these four reach the page.
/// Coordinates are CSS pixels in the browser's viewport, from its top left.
public enum BrowserInput: Sendable, Equatable {
    /// A tap at one point.
    case tap(x: Double, y: Double)
    /// Scrolls the page, positive down. The server scrolls where the last tap was, and only up and
    /// down.
    case scroll(dy: Double)
    /// Typed or pasted text, put in where the page's focus is.
    case text(String)
    /// A key that isn't text.
    case key(BrowserKey)

    /// The text frame to send.
    public var json: Data {
        let frame: [String: Any] =
            switch self {
            case .tap(let x, let y): ["kind": "tap", "x": Self.css(x), "y": Self.css(y)]
            case .scroll(let dy): ["kind": "scroll", "dy": Self.round(dy)]
            case .text(let text): ["kind": "type", "text": text]
            case .key(let key): ["kind": "key", "text": key.rawValue]
            }
        return (try? JSONSerialization.data(withJSONObject: frame, options: [.sortedKeys]))
            ?? Data()
    }

    /// Points never go below zero, and a tenth of a pixel is plenty.
    private static func css(_ value: Double) -> Double { round(max(0, value)) }
    private static func round(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    /// This and the next as one, when one waiting to go up can take the next in: scrolls add up.
    /// `nil` when both must go.
    public func joined(with next: BrowserInput) -> BrowserInput? {
        switch (self, next) {
        case (.scroll(let dy), .scroll(let nextDy)): .scroll(dy: dy + nextDy)
        default: nil
        }
    }
}

/// What waits to go up the stream while the connection is busy sending: in order, with scrolls
/// that come faster than it sends joined to the one before, so a slow connection catches up at once
/// rather than replaying every step, and a tap or a key is never held behind them for long.
public struct InputOutbox: Sendable, Equatable {
    public private(set) var waiting: [BrowserInput] = []

    public init() {}

    public var isEmpty: Bool { waiting.isEmpty }

    public mutating func push(_ input: BrowserInput) {
        if let last = waiting.last, let joined = last.joined(with: input) {
            waiting[waiting.count - 1] = joined
        } else {
            waiting.append(input)
        }
    }

    /// The next to send, taken out.
    public mutating func next() -> BrowserInput? {
        waiting.isEmpty ? nil : waiting.removeFirst()
    }

    public mutating func clear() { waiting = [] }
}

/// The keys the phone's keyboard has that aren't text, by the names the server's browser presses.
public enum BrowserKey: String, Sendable, Equatable {
    case backspace = "Backspace"
    case delete = "Delete"
    case enter = "Enter"
    case tab = "Tab"
    case escape = "Escape"
    case arrowUp = "ArrowUp"
    case arrowDown = "ArrowDown"
    case arrowLeft = "ArrowLeft"
    case arrowRight = "ArrowRight"
}

/// The live view of Kumo's browser, while something on screen shows it: the latest picture of the
/// page. A dropped connection is tried again for as long as the stream is open; the server sends
/// only the latest pictures, never a backlog. Pings measure the connection, so a takeover can say
/// when taps may lag.
@MainActor
@Observable
public final class BrowserStream {
    /// The latest picture of the page as the server sends it: a JPEG in base64 text, decoded away
    /// from the main thread by whoever draws it.
    public private(set) var picture: Data?
    /// Counts pictures, so a view can tell a new one from the same.
    public private(set) var pictures = 0
    public private(set) var link: Link = .connecting
    /// Why the stream ended, once it has.
    public private(set) var endReason: String?

    public enum Link: Sendable, Equatable {
        case connecting
        case live
        /// Up, but slow: taps may lag.
        case slow
        /// Dropped, trying again.
        case down
    }

    /// Whether to say the connection is struggling.
    public var isDegraded: Bool { link == .slow || link == .down }

    /// Whether the picture isn't live because the connection dropped. Say so quietly over it,
    /// rather than leave it up as if it were live; it comes back by itself.
    public var isReconnecting: Bool { link == .down }

    @ObservationIgnored private let connect: @Sendable () -> any WebSocketChannel
    @ObservationIgnored private let clock: any Clock<Duration>
    @ObservationIgnored private var channel: (any WebSocketChannel)?
    /// Wakes the sender when something waits in the outbox.
    @ObservationIgnored private var outgoing: AsyncStream<Void>.Continuation?
    @ObservationIgnored private var outbox = InputOutbox()
    @ObservationIgnored private var missedPings = 0
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var pinging: Task<Void, Never>?
    @ObservationIgnored private var closed = false

    /// A ping slower than this says taps may lag.
    public static let slowPing = Duration.milliseconds(600)
    /// After this many pings in a row go unanswered, the connection is dropped and made again.
    public static let missedPingsToReconnect = 2

    public init(
        connect: @escaping @Sendable () -> any WebSocketChannel,
        clock: some Clock<Duration> = ContinuousClock()
    ) {
        self.connect = connect
        self.clock = clock
    }

    public func start() {
        guard running == nil, !closed else { return }
        running = Task { await run() }
        pinging = Task { await ping() }
    }

    /// Sends what you did to the page, never waiting: it goes at once, in order, and while the
    /// connection is still sending what came before, scrolls join up rather than queue. Dropped
    /// while the connection is down: a tap that lands seconds late, on a page that moved, is worse
    /// than none.
    public func send(_ input: BrowserInput) {
        guard let outgoing else { return }
        outbox.push(input)
        outgoing.yield()
    }

    public func close() {
        guard !closed else { return }
        closed = true
        channel?.close(code: WebSocketClosed.normal)
        running?.cancel()
        pinging?.cancel()
        channel = nil
        outgoing = nil
    }

    private func run() async {
        var attempt = 0
        while !Task.isCancelled, !closed {
            let channel = connect()
            self.channel = channel
            outbox.clear()
            missedPings = 0
            let (wakes, outgoing) = AsyncStream<Void>.makeStream(
                bufferingPolicy: .bufferingNewest(1))
            self.outgoing = outgoing
            let sender = Task { [weak self] in
                for await _ in wakes {
                    while let input = self?.outbox.next() {
                        try? await channel.send(.text(input.json))
                    }
                }
            }
            defer {
                outgoing.finish()
                sender.cancel()
            }
            do {
                while true {
                    // The server sends nothing but pictures.
                    guard case .text(let picture) = try await channel.receive() else { continue }
                    attempt = 0
                    if link != .slow { link = .live }
                    self.picture = picture
                    pictures += 1
                }
            } catch let refused as WebSocketRefused {
                endReason = Self.reason(refused.status)
                return finish()
            } catch {
                self.channel = nil
                self.outgoing = nil
                if closed || Task.isCancelled { return }
                if (error as? WebSocketClosed)?.code == WebSocketClosed.normal { return finish() }
                link = .down
                attempt += 1
                try? await clock.sleep(for: .milliseconds(min(250 * attempt, 2_000)))
            }
        }
    }

    private func ping() async {
        while !Task.isCancelled, !closed {
            try? await clock.sleep(for: .seconds(2))
            guard let channel else { continue }
            let started = ContinuousClock.now
            let answered = await withTaskGroup(of: Bool.self) { group in
                group.addTask { (try? await channel.ping()) != nil }
                group.addTask { [clock] in
                    try? await clock.sleep(for: .seconds(2))
                    return false
                }
                let first = await group.next() ?? false
                group.cancelAll()
                return first
            }
            guard !closed, self.channel != nil else { continue }
            let took = started.duration(to: .now)
            let quick = answered && took < Self.slowPing
            // The server sends pictures only while you hold the page and it moves, so on a
            // connection just made, an answered ping is what says it's up; no answer yet isn't
            // slow.
            if link == .connecting || link == .down {
                if answered { link = quick ? .live : .slow }
                continue
            }
            link = quick ? .live : .slow
            // A connection that stopped answering for whole seconds, without saying it closed, is
            // made again.
            missedPings = answered || took < .seconds(2) ? 0 : missedPings + 1
            if missedPings >= Self.missedPingsToReconnect {
                missedPings = 0
                channel.close(code: Self.unanswered)
            }
        }
    }

    /// The close code for a connection given up on because it stopped answering.
    static let unanswered = 4001

    private func finish() {
        closed = true
        pinging?.cancel()
        channel = nil
        outgoing = nil
        if endReason == nil { endReason = "The browser stopped." }
    }

    private static func reason(_ status: Int) -> String {
        switch status {
        // The server turns a token away before the socket opens, which reaches Ari as 403.
        case 401, 403: "Your server didn't accept Ari's token."
        default: "Your server couldn't show the page."
        }
    }
}

extension Ito {
    /// `GET /v1/capabilities/browser/stream`, upgraded to a WebSocket, with the token as for
    /// every route.
    public func browserStream() -> URLSessionWebSocketChannel {
        var components = URLComponents(url: address.url, resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.path = "/v1/capabilities/browser/stream"
        var request = URLRequest(url: components.url!)
        if let token {
            request.setValue("Bearer \(token.secret)", forHTTPHeaderField: "Authorization")
        }
        return URLSessionWebSocketChannel(request: request)
    }
}
