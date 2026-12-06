import CoreGraphics
import Foundation
import Testing

@testable import AriKit

/// Answers Life's requests from a table of methods and paths, says 404 to anything else, and
/// keeps what it was asked.
private actor LifeServer: Transport {
    private var routes: [String: (Int, String)]
    private(set) var asked: [String] = []

    init(_ routes: [String: (Int, String)]) { self.routes = routes }

    nonisolated var ito: Ito {
        Ito(
            address: try! ServerAddress("http://127.0.0.1:8787"), token: Token("t"), transport: self
        )
    }

    func set(_ key: String, _ status: Int, _ body: String) { routes[key] = (status, body) }

    func send(_ request: HTTPRequest, to base: URL) async throws -> HTTPResponse {
        let key = "\(request.method.rawValue) \(request.path)"
        asked.append(key)
        let (status, body) = routes[key] ?? (404, #"{"title":"No such thing.","status":404}"#)
        return HTTPResponse(
            status: status, headers: ["content-type": "application/json"], body: Data(body.utf8))
    }

    func open(_ request: HTTPRequest, to base: URL) async throws -> HTTPStream {
        throw URLError(.unsupportedURL)
    }
}

/// A place as ito-core sends it.
private func place(_ id: String, _ name: String?, kind: String, hours: Double, home: Bool = false)
    -> String
{
    let named = name.map { #""\#($0)""# } ?? "null"
    return
        #"{"id":"\#(id)","name":\#(named),"named_by":null,"apple_name":"\#(name ?? "Kestrel Lane") Kitchen","guess":null,"kind":"\#(kind)","home":\#(home),"latitude":55.95,"longitude":-3.2,"radius":40,"hours":\#(hours),"visits":3,"first_visit":"2026-10-02T19:30:00.000Z","last_visit":"2026-11-20T19:40:00.000Z","locality":"Edinburgh","country":"United Kingdom","country_code":"GB"}"#
}

private func visit(_ id: String, _ place: String, _ from: String, _ to: String?) -> String {
    let left = to.map { #""\#($0)""# } ?? "null"
    return
        #"{"id":"\#(id)","place":"\#(place)","candidates":[],"arrived_at":"\#(from)","departed_at":\#(left),"latitude":55.95,"longitude":-3.2,"accuracy":20.0}"#
}

private func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

@Suite("Life: places and days")
@MainActor
struct LifePlacesTests {
    @Test("a week's places and heat come for the range, and naming a place shows at once")
    func weekThenRename() async throws {
        let week = LifeCalendar.range(.week, around: "2026-11-24")
        #expect(week.from == "2026-11-23" && week.to == "2026-11-29")
        let server = LifeServer([
            "GET /v1/places?start=2026-11-23&end=2026-11-29": (
                200,
                #"{"places":[\#(place("p_home", "Home", kind: "unknown", hours: 160, home: true)),\#(place("p_orrin", nil, kind: "unknown", hours: 2.5))],"cursor":4}"#
            ),
            "GET /v1/heat?start=2026-11-23&end=2026-11-29&precision=6": (
                200,
                #"{"start":"2026-11-23","end":"2026-11-29","precision":6,"full":60,"cells":[{"cell":"gcvwr3","latitude":55.94,"longitude":-3.19,"hours":60,"glow":1,"south":55.937,"west":-3.195,"north":55.943,"east":-3.184}]}"#
            ),
            "PATCH /v1/places/p_orrin": (
                200, place("p_orrin", "Orrin's", kind: "restaurant", hours: 2.5)
            ),
        ])
        let life = LifePlaces(ito: server.ito, store: Store())
        await life.refresh(week)
        #expect(life.loads[week] == .loaded)
        #expect(life.places[week]?.map(\.id) == ["p_home", "p_orrin"])
        #expect(life.home?.id == "p_home", "the server's home is home, whatever its kind")
        #expect(life.places[week]?.last?.title == "Kestrel Lane Kitchen")
        #expect(life.sent["p_orrin"]?.name == nil, "what the server sent, for the guesser")
        let cell = try #require(life.heats[week]?.cells.first)
        // The cell's edges are the server's, as it drew them.
        #expect(cell.west == -3.195 && cell.east == -3.184)
        #expect(cell.south == 55.937 && cell.north == 55.943)
        #expect(await life.rename("p_orrin", to: "Orrin's"))
        #expect(life.places[week]?.last?.title == "Orrin's")
        #expect(life.places[week]?.last?.kind == .restaurant)
    }

    @Test("not a place takes it out of every list")
    func notAPlace() async {
        let range = LifeCalendar.range(.month, around: "2026-11-24")
        let server = LifeServer([
            "GET /v1/places?start=2026-11-01&end=2026-11-30": (
                200,
                #"{"places":[\#(place("p_bus", nil, kind: "unknown", hours: 1))],"cursor":1}"#
            ),
            "PATCH /v1/places/p_bus": (200, place("p_bus", nil, kind: "unknown", hours: 1)),
        ])
        let life = LifePlaces(ito: server.ito, store: Store())
        await life.refresh(range)
        #expect(life.all.count == 1)
        #expect(await life.notAPlace("p_bus"))
        #expect(life.all.isEmpty)
        #expect(life.places[range]?.isEmpty == true)
    }

    @Test("a day's thread reads its stops and moves, each move timed by the stops around it")
    func dayThread() async throws {
        let server = LifeServer([
            "GET /v1/days/2026-11-24": (
                200,
                #"{"day":"2026-11-24","items":[{"visit":\#(visit("v1", "p_home", "2026-11-23T22:30:00.000Z", "2026-11-24T08:00:00.000Z")),"place":\#(place("p_home", "Home", kind: "home", hours: 160, home: true)),"move":null},{"visit":null,"place":null,"move":{"minutes":20,"kilometres":1.34}},{"visit":\#(visit("v2", "p_cafe", "2026-11-24T08:20:00.000Z", nil)),"place":\#(place("p_cafe", "The café", kind: "cafe", hours: 4)),"move":null}]}"#
            )
        ])
        let life = LifePlaces(ito: server.ito, store: Store())
        await life.refresh(day: "2026-11-24")
        let day = try #require(life.days["2026-11-24"])
        #expect(day.stops.map(\.place) == ["p_home", "p_cafe"])
        #expect(day.stops[0].placeKind == .home && day.stops[0].minutes == 570)
        #expect(day.stops[1].here, "a visit that hasn't ended is where you are")
        let move = try #require(day.moves.first)
        #expect(move.metres == 1340 && move.minutes == 20)
        #expect(move.startedAt == date("2026-11-24T08:00:00Z"))
        #expect(move.endedAt == date("2026-11-24T08:20:00Z"))
        #expect(LifeReading.move(move) == "20\u{00A0}min · 1.3\u{00A0}km")
        #expect(LifeReading.daySubtitle(day).hasSuffix("2 places · 1.3\u{00A0}km"))
    }
}

@Suite("Life: people")
@MainActor
struct LifePeopleTests {
    private static let people =
        #"{"circles":[{"name":"Friends","people":[{"address":"memory:people/leo","name":"Leo","gist":"Your running partner","circle":null,"contact":"c-leo","photo":true,"changed_at":"2026-12-04T09:00:00.000Z"}]},{"name":"Family","people":[]}],"count":1,"linked":1,"cursor":2}"#

    @Test("the circles come in your order, and a new order shows at once")
    func order() async {
        let server = LifeServer([
            "GET /v1/people": (200, Self.people),
            "PUT /v1/people/circles": (200, #"{"circles":["Family","Friends"]}"#),
        ])
        let life = LifePeople(ito: server.ito)
        await life.refresh()
        #expect(life.people?.circles.map(\.name) == ["Friends", "Family"])
        let leo = life.summary("leo")
        #expect(leo?.circle == "Friends", "someone without a circle is listed under theirs")
        #expect(leo?.photo == "c-leo" && leo?.contact == "c-leo", "their card's photo")
        #expect(leo?.id.page == "memory:people/leo")
        #expect(await life.reorder(["Family", "Friends"]))
        #expect(await server.asked.contains("PUT /v1/people/circles"))
    }

    @Test("a refused order goes back")
    func refused() async {
        let server = LifeServer(["GET /v1/people": (200, Self.people)])
        let life = LifePeople(ito: server.ito)
        await life.refresh()
        #expect(!(await life.reorder(["Family", "Friends"])))
        #expect(life.people?.circles.map(\.name) == ["Friends", "Family"])
    }

    @Test("someone's page has their card, its photo and what Kumo knows")
    func page() async throws {
        let server = LifeServer([
            "GET /v1/people/leo": (
                200,
                #"{"person":{"address":"memory:people/leo","name":"Leo","gist":null,"circle":"Friends","contact":"c-leo","photo":true,"changed_at":null},"markdown":"Leo runs.\n","card":{"name":"Leo Marsh","emails":["leo@example.com"],"phones":["+44 7700 900123"],"addresses":["1 Kestrel Lane, Edinburgh"],"birthday":null,"work":"Halcyon"}}"#
            )
        ])
        let life = LifePeople(ito: server.ito)
        let page = try await life.page("leo")
        #expect(page.page == "memory:people/leo" && page.markdown == "Leo runs.\n")
        #expect(page.card?.uid == "c-leo" && page.card?.photo == "c-leo")
        #expect(page.card?.orderedPhones == ["+44 7700 900123"])
        #expect(page.card?.addresses.first?.line == "1 Kestrel Lane, Edinburgh")
        #expect(page.together == nil && page.moments.isEmpty, "not on the wire yet")
        #expect(life.pages["leo"] == page)
    }
}

@Suite("Life: words and readings")
@MainActor
struct LifeWordsTests {
    @Test("people's words: when last seen, what's coming up and how soon")
    func peopleWords() {
        let today = "2026-11-24"
        #expect(
            LifeReading.lastSeen(
                LastSeen(day: today, kind: .place, at: date("2026-11-24T08:00:00Z"), what: "home"),
                today: today
            ).hasSuffix("· home"))
        #expect(
            LifeReading.lastSeen(LastSeen(day: "2026-11-23", kind: .chat), today: today)
                == "Yesterday")
        #expect(
            LifeReading.lastSeen(
                LastSeen(day: "2026-11-19", kind: .journal, what: "his place"), today: today)
                == "Thursday · his place")
        #expect(
            LifeReading.lastSeen(LastSeen(day: "2026-08-10", kind: .journal), today: today)
                == "Not since August")
        let birthday = PersonComingUp(kind: .birthday, day: "2026-12-04", title: "x")
        #expect(LifeReading.comingUp(birthday, today: today) == "Birthday · Fri 4")
        #expect(LifeReading.soon(birthday, today: today))
        #expect(!LifeReading.soon(birthday, today: "2026-11-01"))
        let run = PersonComingUp(
            kind: .event, day: today, at: date("2026-11-24T17:30:00Z"), title: "Run with Leo")
        #expect(LifeReading.comingUp(run, today: today, name: "Leo") == "Run tonight")
        let christmas = PersonComingUp(
            kind: .event, day: "2026-12-23", title: "Mum's here for Christmas")
        let words = LifeReading.comingUpWords(christmas, today: today, name: "Mum")
        #expect(words.title == "Here for Christmas")
        #expect(words.separator + words.when == " · 23 Dec", "the date is its own part, never cut")
    }

    @Test("a coming-up title without the person's own name")
    func withoutName() {
        #expect(LifeReading.without(name: "Leo", in: "Run with Leo") == "Run")
        #expect(LifeReading.without(name: "Tilly", in: "Tilly's back in town") == "Back in town")
        #expect(
            LifeReading.without(name: "Omar", in: "Dinner with Omar and Leo") == "Dinner with Leo")
        #expect(
            LifeReading.without(name: "Omar Haddad", in: "Five-a-side with Omar") == "Five-a-side")
        #expect(
            LifeReading.without(name: "Clara Voss", in: "Northwind's answer")
                == "Northwind's answer")
        #expect(
            LifeReading.without(name: "Leo", in: "Leo") == "Leo", "nothing left keeps the title")
        #expect(LifeReading.without(name: "Leo", in: "Leonie's party") == "Leonie's party")
    }

    @Test("Kumo's line about who's drifting comes only from what's known")
    func driftLine() {
        let people = [
            PersonSummary(
                id: "mira", name: "Mira", circle: "Partner",
                lastSeen: LastSeen(day: "2026-11-24", kind: .place)),
            PersonSummary(
                id: "tilly", name: "Tilly", circle: "Friends",
                lastSeen: LastSeen(day: "2026-08-22", kind: .journal),
                comingUp: [
                    PersonComingUp(kind: .event, day: "2026-12-03", title: "Tilly's back in town")
                ]),
            PersonSummary(
                id: "omar", name: "Omar", circle: "Friends",
                lastSeen: LastSeen(day: "2026-07-12", kind: .journal)),
        ]
        #expect(
            LifeReading.drift(people, today: "2026-11-24")
                == "Tilly's drifted: not since August. Back in town on Thu 3. Omar too, not since July."
        )
        #expect(LifeReading.drift(Array(people.prefix(1)), today: "2026-11-24") == nil)
    }

    @Test("durations and a place's visits read plainly")
    func placeWords() throws {
        #expect(LifeReading.duration(minutes: 50) == "50\u{00A0}min")
        #expect(LifeReading.duration(minutes: 245) == "4\u{00A0}h\u{00A0}05")
        #expect(LifeReading.hours(159.6) == "160\u{00A0}h")
        #expect(LifeReading.distance(metres: 1340) == "1.3\u{00A0}km")
        let wire = try Wire.decodeNow(
            Wire.PlacePage.self,
            from: Data(
                #"{"place":\#(place("p_orrin", "Orrin's", kind: "restaurant", hours: 7.5)),"visits":[\#(visit("v1", "p_orrin", "2026-11-20T19:40:00.000Z", "2026-11-20T22:10:00.000Z")),\#(visit("v2", "p_orrin", "2026-10-09T19:30:00.000Z", "2026-10-09T22:00:00.000Z")),\#(visit("v3", "p_orrin", "2026-10-02T19:30:00.000Z", "2026-10-02T22:00:00.000Z"))],"line":"You come back for the fig thing."}"#
                    .utf8))
        let page = PlacePage(wire)
        #expect(
            LifeReading.visits(page)
                == "3 visits since October · Fridays, about\u{00A0}2\u{00A0}h\u{00A0}30",
            "a duration never breaks across lines")
        #expect(page.companions.isEmpty && page.moment == nil)
        #expect(page.line == "You come back for the fig thing.")
        #expect(LifeReading.naming(page.place) == "My name for it · Apple calls it Orrin's Kitchen")
        let full = PlacePage(
            place: page.place, visits: [],
            companions: [
                PlaceCompanion(person: "omar", name: "Omar", visits: 2, last: "2026-11-20"),
                PlaceCompanion(person: "leo", name: "Leo", visits: 1, last: "2026-10-06"),
                PlaceCompanion(
                    person: "mira", name: "Mira", visits: 0,
                    next: .init(day: "2026-11-24", at: date("2026-11-24T19:30:00Z"))),
            ])
        #expect(
            LifeReading.companions(full, today: "2026-11-24")
                == "Omar twice, Leo once · Mira tonight")
    }

    @Test("search without a source, or on a server without search, says it's waiting")
    func searchWaits() async {
        let search = LifeSearch()
        await search.search("dinner with Omar")
        #expect(search.state == .unavailable)
        struct Refused: LifeSearching {
            func search(_ text: String) async throws(ItoProblem) -> SearchAnswer {
                throw .refused(status: 404, problem: nil, retryAfter: nil)
            }
        }
        search.source = Refused()
        await search.search("dinner")
        #expect(search.state == .unavailable)
        search.clear()
        #expect(search.state == .idle)
    }

    @Test("a search's days come from the journal pages it found, in order")
    func searchDays() {
        let found =
            "[memory:journal/2026-11-27]\n2026-11-27\n\nDinner at Orrin's with Leo. The fig thing.\n\n[memory:portrait]\nPortrait\n\nYou plan in bursts.\n\n[memory:journal/2026-12-02]\n2026-12-02\n\nA long day at Northwind."
        let days = SearchDay.days(in: found)
        #expect(days.map(\.day) == ["2026-11-27", "2026-12-02"])
        #expect(days[0].journal == "memory:journal/2026-11-27")
        #expect(days[0].excerpt == "Dinner at Orrin's with Leo. The fig thing.")
        #expect(SearchDay.days(in: "").isEmpty)
    }
}

