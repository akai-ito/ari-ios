import AriKit
import Foundation
import Testing

/// Answers a few routes, slowly when asked, and remembers what was asked.
private actor SlowServer: Transport {
    private var routes: [String: (Int, String)]
    private var delay: Duration = .zero
    private(set) var asked: [HTTPRequest] = []

    init(_ routes: [String: (Int, String)]) { self.routes = routes }

    nonisolated var client: ItoClient {
        ItoClient(
            address: try! ServerAddress("http://127.0.0.1:8787"), token: Token("t"), transport: self
        )
    }

    func wait(_ delay: Duration) { self.delay = delay }

    func send(_ request: HTTPRequest, to base: URL) async throws -> HTTPResponse {
        asked.append(request)
        if delay > .zero { try await Task.sleep(for: delay) }
        let key = "\(request.method.rawValue) \(request.path)"
        let (status, body) =
            routes[key] ?? (404, #"{"error":{"code":"not_found","message":"No such thing."}}"#)
        return HTTPResponse(
            status: status, headers: ["ito-protocol": ProtocolVersion.supported.description],
            body: Data(body.utf8))
    }

    func open(_ request: HTTPRequest, to base: URL) async throws -> HTTPStream {
        throw URLError(.unsupportedURL)
    }
}

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

private let placeFields =
    #""kind":"unknown","latitude":43.72,"longitude":10.4,"radius":40,"hours":3,"visits":2,"first_visit":"2026-11-07T10:00:00.000Z","last_visit":"2026-11-08T10:00:00.000Z""#

@Suite("Round 3: places as the server names them")
struct PlaceTitleTests {
    @Test("an unnamed place shows the server's title, and never 'Somewhere unnamed'")
    func titles() throws {
        let titled = try decode(
            Place.self,
            #"{"id":"p1","title":"A spot in Lisbon","area":"Lisbon District",\#(placeFields),"guess":{"name":"Copperleaf","category":"Cafe","metres":18}}"#
        )
        #expect(titled.title == "A spot in Lisbon")
        #expect(titled.guess == PlaceGuess(name: "Copperleaf", category: "Cafe", metres: 18))
        #expect(!titled.wantsGuess, "a place with a guess isn't guessed again")

        // A server from before titles: where it is, from the phone's own words.
        let older = try decode(
            Place.self, #"{"id":"p2","locality":"Lisbon",\#(placeFields)}"#)
        #expect(older.title == "A spot in Lisbon")
        #expect(older.wantsGuess)
        let photos = try decode(
            Place.self,
            #"{"id":"p3","locality":"Marrakech","from_photos":true,\#(placeFields)}"#)
        #expect(photos.title == "Near Marrakech", "a spot known from photos is rougher")
        let nowhere = try decode(Place.self, #"{"id":"p4",\#(placeFields)}"#)
        #expect(nowhere.title == "A spot")
        let stop = try decode(
            PlaceStop.self,
            #"{"kind":"stop","place":"p1","place_kind":"unknown","latitude":43.72,"longitude":10.4,"minutes":30}"#
        )
        #expect(stop.title == "A spot")
    }

    @Test("Kumo's names say so, and a guess shows under an unnamed place")
    func namingWords() throws {
        let kumos = try decode(
            Place.self,
            #"{"id":"p1","name":"Mira's","named_by":"kumo","title":"Mira's",\#(placeFields)}"#)
        #expect(LifeReading.naming(kumos) == "Kumo named it")
        let guessed = try decode(
            Place.self,
            #"{"id":"p2","title":"A spot in Lisbon","locality":"Lisbon",\#(placeFields),"guess":{"name":"Orrin's"}}"#
        )
        #expect(LifeReading.placeDetail(guessed) == "Could be Orrin's", "the town's in the title")
    }

    @Test("a guess is sent as the spec has it, and the place comes back with it")
    func sendingAGuess() async throws {
        let server = SlowServer([
            "GET /v0/places?from=2026-11-01&to=2026-11-30": (
                200, #"{"places":[{"id":"p1","title":"A spot in Lisbon",\#(placeFields)}]}"#
            ),
            "PUT /v0/places/p1/guess": (
                200,
                #"{"place":{"id":"p1","title":"A spot in Lisbon",\#(placeFields),"guess":{"name":"Orrin's","category":"Restaurant","metres":18}}}"#
            ),
        ])
        let places = await LifePlaces(client: server.client)
        let month = LifeCalendar.range(.month, around: "2026-11-24")
        await places.refresh(month)
        #expect(await places.all.filter(\.wantsGuess).map(\.id) == ["p1"])
        try await places.guess(
            "p1", PlaceGuess(name: "Orrin's", category: "Restaurant", metres: 18))
        let sent = try #require(await server.asked.last)
        #expect(sent.method == .put && sent.path == "/v0/places/p1/guess")
        let body = try JSONSerialization.jsonObject(with: sent.body ?? Data()) as? [String: Any]
        #expect(body?["name"] as? String == "Orrin's" && body?["metres"] as? Int == 18)
        #expect(await places.places[month]?.first?.guess?.name == "Orrin's")
        #expect(await places.all.filter(\.wantsGuess).isEmpty)
    }
}

@Suite("Round 3: moves, trips and heat")
struct MovesAndTripsTests {
    private static func move(_ extra: String) throws -> PlaceMove {
        try decode(
            PlaceMove.self,
            #"{"kind":"move","started_at":"2026-11-29T18:30:00.000Z","ended_at":"2026-11-29T19:06:00.000Z","minutes":36,"metres":8200,"traced":true\#(extra)}"#
        )
    }

    @Test("a move reads as the server sends it: via its stations, a mode word only when sure")
    func moves() throws {
        let via = try Self.move(
            #","via":[{"place":"p_hm","title":"Haymarket","latitude":51.57,"longitude":-0.1,"minutes":4}]"#
        )
        #expect(LifeReading.move(via) == "36\u{00A0}min via Haymarket · 8.2\u{00A0}km")
        #expect(LifeReading.move(try Self.move("")) == "36\u{00A0}min · 8.2\u{00A0}km")
        #expect(
            LifeReading.move(try Self.move(#","mode":"walk""#))
                == "36\u{00A0}min walk · 8.2\u{00A0}km")
        // An older server's guesses from the speed say nothing they can't be sure of.
        #expect(
            LifeReading.move(try Self.move(#","mode":"ride""#)) == "36\u{00A0}min · 8.2\u{00A0}km")
        #expect(
            LifeReading.move(try Self.move(#","mode":"cycle""#)) == "36\u{00A0}min · 8.2\u{00A0}km")
        let changes = try Self.move(
            #","via":[{"place":"a","title":"Haymarket","latitude":0,"longitude":0,"minutes":2},{"place":"b","title":"Waverley","latitude":0,"longitude":0,"minutes":3},{"place":"c","title":"Leith Walk","latitude":0,"longitude":0,"minutes":2}]"#
        )
        #expect(
            LifeReading.move(changes)
                == "36\u{00A0}min via Haymarket, Waverley and 1 more · 8.2\u{00A0}km")
    }

    @Test("a trip carries the bounds of where you went; an older server's has none")
    func tripBounds() throws {
        let fields =
            #""id":"2026-10-03","from":"2026-10-03","to":"2026-10-08","days":6,"countries":[{"name":"Morocco","code":"MA"}],"cities":["Marrakech"],"latitude":31.63,"longitude":-7.99,"kilometres":2700"#
        let trip = try decode(
            AwayTrip.self,
            #"{\#(fields),"bounds":{"south":31.58,"west":-8.05,"north":31.68,"east":-7.93}}"#)
        #expect(
            trip.bounds == AwayTrip.Bounds(south: 31.58, west: -8.05, north: 31.68, east: -7.93))
        #expect(try decode(AwayTrip.self, "{\(fields)}").bounds == nil)
    }
}

@Suite("Round 3: Days follows today")
struct DaysFollowTodayTests {
    @Test("a new day moves Days on from the day before, and leaves a day you chose")
    func rollOver() {
        #expect(
            LifeCalendar.following("2026-11-28", known: "2026-11-28", today: "2026-11-29")
                == "2026-11-29")
        #expect(
            LifeCalendar.following("2026-11-20", known: "2026-11-28", today: "2026-11-29")
                == "2026-11-20", "a day you went back to stays")
        #expect(
            LifeCalendar.following("2026-11-28", known: "2026-11-28", today: "2026-11-28")
                == "2026-11-28")
        #expect(
            LifeCalendar.following("2026-11-25", known: "2026-11-25", today: "2026-11-29")
                == "2026-11-29", "back after days away, it's today")
    }

    @Test("the Desk's Plans cue shows the plan Kumo wakes up for next")
    func nextPlan() throws {
        func plan(_ id: String, _ at: String) throws -> WakeUp {
            try decode(
                WakeUp.self,
                #"{"id":"\#(id)","at":"\#(at)","what":"Look","why":"Because","by":"kumo","source":{"kind":"chat","title":""},"set_at":"2026-11-28T09:00:00.000Z"}"#
            )
        }
        let now = try #require(ISO8601DateFormatter().date(from: "2026-11-29T12:00:00Z"))
        let plans = [
            try plan("late", "2026-11-30T09:00:00.000Z"),
            try plan("gone", "2026-11-29T08:00:00.000Z"),
            try plan("soon", "2026-11-29T18:00:00.000Z"),
        ]
        #expect(PlanReading.next(plans, now: now)?.id == "soon")
        #expect(PlanReading.next([try plan("gone", "2026-11-29T08:00:00.000Z")], now: now) == nil)
    }
}

@Suite("Round 3: an answer shows at once")
@MainActor
struct AnsweringAtOnceTests {
    private static let understanding = #"""
        {"tracks":[],"recent":[],"questions":[
        {"id":"q1","track":"places","state":"open","understood":"","missing":"What was it?","why":"","options":["Mira's","A class"],"asked_at":"2026-11-24T09:00:00.000Z","changed_at":"2026-11-24T09:00:00.000Z","kind":"place","place":{"place":"p_dalry","latitude":55.94,"longitude":-3.22,"arrived_at":"2026-11-17T19:40:00.000Z","minutes":120,"visits":4,"hours":8,"title":"A spot in Leith","guess":"Mira's"}},
        {"id":"q2","track":"places","state":"open","understood":"","missing":"And this one?","why":"","options":["Gym"],"asked_at":"2026-11-25T09:00:00.000Z","changed_at":"2026-11-25T09:00:00.000Z"}]}
        """#
    private static let answered =
        #"{"question":{"id":"q1","track":"places","state":"answered","understood":"","missing":"What was it?","why":"","options":["Mira's","A class"],"asked_at":"2026-11-24T09:00:00.000Z","changed_at":"2026-11-29T21:00:00.000Z","answer":{"at":"2026-11-29T21:00:00.000Z","picked":["Mira's"]}}}"#

    @Test("the card confirms the moment you tap, moves on after a beat, before the server answers")
    func confirmsAtOnce() async throws {
        let server = SlowServer([
            "GET /v0/understanding": (200, Self.understanding),
            "POST /v0/understanding/questions/q1/answer": (200, Self.answered),
        ])
        let understanding = UnderstandingYou(client: server.client)
        understanding.beat = .milliseconds(40)
        await understanding.refresh()
        #expect(understanding.waiting == 2)
        #expect(understanding.current?.questions.first?.place?.guess == "Mira's")
        await server.wait(.milliseconds(400))

        understanding.send("q1", QuestionReply(picked: ["Mira's"]))
        try await Task.sleep(for: .milliseconds(10))
        #expect(understanding.confirming["q1"]?.words == "Mira's", "confirmed at once")
        #expect(understanding.asked.map(\.id) == ["q1", "q2"], "in its place while it confirms")
        #expect(understanding.waiting == 1)

        try await Task.sleep(for: .milliseconds(120))
        #expect(understanding.confirming["q1"] == nil)
        #expect(understanding.asked.map(\.id) == ["q2"], "moved on, though the server hasn't said")

        try await Task.sleep(for: .milliseconds(500))
        #expect(understanding.asked.map(\.id) == ["q2"])
        #expect(understanding.settled.first?.id == "q1")
    }

    @Test("an answer that doesn't get through comes back, saying why")
    func unsentComesBack() async throws {
        let server = SlowServer(["GET /v0/understanding": (200, Self.understanding)])
        let understanding = UnderstandingYou(client: server.client)
        understanding.beat = .seconds(5)
        await understanding.refresh()
        await #expect(throws: RequestError.self) {
            try await understanding.answer("q1", QuestionReply(notSure: true))
        }
        #expect(understanding.confirming["q1"] == nil)
        #expect(understanding.unsent["q1"] != nil)
        #expect(understanding.asked.map(\.id) == ["q1", "q2"], "asking again")
    }
}
