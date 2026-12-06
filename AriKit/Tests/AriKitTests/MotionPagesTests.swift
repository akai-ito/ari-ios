import Foundation
import Testing

@testable import AriKit

/// The pages of things in motion and of pages Kumo made: read from ito-core's own answers, your
/// ticks shown at once and taken back when the server refuses, a thing forgotten since, and the
/// pinned line.
@MainActor
@Suite("Motion pages")
struct MotionPagesTests {
    private static let errand = "motion/kumo-keeps-an-errand-in-motion.json"

    private static func pages(_ server: StubServer, store: Store = Store()) throws -> MotionPages {
        MotionPages(
            ito: Ito(
                address: try ServerAddress("http://127.0.0.1:8787"), token: Token("t"),
                transport: server),
            store: store,
            defaults: UserDefaults(suiteName: "motion-pages-\(UUID().uuidString)")!)
    }

    @Test("ito-core's errand opens as its kind, with your tick on its to-do list")
    func opens() async throws {
        let detail = try Samples.answer(in: Self.errand, to: "/v1/motion/mo_1")
        let server = StubServer(answers: ["GET /v1/motion/mo_1": detail])
        let store = Store()
        let pages = try Self.pages(server, store: store)
        try await pages.open("mo_1")
        let page = try #require(pages.details["mo_1"])
        guard case .other(let errand) = page.content else {
            Issue.record("not an errand")
            return
        }
        #expect(errand.about == "Find a scuba centre for this weekend")
        #expect(errand.todo.map(\.id) == ["t1", "t2"])
        #expect(page.state[OtherMatter.todoList]?["t1"]?.done == true)
        // What changed, newest first, each with the chat message it answered.
        #expect(page.changes.map(\.version) == [2, 1])
        #expect(pages.change("mo_1", version: 2)?.note == "Booked Halcyon Divers")
        #expect(pages.change("mo_1", version: 2)?.position == 4)
        #expect(pages.change("mo_1", version: 9) == nil)
        #expect(page.motion.position == 1)
        // The store keeps what the server sent, for the offline copy.
        #expect(store.motionDetails["mo_1"]?.motion.version == 2)
        #expect(store.motions["mo_1"]?.title == "Scuba this weekend")
    }

    @Test("a tick shows at once, goes to the server as a tap, and goes back when it's refused")
    func ticks() async throws {
        let detail = try Samples.answer(in: Self.errand, to: "/v1/motion/mo_1")
        let motion = try Samples.answer(in: Self.errand, to: "/v1/motion/mo_1/state")
        let server = StubServer(answers: [
            "GET /v1/motion/mo_1": detail, "PUT /v1/motion/mo_1/state": motion,
        ])
        let pages = try Self.pages(server)
        try await pages.open("mo_1")
        #expect(await pages.tick("mo_1", list: "todo", item: "t2", done: false))
        #expect(pages.details["mo_1"]?.state["todo"]?["t2"]?.done == false)
        let sent = try #require(await server.bodies.last)
        let tap = try Wire.decodeNow(Wire.Tap.self, from: sent)
        #expect(tap == Wire.Tap(list: "todo", item: "t2", done: false))

        await server.refuse("PUT /v1/motion/mo_1/state")
        #expect(!(await pages.tick("mo_1", list: "todo", item: "t1", done: false)))
        #expect(pages.details["mo_1"]?.state["todo"]?["t1"]?.done == true)
    }

    @Test("a thing forgotten since a line named it says so, and isn't shown")
    func forgotten() async throws {
        let pages = try Self.pages(StubServer(answers: [:]))
        try await pages.open("mo_9")
        #expect(pages.gone.contains("mo_9") && pages.details["mo_9"] == nil)
    }

    @Test("the pinned line is the newest pinned thing; swiped away, it's back when Kumo changes it")
    func pinned() throws {
        let store = Store()
        let pages = try Self.pages(StubServer(answers: [:]), store: store)
        store.motions = [
            "rome": Samples.motion("rome", .trip, changed: "2026-11-10T09:00:00Z"),
            "boiler": Samples.motion("boiler", .caseFile, changed: "2026-11-12T09:00:00Z"),
            "quiet": Samples.motion(
                "quiet", .other, changed: "2026-11-13T09:00:00Z", pinned: false),
            "done": Samples.motion(
                "done", .trip, outcome: .achieved, changed: "2026-11-14T09:00:00Z",
                ended: "2026-11-14T09:00:00Z"),
        ]
        #expect(pages.pinned?.motion.id == "boiler" && pages.pinned?.more == 1)
        pages.dismiss(try #require(store.motions["boiler"]))
        #expect(pages.pinned?.motion.id == "rome" && pages.pinned?.more == 0)
        store.motions["boiler"] = Samples.motion(
            "boiler", .caseFile, changed: "2026-11-15T09:00:00Z", version: 2)
        #expect(pages.pinned?.motion.id == "boiler")
    }

    @Test("a tick on a page Kumo made shows at once, and goes back when it's refused")
    func madeTicks() async throws {
        let at = "2026-12-04T14:32:00Z"
        let detail = try Samples.answer(
            in: "motion/kumo-makes-a-page-you-tick.json", to: "/v1/made/md_1")
        let made = try Samples.answer(
            in: "motion/kumo-makes-a-page-you-tick.json", to: "/v1/made/md_1/state")
        let server = StubServer(answers: [
            "GET /v1/made/md_1": detail, "PUT /v1/made/md_1/state": made,
        ])
        let pages = try Self.pages(server)
        try await pages.openMade("md_1")
        #expect(pages.made["md_1"]?.state.isTicked("i1") == true)
        #expect(await pages.tick(made: "md_1", item: "i1", done: false))
        #expect(pages.made["md_1"]?.state.isTicked("i1") == false)
        #expect(pages.made["md_1"]?.state.tickedAt("i1") == nil)
        #expect(await pages.tick(made: "md_1", item: "i1", done: true, at: Samples.date(at)))
        #expect(pages.made["md_1"]?.state.tickedAt("i1") == Samples.date(at))
        #expect(await pages.tick(made: "md_1", item: "i1", done: false))
        await server.refuse("PUT /v1/made/md_1/state")
        #expect(!(await pages.tick(made: "md_1", item: "i1", done: true)))
        #expect(pages.made["md_1"]?.state.isTicked("i1") == false)
    }
}

/// A server that answers each request from a table, says 404 to anything else, and keeps the
/// bodies it was sent.
private actor StubServer: Transport {
    private var answers: [String: Data]
    private var refused: Set<String> = []
    private(set) var bodies: [Data] = []

    init(answers: [String: Data]) { self.answers = answers }

    func refuse(_ request: String) { refused.insert(request) }

    func send(_ request: HTTPRequest, to base: URL) async throws -> HTTPResponse {
        let key = "\(request.method.rawValue) \(request.path)"
        if let body = request.body { bodies.append(body) }
        if refused.contains(key) { return HTTPResponse(status: 500) }
        guard let answer = answers[key] else { return HTTPResponse(status: 404) }
        return HTTPResponse(
            status: 200, headers: ["content-type": "application/json"], body: answer)
    }

    func open(_ request: HTTPRequest, to base: URL) async throws -> HTTPStream {
        throw URLError(.unsupportedURL)
    }
}