@Suite("Life against the golden transcripts")
@MainActor
struct LifeTranscriptTests {
    private static let life = "life/kumo-writes-its-lines-in-life.json"
    private static let people = "places/people-and-life-read-what-kumo-keeps.json"

    /// What the server answered a GET in a transcript: the place's page, not its rename.
    private static func got(in transcript: String, _ path: String) throws -> Data {
        let file = WireTranscriptTests.transcripts.appending(path: transcript)
        let read = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        let steps = (read as? [String: Any])?["steps"] as? [[String: Any]] ?? []
        for (index, step) in steps.enumerated() {
            guard let app = step["app"] as? [String: Any], app["method"] as? String == "GET",
                app["path"] as? String == path, index + 1 < steps.count,
                let body = (steps[index + 1]["server"] as? [String: Any])?["body"]
            else { continue }
            return try JSONSerialization.data(withJSONObject: body)
        }
        throw URLError(.fileDoesNotExist)
    }

    @Test("ito-core's days, place, search and what it knows about you read into Life's shapes")
    func life() throws {
        let days = LifeDays(
            try Wire.decodeNow(
                Wire.LifeDays.self,
                from: try Samples.answer(
                    in: Self.life, to: "/v1/life/days?start=2026-11-23&end=2026-12-04")))
        #expect(days.line == "Orrin's with Leo, then a long week at Northwind.")
        #expect(days["2026-12-02"]?.journal == "memory:journal/2026-12-02")
        let page = PlacePage(
            try Wire.decodeNow(
                Wire.PlacePage.self, from: try Self.got(in: Self.life, "/v1/places/p_1")))
        #expect(page.place.title == "Orrin's" && page.place.namedBy == .you)
        #expect(page.visits.first?.minutes == 180)
        let found = SearchAnswer(
            try Wire.decodeNow(
                Wire.LifeSearch.self,
                from: try Samples.answer(in: Self.life, to: "/v1/life/search?query=Orrin%27s")))
        #expect(found.answer == "Orrin's, last Friday, with Leo.")
        #expect(found.days.map(\.day) == ["2026-11-27", "2026-12-02"])
        #expect(found.places.map(\.id) == ["p_1"])
        let about = AboutYou(
            try Wire.decodeNow(
                Wire.AboutYou.self,
                from: try Samples.answer(in: Self.life, to: "/v1/life/about-you")))
        #expect(about.portrait?.address == "memory:portrait")
        #expect(about.tastes.map(\.text) == ["Figs"])
    }

