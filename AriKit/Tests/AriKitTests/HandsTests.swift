import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import AriKit

/// Kumo's hands: the live line where a task lives, a takeover from asking for the page to handing
/// it back, and what your hand on the streamed page sends, as ito-core's browser reads it.
@MainActor
@Suite("Kumo's hands")
struct HandsTests {
    private static let tablewise = Wire.BrowserState(
        state: "working", site: "https://www.tablewise.example/kiln/times",
        step: "choosing Sat 19:30")

    private static let needs = Wire.BrowserState(
        state: "needs_you", need: "login", why: "Log in to Northwind Rail, then hand back",
        site: "https://northwind-rail.example/login", thread: "h_rail")

    private static let taken = Wire.BrowserState(
        state: "taken", site: "https://northwind-rail.example/login")

    /// Waits for the hands to have followed the store.
    private static func settle(_ done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: - The live line

    @Test("the line says where Kumo is and what it's doing, with no picture or tap to watch")
    func liveLine() throws {
        let line = try #require(LiveLine(Self.tablewise))
        #expect(line.kind == .browsing)
        #expect(line.text == "On tablewise.example · choosing Sat 19:30")
        #expect(line.hint == nil)
        #expect(!line.showsPicture)
        #expect(LiveLine(Self.tablewise, resumed: true)?.text == "Back on it · choosing Sat 19:30")
        #expect(LiveLine(Wire.BrowserState(state: "working"))?.text == "Browsing")
    }

    @Test("needing you and yours each say so; idle, off and unknown have no line")
    func otherLines() {
        #expect(LiveLine(Self.needs)?.kind == .needsYou)
        #expect(LiveLine(Self.needs)?.text == "Log in to Northwind Rail, then hand back")
        #expect(LiveLine(Self.needs)?.hint == "Tap to take over")
        #expect(
            LiveLine(Wire.BrowserState(state: "needs_you", site: "https://kestrel.example/"))?
                .text == "Needs your hand on kestrel.example")
        #expect(LiveLine(Self.taken)?.text == "You have the page on northwind-rail.example")
        #expect(LiveLine(Self.taken)?.hint == "Tap to go back to it")
        #expect(LiveLine(Self.taken)?.showsPicture == true)
        for state in ["idle", "off", "dreaming"] {
            #expect(LiveLine(Wire.BrowserState(state: state)) == nil)
        }
    }

    @Test("the line shows only where its task lives; the page you hold, where it asked for you")
    func linePlace() async throws {
        let store = Store()
        let hands = Hands(backend: FakeHands(), store: store)
        store.take(browser: Self.needs)
        try await Self.settle { hands.phase == .needsYou }
        #expect(hands.line(in: "h_rail")?.kind == .needsYou)
        #expect(hands.line(in: "main") == nil)

        // The server's taken state names no thread: the line stays where it asked.
        store.take(browser: Self.taken)
        try await Self.settle { hands.phase == .yours }
        #expect(hands.line(in: "h_rail")?.kind == .yours)

        // Working names no thread either, so it has nowhere to show.
        store.take(browser: Self.tablewise)
        try await Self.settle { hands.phase == .browsing }
        #expect(hands.line(in: "h_rail") == nil && hands.line(in: "main") == nil)
        #expect(hands.resumed)

        store.take(browser: Wire.BrowserState(state: "idle"))
        try await Self.settle { hands.phase == .idle }
        store.take(browser: Self.taken)
        try await Self.settle { hands.phase == .yours }
        #expect(hands.line(in: "h_rail") == nil, "a later takeover isn't the old ask's")
    }

    // MARK: - Taking over

    @Test("a takeover holds the page once the server says it's yours, and only then takes input")
    func takeoverMachine() {
        var takeover = Takeover(need: .login, thread: "h_rail")
        #expect(takeover.phase == .taking && !takeover.acceptsInput)
        // An answer older than the change on its way doesn't fail it.
        takeover.took(Self.needs)
        #expect(takeover.phase == .taking)
        takeover.took(Self.taken)
        #expect(takeover.phase == .holding && takeover.acceptsInput)
        #expect(takeover.need == .login && takeover.thread == "h_rail")

        let handing = takeover.handBack()
        #expect(handing && !takeover.acceptsInput)
        let again = takeover.handBack()
        #expect(!again, "only once")
        takeover.handedBack()
        #expect(takeover.phase == .handedBack && takeover.isOver)
    }

