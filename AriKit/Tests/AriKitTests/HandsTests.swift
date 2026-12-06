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
        step: "choosing Sat 19:30", thread: "h_table")

    private static let needs = Wire.BrowserState(
        state: "needs_you", need: "login", why: "Log in to Northwind Rail, then hand back",
        site: "https://northwind-rail.example/login", thread: "h_rail")

    private static let taken = Wire.BrowserState(
        state: "taken", need: "login", why: "Log in to Northwind Rail, then hand back",
        site: "https://northwind-rail.example/login", thread: "h_rail")

    /// Waits for the hands to have followed the store.
    private static func settle(_ done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: - The live line

    @Test("the line says where Kumo is and what it's doing, and a tap watches it")
    func liveLine() throws {
        let line = try #require(LiveLine(Self.tablewise))
        #expect(line.kind == .browsing)
        #expect(line.text == "On tablewise.example · choosing Sat 19:30")
        #expect(line.hint == "Tap to watch")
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
        for state in ["idle", "off", "dreaming"] {
            #expect(LiveLine(Wire.BrowserState(state: state)) == nil)
        }
    }

    @Test("the line shows only where its task lives, and is back on it after you hand back")
    func linePlace() async throws {
        let store = Store()
        let hands = Hands(backend: FakeHands(), store: store)
        store.take(browser: Self.tablewise)
        try await Self.settle { hands.phase == .browsing }
        #expect(hands.line(in: "h_table")?.kind == .browsing)
        #expect(hands.line(in: "main") == nil && hands.line(in: "h_rail") == nil)

        store.take(browser: Self.needs)
        try await Self.settle { hands.phase == .needsYou }
        #expect(hands.line(in: "h_rail")?.kind == .needsYou)
        store.take(browser: Self.taken)
        try await Self.settle { hands.phase == .yours }
        #expect(hands.line(in: "h_rail")?.kind == .yours)

        // Handed back, the server is idle until Kumo's next step, there.
        store.take(browser: Wire.BrowserState(state: "idle"))
        try await Self.settle { hands.phase == .idle }
        #expect(hands.line(in: "h_rail") == nil)
        var next = Self.tablewise
        next.thread = "h_rail"
        store.take(browser: next)
        try await Self.settle { hands.phase == .browsing }
        #expect(hands.line(in: "h_rail")?.text == "Back on it · choosing Sat 19:30")

        // The task over, the next one isn't back on anything.
        store.take(browser: Wire.BrowserState(state: "idle"))
        try await Self.settle { hands.phase == .idle }
        store.take(browser: next)
        try await Self.settle { hands.phase == .browsing }
        #expect(hands.line(in: "h_rail")?.text == "On tablewise.example · choosing Sat 19:30")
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

    @Test("stopping the task ends the takeover without waking Kumo; a failed stop keeps it yours")
    func stopTask() async throws {
        let store = Store()
        let backend = FakeHands()
        let hands = Hands(backend: backend, store: store)
        store.take(browser: Self.needs)
        try await Self.settle { hands.phase == .needsYou }
        await hands.takeOver()
        backend.refuses = true
        await hands.stopTask()
        #expect(hands.takeover?.phase == .holding)
        #expect(hands.takeover?.problem == "The browser has no page open.")
        backend.refuses = false
        await hands.stopTask()
        #expect(backend.calls == ["take", "stop"])
        #expect(!hands.showsTakeover && hands.takeover == nil)
        try await Self.settle { hands.phase == .idle }
        store.take(browser: Self.taken)
        try await Self.settle { hands.phase == .yours }
        store.take(browser: Wire.BrowserState(state: "idle"))
        try await Self.settle { hands.phase == .idle }
        #expect(!hands.resumed)
    }

    // MARK: - Your hand on the page

    @Test("a touch maps by the viewport's size, with the picture's shift")
    func geometry() {
        let geometry = PageGeometry(page: CGSize(width: 390, height: 844), width: 390 * 1.25)
        #expect(geometry.scale == 1.25)
        #expect(geometry.page(at: CGPoint(x: 125, y: 250)) == CGPoint(x: 100, y: 200))
        // Never outside the viewport.
        #expect(geometry.page(at: CGPoint(x: -5, y: 5_000)) == CGPoint(x: 0, y: 844))
        let shifted = PageGeometry(page: CGSize(width: 390, height: 844), width: 390, shift: 100)
        #expect(shifted.page(at: CGPoint(x: 10, y: 10)) == CGPoint(x: 10, y: 110))
        #expect(
            shifted.screen(PageRect(x: 10, y: 300, width: 100, height: 40))
                == CGRect(x: 10, y: 200, width: 100, height: 40))
        // A field low on the page moves up into the room above the keyboard; one in view stays.
        #expect(PageGeometry.shift(toShow: 500, room: 400, height: 844) == 300)
        #expect(PageGeometry.shift(toShow: 200, room: 400, height: 844) == 0)
        #expect(PageGeometry.shift(toShow: 840, room: 400, height: 844) == 444)
    }

    @Test("a quick touch is a tap; a moving one scrolls the other way, in CSS pixels")
    func tapAndScroll() {
        var mapper = TouchMapper(
            geometry: PageGeometry(page: CGSize(width: 400, height: 800), width: 200))
        _ = mapper.began(CGPoint(x: 50, y: 100), at: 0)
        let slight = mapper.moved(CGPoint(x: 53, y: 102), at: 0.05)
        #expect(slight.isEmpty, "inside the slop")
        let tap = mapper.ended(CGPoint(x: 53, y: 102), at: 0.1)
        #expect(tap == [.tap(x: 100, y: 200)])

        _ = mapper.began(CGPoint(x: 50, y: 300), at: 1)
        // Up the screen by 20 points is down the page by 40 CSS pixels.
        let scrolled = mapper.moved(CGPoint(x: 50, y: 280), at: 1.02)
        #expect(
            scrolled
                == [.scroll(x: 100, y: 600, dx: 0, dy: 40)])
        let further = mapper.moved(CGPoint(x: 50, y: 270), at: 1.04)
        #expect(
            further
                == [.scroll(x: 100, y: 540, dx: 0, dy: 20)])
        let lifted = mapper.ended(CGPoint(x: 50, y: 270), at: 1.05)
        #expect(lifted.isEmpty)
        // Lifted mid-movement: it flings on, slowing, until it rests.
        var steps = 0
        var travelled = 0.0
        while let step = mapper.flung(1.0 / 60) {
            if case .scroll(_, _, _, let dy) = step { travelled += dy }
            steps += 1
            if steps > 600 { break }
        }
        #expect(steps > 5 && steps < 600)
        #expect(travelled > 0, "on down the page")
        #expect(mapper.fling == nil)
    }

    @Test("held still, then moved, it drags as a finger; held and lifted, a long press")
    func holdAndDrag() {
        var mapper = TouchMapper(
            geometry: PageGeometry(page: CGSize(width: 400, height: 800), width: 400))
        _ = mapper.began(CGPoint(x: 10, y: 10), at: 0)
        let resting = mapper.rested(at: 0.2)
        #expect(resting.isEmpty)
        let held = mapper.rested(at: 0.5)
        #expect(held == [.touch(.start, x: 10, y: 10)])
        let dragged = mapper.moved(CGPoint(x: 60, y: 10), at: 0.6)
        #expect(dragged == [.touch(.move, x: 60, y: 10)])
        let dropped = mapper.ended(CGPoint(x: 80, y: 10), at: 0.7)
        #expect(dropped == [.touch(.end, x: 80, y: 10)])

        _ = mapper.began(CGPoint(x: 30, y: 30), at: 1)
        let pressed = mapper.ended(CGPoint(x: 30, y: 30), at: 1.6)
        #expect(
            pressed
                == [.touch(.start, x: 30, y: 30), .touch(.end, x: 30, y: 30)])

        _ = mapper.began(CGPoint(x: 30, y: 30), at: 2)
        _ = mapper.rested(at: 2.5)
        let cancelled = mapper.cancelled()
        #expect(cancelled == [.touch(.cancel, x: 30, y: 30)])
    }

    @Test("typing, deleting, pasting and fixing a letter mid-word each send what the page needs")
    func typing() {
        #expect(TypedEdit.inputs(from: "", to: "d") == [.text("d")])
        #expect(TypedEdit.inputs(from: "mir", to: "mira@home.example") == [.text("a@home.example")])
        #expect(TypedEdit.inputs(from: "mira", to: "mi") == [.key(.backspace), .key(.backspace)])
        // A whole field replaced, as autofill does.
        #expect(
            TypedEdit.inputs(from: "leo", to: "sam")
                == [.key(.backspace), .key(.backspace), .key(.backspace), .text("sam")])
        // A letter fixed mid-word: back over the end, fix it, forward again.
        #expect(
            TypedEdit.inputs(from: "hullo", to: "hello")
                == [
                    .key(.arrowLeft), .key(.arrowLeft), .key(.arrowLeft), .key(.backspace),
                    .text("e"), .key(.arrowRight), .key(.arrowRight), .key(.arrowRight),
                ])
        #expect(TypedEdit.inputs(from: "same", to: "same").isEmpty)
    }

    @Test("an empty field is filled whole; one that held text keeps it until iOS fills it in")
    func mirror() {
        var empty = FieldMirror(field: FocusedField(kind: .email, length: 0))
        let typed = empty.change(to: "d")
        #expect(typed == [.fill("d")])
        let filled = empty.change(to: "mira@home.example")
        #expect(filled == [.fill("mira@home.example")])
        let cleared = empty.change(to: "")
        #expect(cleared == [.fill("")])
        let nothing = empty.deleteWhenEmpty()
        #expect(nothing.isEmpty)

        var held = FieldMirror(field: FocusedField(kind: .text, length: 5))
        let added = held.change(to: "s")
        #expect(added == [.text("s")])
        let back = held.change(to: "")
        #expect(back == [.key(.backspace)])
        let pastBack = held.deleteWhenEmpty()
        #expect(pastBack == [.key(.backspace)])
        let pasted = held.change(to: "Window seat", pasted: true)
        #expect(pasted == [.text("Window seat")])

        var password = FieldMirror(field: FocusedField(kind: .password, length: 8))
        let autofilled = password.change(to: "correct-horse")
        #expect(autofilled == [.fill("correct-horse")])
        #expect(!password.keepsPageText)
    }

    @Test("each field gets the keyboard and the autofill it wants")
    func keyboards() {
        func spec(_ kind: FieldKind, _ label: String = "", need: BrowserNeedKind? = nil)
            -> KeyboardSpec
        {
            KeyboardSpec(field: FocusedField(kind: kind, label: label), need: need)
        }
        let password = spec(.password, "Password", need: .login)
        #expect(password.content == .password && password.isSecure)
        #expect(spec(.code).content == .oneTimeCode && spec(.code).keys == .numberPad)
        #expect(spec(.email, "Email address", need: .login).content == .username)
        #expect(spec(.email, "Email address").content == .emailAddress)
        #expect(spec(.email).keys == .email)
        #expect(spec(.text, "Username", need: .login).content == .username)
        #expect(spec(.text, "Verification code").content == .oneTimeCode)
        #expect(spec(.text, "", need: .code).content == .oneTimeCode)
        #expect(spec(.number, "Enter the 6-digit code").content == .oneTimeCode)
        #expect(spec(.tel, "Mobile").content == .telephoneNumber)
        #expect(spec(.url).content == .url)
        #expect(spec(.search).returnKey == .search)
        let plain = spec(.text, "Special requests")
        #expect(plain.content == .none && plain.corrects)
        // A kind Ari doesn't know types as text.
        #expect(spec(FieldKind(rawValue: "colour"), "Notes") == plain)
    }

    // MARK: - The stream

    @Test("the stream's frames read as the server writes them")
    func frames() {
        func event(_ json: String) -> BrowserStreamEvent {
            BrowserStreamEvent(json: Data(json.utf8))
        }
        #expect(
            event(
                #"{"type":"view","url":"https://northwind-rail.example/login","width":390,"height":844}"#
            )
                == .view(
                    PageView(url: "https://northwind-rail.example/login", width: 390, height: 844)))
        #expect(
            event(
                #"{"type":"focus","field":{"kind":"password","label":"Password","box":{"x":16,"y":302,"width":358,"height":48},"length":0}}"#
            )
                == .focus(
                    FocusedField(
                        kind: .password, label: "Password",
                        box: PageRect(x: 16, y: 302, width: 358, height: 48), length: 0)))
        #expect(event(#"{"type":"focus","field":null}"#) == .focus(nil))
        #expect(
            event(#"{"type":"refused","message":"Take over the page first."}"#)
                == .refused("Take over the page first."))
        #expect(
            event(#"{"type":"view","url":"https://a.example/","width":0,"height":0}"#) == .unknown)
        #expect(event(#"{"type":"cursor","x":1}"#) == .unknown)
        #expect(event("not json") == .unknown)
    }

    @Test("what you do goes up as the server reads it")
    func inputs() throws {
        func object(_ input: BrowserInput) throws -> NSDictionary {
            try #require(try JSONSerialization.jsonObject(with: input.json) as? NSDictionary)
        }
        #expect(try object(.tap(x: 100.04, y: 200)) == ["type": "tap", "x": 100, "y": 200])
        #expect(
            try object(.touch(.move, x: 10, y: -3))
                == ["type": "touch", "phase": "move", "x": 10, "y": 0])
        #expect(
            try object(.scroll(x: 1, y: 2, dx: 0, dy: -40.25))
                == ["type": "scroll", "x": 1, "y": 2, "dx": 0, "dy": -40.3])
        #expect(try object(.text("hi")) == ["type": "text", "text": "hi"])
        #expect(try object(.fill("")) == ["type": "fill", "text": ""])
        #expect(try object(.key(.enter)) == ["type": "key", "key": "Enter"])
        #expect(try object(.navigate(.reload)) == ["type": "navigate", "action": "reload"])
        #expect(
            try object(.navigate(.url("https://kestrel.example")))
                == ["type": "navigate", "url": "https://kestrel.example"])
        #expect(
            try object(.viewport(width: 402, height: 640.04, keyboard: 0))
                == ["type": "viewport", "width": 402, "height": 640])
        #expect(
            try object(.viewport(width: 402, height: 640, keyboard: 336))
                == ["type": "viewport", "width": 402, "height": 640, "keyboard": 336])
    }

    @Test("what waits to go up joins moves, scrolls and sizes, and never holds a tap behind them")
    func outbox() {
        var outbox = InputOutbox()
        outbox.push(.tap(x: 1, y: 1))
        outbox.push(.scroll(x: 5, y: 5, dx: 0, dy: 10))
        outbox.push(.scroll(x: 6, y: 6, dx: 2, dy: 20))
        outbox.push(.touch(.move, x: 1, y: 2))
        outbox.push(.touch(.move, x: 3, y: 4))
        outbox.push(.viewport(width: 402, height: 640, keyboard: 100))
        outbox.push(.viewport(width: 402, height: 640, keyboard: 336))
        outbox.push(.key(.enter))
        outbox.push(.key(.enter))
        #expect(
            outbox.waiting == [
                .tap(x: 1, y: 1), .scroll(x: 6, y: 6, dx: 2, dy: 30), .touch(.move, x: 3, y: 4),
                .viewport(width: 402, height: 640, keyboard: 336), .key(.enter), .key(.enter),
            ])
        #expect(outbox.next() == .tap(x: 1, y: 1))
        outbox.clear()
        #expect(outbox.isEmpty && outbox.next() == nil)
    }

    @Test(
        "the live view keeps the latest picture, forgets the focus on another page, and reconnects")
    func stream() async throws {
        let first = FakeSocket()
        first.script([
            .message(
                .text(
                    Data(
                        #"{"type":"view","url":"https://a.example/","width":390,"height":844}"#.utf8
                    ))),
            .message(.binary(Data([1]))),
            .message(
                .text(
                    Data(
                        #"{"type":"focus","field":{"kind":"email","label":"Email","box":{"x":16,"y":200,"width":358,"height":48},"length":4}}"#
                            .utf8))),
            .closed(1006),
        ])
        let second = FakeSocket()
        second.script([
            .message(.binary(Data([2]))),
            .message(
                .text(
                    Data(
                        #"{"type":"view","url":"https://a.example/next","width":390,"height":844}"#
                            .utf8))),
            .message(
                .text(Data(#"{"type":"refused","message":"Take over the page first."}"#.utf8))),
        ])
        let sockets = Mutex([first, second])
        let stream = BrowserStream(connect: { sockets.withLock { $0.removeFirst() } })
        stream.start()
        for _ in 0..<200 where stream.focus == nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(stream.focus?.kind == .email && stream.focus?.length == 4)
        for _ in 0..<200 where stream.endReason == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(stream.endReason == "The browser stopped.", "the server closed it normally")
        #expect(stream.picture == Data([2]) && stream.pictures == 2)
        #expect(stream.view?.url == "https://a.example/next")
        #expect(stream.focus == nil, "another page: the field is gone")
        #expect(stream.refusal == "Take over the page first.")
    }

    @Test("a stream the server turns away, or whose browser is off, says why")
    func refusedStream() async throws {
        let socket = FakeSocket()
        socket.script([.refused(403)])
        let stream = BrowserStream(connect: { socket })
        stream.start()
        for _ in 0..<100 where stream.endReason == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(stream.endReason == "Your server didn't accept Ari's token.")

        let off = FakeSocket()
        off.script([.closed(4503)])
        let offStream = BrowserStream(connect: { off })
        offStream.start()
        for _ in 0..<100 where offStream.endReason == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(offStream.endReason == "Kumo's browser isn't on, on your server.")
    }
}

/// The server's browser, as the hands reach it.
private final class FakeHands: HandsBackend, @unchecked Sendable {
    private let state = Mutex<(calls: [String], refuses: Bool)>(([], false))

    private static let noPage = ItoProblem.refused(
        status: 502,
        problem: Wire.Problem(title: "The browser has no page open.", status: 502, code: .upstream),
        retryAfter: nil)

    var calls: [String] { state.withLock { $0.calls } }
    var refuses: Bool {
        get { state.withLock { $0.refuses } }
        set { state.withLock { $0.refuses = newValue } }
    }

    func takeOver() async throws(ItoProblem) -> Wire.BrowserState {
        if refuses { throw Self.noPage }
        state.withLock { $0.calls.append("take") }
        return Wire.BrowserState(state: "taken", site: "https://northwind-rail.example/login")
    }

    func handBack() async throws(ItoProblem) -> Wire.BrowserState {
        state.withLock { $0.calls.append("hand back") }
        return Wire.BrowserState(state: "idle")
    }

    func stopTask() async throws(ItoProblem) -> Wire.BrowserState {
        if refuses { throw Self.noPage }
        state.withLock { $0.calls.append("stop") }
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