    @Test("ito-core's people and a person read into Life's shapes")
    func people() throws {
        let people = People(
            try Wire.decodeNow(
                Wire.PeopleRead.self, from: try Samples.answer(in: Self.people, to: "/v1/people")))
        #expect(people.circles.map(\.name) == ["running club"])
        #expect(people.circles[0].people.map(\.id) == ["leo"])
        let leo = PersonPage(
            try Wire.decodeNow(
                Wire.PersonPage.self,
                from: try Samples.answer(in: Self.people, to: "/v1/people/leo")
            ))
        #expect(leo.person.name == "Leo" && leo.page == "memory:people/leo" && leo.card == nil)
    }
}

@Suite("Laying out Life's maps and orbits")
struct LifeLayoutTests {
    private let pill = CGSize(width: 70, height: 16)
    private let clear = CGRect(x: 0, y: 100, width: 400, height: 400)

    @Test("a name never covers Kumo: it goes under Kumo's place")
    func clearOfKumo() {
        let office = CGPoint(x: 200, y: 300)
        let kumo = MapLabelLayout.kumo(at: office, size: 34)
        let above = MapLabelLayout.place(
            [MapLabelLayout.Item(point: office, size: pill, below: false)], clear: clear,
            avoiding: [kumo])
        let centre = try? #require(above[0])
        let rect = CGRect(
            x: (centre?.x ?? 0) - 35, y: (centre?.y ?? 0) - 8, width: 70, height: 16)
        #expect(!rect.intersects(kumo))
        #expect((centre?.y ?? 0) > office.y)
    }