    @Test("the page handed back elsewhere ends the takeover; a failed hand back keeps it yours")
    func pageGoesBack() {
        var takeover = Takeover()
        takeover.observed(Self.taken)
        #expect(takeover.phase == .holding)
        takeover.observed(Wire.BrowserState(state: "idle"))
        #expect(takeover.phase == .lost("The page went back to Kumo."))

        var stopped = Takeover()
        stopped.took(Self.taken)
        stopped.observed(Wire.BrowserState(state: "off"))
        #expect(stopped.phase == .lost("Kumo's browser stopped."))

        var stuck = Takeover()
        stuck.took(Self.taken)
        _ = stuck.handBack()
        stuck.couldNotHandBack("Can't reach your server.")
        #expect(stuck.phase == .holding && stuck.problem == "Can't reach your server.")
        // While handing back, the state going idle isn't the page lost.
        _ = stuck.handBack()
        stuck.observed(Wire.BrowserState(state: "idle"))
        #expect(stuck.phase == .handingBack)
    }

    @Test("take over, type, hand back: input goes only while the page is yours")
    func takeOverAndHandBack() async throws {
        let store = Store()
        let backend = FakeHands()
        let socket = FakeSocket()
        socket.script([.awaitSent(10_000)])
        let hands = Hands(
            backend: backend, store: store,
            makeStream: { _ in BrowserStream(connect: { socket }) })
        store.take(browser: Self.needs)
        try await Self.settle { hands.phase == .needsYou }
        hands.watch()
        try await Task.sleep(for: .milliseconds(20))

        // Before the page is yours, nothing goes up.
        hands.send(.tap(x: 1, y: 1))
        #expect(hands.takeover == nil)

        await hands.takeOver()
        #expect(hands.showsTakeover)
        #expect(hands.takeover?.phase == .holding)
        #expect(hands.takeover?.why == "Log in to Northwind Rail, then hand back")
        #expect(store.browser?.state == "taken")
        hands.send(.text("mira@example.com"))
        hands.send(.key(.enter))
        try await Self.settle { socket.sent.count == 2 }
        #expect(
            socket.sent == [
                .text(BrowserInput.text("mira@example.com").json),
                .text(BrowserInput.key(.enter).json),
            ])

        // Leave it with you, then come back to it: the server isn't asked again.
        hands.leave()
        #expect(!hands.showsTakeover && hands.takeover?.phase == .holding)
        await hands.takeOver()
        #expect(hands.showsTakeover && backend.calls == ["take"])

        await hands.handBack()
        #expect(backend.calls == ["take", "hand back"])
        #expect(!hands.showsTakeover && hands.takeover == nil)
        #expect(store.browser?.state == "idle")
        hands.send(.tap(x: 2, y: 2))
        try await Task.sleep(for: .milliseconds(20))
        #expect(socket.sent.count == 2, "nothing goes up once it's handed back")
        hands.unwatch()
    }

    @Test("a takeover the server refuses says why, and can be asked for again")
    func refusedTakeover() async throws {
        let store = Store()
        let backend = FakeHands()
        backend.refuses = true
        let hands = Hands(backend: backend, store: store)
        store.take(browser: Self.needs)
        try await Self.settle { hands.phase == .needsYou }
        await hands.takeOver()
        #expect(hands.takeover?.phase == .failed("The browser has no page open."))
        backend.refuses = false
        await hands.takeOver()
        #expect(hands.takeover?.phase == .holding)
    }

    @Test("a page already yours, such as from another device, is held without asking again")
    func alreadyYours() async throws {
        let store = Store()
        let backend = FakeHands()
        let hands = Hands(backend: backend, store: store)
        store.take(browser: Self.taken)
        try await Self.settle { hands.phase == .yours }
        await hands.takeOver()
        #expect(hands.takeover?.phase == .holding && backend.calls.isEmpty)
    }

    // MARK: - Your hand on the page

    @Test("the whole page fits the room, and a touch maps by the viewport's size")
    func geometry() {
        // A room taller than wide enough: the page is drawn narrower, in the middle across.
        let fitted = PageGeometry.fitted(PageGeometry.phone, in: CGSize(width: 402, height: 633))
        #expect(abs(fitted.height - 633) < 0.001)
        #expect(fitted.left > 0 && abs(fitted.left * 2 + fitted.width - 402) < 0.001)
        let corner = fitted.page(at: CGPoint(x: fitted.left, y: 0))
        #expect(abs(corner.x) < 0.001 && corner.y == 0)
        let foot = fitted.page(at: CGPoint(x: 201, y: 633))
        #expect(abs(foot.x - 195) < 0.001 && abs(foot.y - 844) < 0.001)
        #expect(fitted.page(at: CGPoint(x: 0, y: 9_000)).y == 844, "kept inside the viewport")
        let spot = fitted.screen(CGPoint(x: 195, y: 422))
        #expect(abs(spot.x - 201) < 0.001 && abs(spot.y - 316.5) < 0.001)

        var shifted = PageGeometry(page: PageGeometry.phone, width: 390, shift: 100)
        #expect(shifted.page(at: CGPoint(x: 10, y: 10)) == CGPoint(x: 10, y: 110))
        shifted.shift = PageGeometry.shift(toShow: 700, room: 400, height: 844)
        #expect(shifted.shift == 444, "never past the picture's end")
        #expect(PageGeometry.shift(toShow: 100, room: 400, height: 844) == 0)
    }

    @Test("a touch that stays put is a tap, however long; a moving one scrolls the other way")
    func touches() throws {
        var mapper = TouchMapper(geometry: PageGeometry(page: PageGeometry.phone, width: 195))
        #expect(mapper.began(CGPoint(x: 50, y: 100), at: 0).isEmpty)
        #expect(mapper.moved(CGPoint(x: 53, y: 102), at: 0.05).isEmpty, "inside the slop")
        #expect(mapper.ended(CGPoint(x: 53, y: 102), at: 2) == [.tap(x: 100, y: 200)])

        _ = mapper.began(CGPoint(x: 50, y: 300), at: 0)
        #expect(mapper.moved(CGPoint(x: 50, y: 280), at: 0.016) == [.scroll(dy: 40)])
        #expect(mapper.moved(CGPoint(x: 90, y: 260), at: 0.032) == [.scroll(dy: 40)])
        #expect(mapper.ended(CGPoint(x: 90, y: 260), at: 0.04).isEmpty)
        let fling = try #require(mapper.fling)
        #expect(fling.velocity > 0, "a fling up the screen carries on down the page")
        guard case .scroll(let dy)? = mapper.flung(0.016) else {
            Issue.record("a fling scrolls")
            return
        }
        #expect(dy > 0)

        // Stopped before lifting: no fling.
        _ = mapper.began(CGPoint(x: 50, y: 300), at: 10)
        _ = mapper.moved(CGPoint(x: 50, y: 250), at: 10.1)
        _ = mapper.ended(CGPoint(x: 50, y: 250), at: 10.5)
        #expect(mapper.fling == nil)
        _ = mapper.began(CGPoint(x: 50, y: 300), at: 11)
        #expect(mapper.cancelled().isEmpty && !mapper.isTouching)
    }

    @Test("typing, deleting, pasting and fixing a letter mid-word each send what the page needs")
    func typing() {
        var mirror = FieldMirror()
        #expect(mirror.change(to: "mi") == [.text("mi")])
        #expect(mirror.change(to: "mira") == [.text("ra")])
        #expect(mirror.change(to: "mir") == [.key(.backspace)])
        #expect(
            mirror.change(to: "mxr")
                == [.key(.arrowLeft), .key(.backspace), .text("x"), .key(.arrowRight)])
        #expect(mirror.deleteWhenEmpty().isEmpty)
        // Filled in at once by iOS: typed where the page's caret is.
        var filled = FieldMirror()
        #expect(filled.change(to: "hunter2-example") == [.text("hunter2-example")])
        // With nothing typed here, delete deletes on the page.
        #expect(FieldMirror().deleteWhenEmpty() == [.key(.backspace)])
    }

    @Test("the keyboard follows what Kumo asked your hand for")
    func keyboards() {
        let login = KeyboardSpec(need: .login)
        #expect(login.content == .username && !login.corrects && !login.capitalises)
        let code = KeyboardSpec(need: .code)
        #expect(code.content == .oneTimeCode && code.returnKey == .done)
        let other = KeyboardSpec(need: nil)
        #expect(other.content == .none && other.corrects)
        #expect(KeyboardSpec(need: BrowserNeedKind(rawValue: "dance")) == other)
    }

    // MARK: - The stream

    @Test("what you do goes up as ito-core's browser reads it")
    func inputs() throws {
        func object(_ input: BrowserInput) throws -> NSDictionary {
            try #require(try JSONSerialization.jsonObject(with: input.json) as? NSDictionary)
        }
        #expect(try object(.tap(x: 100.04, y: -3)) == ["kind": "tap", "x": 100, "y": 0])
        #expect(try object(.scroll(dy: -40.25)) == ["kind": "scroll", "dy": -40.3])
        #expect(try object(.text("hi")) == ["kind": "type", "text": "hi"])
        #expect(try object(.key(.backspace)) == ["kind": "key", "text": "Backspace"])
    }

    @Test("what waits to go up joins scrolls, and never holds a tap behind them")
    func outbox() {
        var outbox = InputOutbox()
        outbox.push(.tap(x: 1, y: 1))
        outbox.push(.scroll(dy: 10))
        outbox.push(.scroll(dy: 20))
        outbox.push(.key(.enter))
        outbox.push(.key(.enter))
        #expect(outbox.waiting == [.tap(x: 1, y: 1), .scroll(dy: 30), .key(.enter), .key(.enter)])
        #expect(outbox.next() == .tap(x: 1, y: 1))
        outbox.clear()
        #expect(outbox.isEmpty && outbox.next() == nil)
    }

    @Test("the live view keeps the latest picture and reconnects after a drop")
    func stream() async throws {
        let first = FakeSocket()
        first.script([.message(.text(Data("AQ==".utf8))), .closed(1006)])
        let second = FakeSocket()
        second.script([.message(.text(Data("Ag==".utf8)))])
        let sockets = Mutex([first, second])
        let stream = BrowserStream(connect: { sockets.withLock { $0.removeFirst() } })
        stream.start()
        for _ in 0..<200 where stream.endReason == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(stream.picture == Data("Ag==".utf8) && stream.pictures == 2)
        #expect(stream.endReason == "The browser stopped.", "the server closed it normally")
    }

    @Test("a stream the server turns away says why")
    func refusedStream() async throws {
        let socket = FakeSocket()
        socket.script([.refused(403)])
        let stream = BrowserStream(connect: { socket })
        stream.start()
        for _ in 0..<100 where stream.endReason == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(stream.endReason == "Your server didn't accept Ari's token.")
    }
}