    @Test("colliding names move aside by importance, and those that can't fit are left off")
    func collisions() {
        let point = CGPoint(x: 200, y: 300)
        let items = (0..<8).map { _ in MapLabelLayout.Item(point: point, size: pill) }
        let placed = MapLabelLayout.place(items, clear: clear)
        #expect(placed[0] == CGPoint(x: 200, y: 315), "the most important keeps its place")
        let shown = placed.compactMap(\.self)
        let rects = shown.map { CGRect(x: $0.x - 35, y: $0.y - 8, width: 70, height: 16) }
        for (i, a) in rects.enumerated() {
            for b in rects.dropFirst(i + 1) { #expect(!a.intersects(b)) }
        }
        #expect(shown.count < items.count)
    }

    @Test("a name under a control is left off, and none peeks out from under one")
    func underControls() {
        let placed = MapLabelLayout.place(
            [
                MapLabelLayout.Item(point: CGPoint(x: 350, y: 90), size: pill),
                MapLabelLayout.Item(point: CGPoint(x: 350, y: 104), size: pill, below: false),
            ], clear: clear)
        #expect(placed[0] == nil)
        let second = try? #require(placed[1])
        #expect((second?.y ?? 0) - 8 >= clear.minY)
    }

    @Test("orbits turn each ring so faces and names keep off each other")
    func orbits() {
        let face = OrbitLayout.Face(side: 36, name: CGSize(width: 40, height: 14))
        let centre = CGPoint(x: 181, y: 180)
        let radii: [CGFloat] = [38.5, 77, 115.5, 154]
        let rings = [1, 7, 5, 6].map { Array(repeating: face, count: $0) }
        let bounds = CGRect(x: 0, y: 0, width: 362, height: 360)
        let spots = OrbitLayout.spots(rings: rings, radii: radii, centre: centre, bounds: bounds)
        var rects: [CGRect] = []
        for (ring, list) in spots.enumerated() {
            for spot in list {
                let p = CGPoint(
                    x: centre.x + cos(spot.angle) * radii[ring],
                    y: centre.y + sin(spot.angle) * radii[ring])
                let nameY = p.y + face.nameOffset(above: spot.nameAbove)
                rects.append(CGRect(x: p.x - 18, y: p.y - 18, width: 36, height: 36))
                rects.append(CGRect(x: p.x - 20, y: nameY - 7, width: 40, height: 14))
            }
        }
        let overlap = rects.enumerated().reduce(CGFloat(0)) { sum, pair in
            rects.dropFirst(pair.offset + 1).reduce(sum) { total, other in
                let shared = pair.element.intersection(other)
                return total + (shared.isNull ? 0 : shared.width * shared.height)
            }
        }
        #expect(spots.map(\.count) == [1, 7, 5, 6])
        #expect(overlap < 150, "faces and names barely touch: \(overlap)")
    }
}