/// The server's browser, as the hands reach it.
private final class FakeHands: HandsBackend, @unchecked Sendable {
    private let state = Mutex<(calls: [String], refuses: Bool)>(([], false))

    var calls: [String] { state.withLock { $0.calls } }
    var refuses: Bool {
        get { state.withLock { $0.refuses } }
        set { state.withLock { $0.refuses = newValue } }
    }

    func takeOver() async throws(ItoProblem) -> Wire.BrowserState {
        if refuses {
            throw .refused(
                status: 502,
                problem: Wire.Problem(
                    type: "about:blank", title: "The browser has no page open.", status: 502,
                    code: .upstream),
                retryAfter: nil)
        }
        state.withLock { $0.calls.append("take") }
        return Wire.BrowserState(state: "taken", site: "https://northwind-rail.example/login")
    }

    func handBack() async throws(ItoProblem) -> Wire.BrowserState {
        state.withLock { $0.calls.append("hand back") }
        return Wire.BrowserState(state: "idle")
    }

    func openStream() -> any WebSocketChannel { FakeSocket() }
}

/// A socket that plays a script: messages, then how it closes.
private final class FakeSocket: WebSocketChannel, @unchecked Sendable {
    enum Step {
        case message(WebSocketMessage)
        case closed(Int)
        case refused(Int)
        /// Stays open until Ari has sent this many frames.
        case awaitSent(Int)
    }

    private let steps = Mutex<[Step]>([])
    private let outbox = Mutex<[WebSocketMessage]>([])

    var sent: [WebSocketMessage] { outbox.withLock { $0 } }

    func script(_ steps: [Step]) {
        self.steps.withLock { $0 = steps }
    }

    func send(_ message: WebSocketMessage) async throws {
        outbox.withLock { $0.append(message) }
    }

    func receive() async throws -> WebSocketMessage {
        // A beat between frames, so what the stream sends in between can go.
        try await Task.sleep(for: .milliseconds(5))
        let step = steps.withLock { $0.isEmpty ? Step.closed(1000) : $0.removeFirst() }
        switch step {
        case .message(let message): return message
        case .closed(let code): throw WebSocketClosed(code: code)
        case .refused(let status): throw WebSocketRefused(status: status)
        case .awaitSent(let count):
            while sent.count < count { try await Task.sleep(for: .milliseconds(5)) }
            return try await receive()
        }
    }

    func close(code: Int) {}
}
