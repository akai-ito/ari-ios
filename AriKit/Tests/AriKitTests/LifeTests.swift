import AriKit
import Foundation
import Testing

/// Answers Life's requests from a table of paths, and remembers what was asked.
private actor LifeServer: Transport {
    private var routes: [String: (Int, String)]
    private(set) var asked: [HTTPRequest] = []

    init(_ routes: [String: (Int, String)]) { self.routes = routes }

    nonisolated var client: ItoClient {
        ItoClient(
            address: try! ServerAddress("http://127.0.0.1:8787"), token: Token("t"), transport: self
        )
    }

    func set(_ path: String, _ status: Int, _ body: String) { routes[path] = (status, body) }

    func send(_ request: HTTPRequest, to base: URL) async throws -> HTTPResponse {
        asked.append(request)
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

private func place(_ id: String, _ name: String?, kind: String, hours: Double) -> String {
    let named = name.map { #""name":"\#($0)","# } ?? ""
    return
        #"{"id":"\#(id)",\#(named)"apple_name":"\#(name ?? "A street") Kitchen","kind":"\#(kind)","latitude":55.95,"longitude":-3.2,"radius":40,"hours":\#(hours),"visits":3,"first_visit":"2026-10-02T19:30:00.000Z","last_visit":"2026-11-20T19:40:00.000Z","locality":"Edinburgh"}"#
}

@Suite("Life: places and days")
@MainActor
struct LifePlacesTests {
    @Test("a week's places and heat come for the range, and naming a place shows at once")
    func weekThenRename() async throws {
        let week = LifeCalendar.range(.week, around: "2026-11-24")
        #expect(week.from == "2026-11-23" && week.to == "2026-11-29")
        let places = "GET /v0/places?from=2026-11-23&to=2026-11-29"
        let server = LifeServer([
            places: (
                200,
                #"{"places":[\#(place("p_home", "Home", kind: "home", hours: 160)),\#(place("p_orrin", nil, kind: "unknown", hours: 2.5))]}"#
            ),
            "GET /v0/location/heat?from=2026-11-23&to=2026-11-29&precision=6": (
                200,
                #"{"from":"2026-11-23","to":"2026-11-29","precision":6,"full":10,"cells":[{"cell":"gcvwr3","latitude":55.94,"longitude":-3.19,"south":55.93,"west":-3.2,"north":55.95,"east":-3.18,"hours":60,"glow":1}]}"#
            ),
            "PATCH /v0/places/p_orrin": (
                200, #"{"place":\#(place("p_orrin", "Orrin's", kind: "restaurant", hours: 2.5))}"#
            ),
        ])
        let life = LifePlaces(client: server.client)
        await life.refresh(week)
        #expect(life.places[week]?.map(\.title) == ["Home", "A street Kitchen"])
        #expect(life.heats[week]?.cells.first?.glow == 1)
        #expect(life.loads[week] == .loaded)
        #expect(life.home?.id == "p_home")

        #expect(await life.rename("p_orrin", to: "Orrin's"))
        #expect(life.places[week]?.last?.title == "Orrin's")
        let patch = try #require(await server.asked.last)
        #expect(String(data: patch.body ?? Data(), encoding: .utf8) == #"{"name":"Orrin's"}"#)
    }

    @Test("not a place takes it out of every list")
    func notAPlace() async throws {
        let range = LifeCalendar.range(.month, around: "2026-11-24")
        let server = LifeServer([
            "GET /v0/places?from=2026-11-01&to=2026-11-30": (
                200, #"{"places":[\#(place("p_jam", nil, kind: "unknown", hours: 0.5))]}"#
            ),
            "PATCH /v0/places/p_jam": (
                200, #"{"place":\#(place("p_jam", nil, kind: "unknown", hours: 0.5))}"#
            ),
        ])
        let life = LifePlaces(client: server.client)
        await life.refresh(range)
        #expect(life.places[range]?.count == 1)
        #expect(await life.notAPlace("p_jam"))
        #expect(life.places[range]?.isEmpty == true)
        #expect(life.dropped == ["p_jam"])
        let body = await server.asked.last?.body
        #expect(String(data: body ?? Data(), encoding: .utf8) == #"{"not_a_place":true}"#)
    }

    @Test("a day's thread reads its stops and moves, and skips an item it doesn't know")
    func dayThread() async throws {
        let server = LifeServer([
            "GET /v0/location/days/2026-11-24": (
                200,
                #"{"day":"2026-11-24","items":[{"kind":"stop","place":"p_home","name":"Home","place_kind":"home","latitude":55.93,"longitude":-3.19,"departed_at":"2026-11-24T07:55:00.000Z","minutes":475},{"kind":"move","started_at":"2026-11-24T07:55:00.000Z","ended_at":"2026-11-24T08:10:00.000Z","minutes":15,"metres":1200,"traced":true,"mode":"walk"},{"kind":"teleport"},{"kind":"stop","place":"p_cafe","name":"The morning café","apple_name":"Copperleaf","place_kind":"cafe","latitude":55.94,"longitude":-3.19,"arrived_at":"2026-11-24T08:10:00.000Z","minutes":50,"here":true}]}"#
            ),
            "GET /v0/location/days/2026-11-24/trail": (
                200,
                #"{"day":"2026-11-24","points":[{"at":"2026-11-24T07:55:00.000Z","latitude":55.93,"longitude":-3.19}]}"#
            ),
        ])
        let life = LifePlaces(client: server.client)
        await life.refresh(day: "2026-11-24")
        let day = try #require(life.days["2026-11-24"])
        #expect(day.items.count == 3)
        #expect(day.stops.map(\.title) == ["Home", "The morning café"])
        #expect(life.trails["2026-11-24"]?.points.count == 1)
        #expect(LifeReading.daySubtitle(day) == "24 November · 2 places · 1.2\u{00A0}km")
        #expect(LifeReading.move(day.moves[0]) == "15\u{00A0}min walk · 1.2\u{00A0}km")
        #expect(LifeReading.stopDetail(day.stops[1]).hasPrefix("Copperleaf · Since "))
    }
}

@Suite("Life: people")
@MainActor
struct LifePeopleTests {
    private static let people =
        #"{"count":3,"linked":2,"circles":[{"name":"Friends","people":[{"id":"omar","name":"Omar","gist":"five-a-side","circle":"Friends","contact":"c-omar","photo":"0123456789abcdef01234567","last_seen":{"day":"2026-11-20","kind":"calendar","what":"Orrin's"},"coming_up":[{"kind":"birthday","day":"2027-01-09","title":"Omar's birthday"}]}]},{"name":"Family","people":[{"id":"mum","name":"Mum","circle":"Family","coming_up":[]}]},{"name":"Others","others":true,"people":[{"id":"sam","name":"Sam","circle":"Others","coming_up":[]}]}]}"#

    @Test("the circles come in your order, and a new order shows at once")
    func reorder() async throws {
        let server = LifeServer([
            "GET /v0/people": (200, Self.people),
            "PUT /v0/people/circles": (
                200,
                #"{"circles":[{"name":"Family","count":1},{"name":"Friends","count":1},{"name":"Others","count":1,"others":true}]}"#
            ),
        ])
        let life = LifePeople(client: server.client)
        await life.refresh()
        #expect(life.people?.circles.map(\.name) == ["Friends", "Family", "Others"])
        #expect(life.people?.circles.last?.others == true)
        #expect(life.summary("omar")?.photo == "0123456789abcdef01234567")

        #expect(await life.reorder(["Family", "Friends", "Others"]))
        let put = try #require(await server.asked.first { $0.method == .put })
        let body = try JSONSerialization.jsonObject(with: put.body ?? Data()) as? [String: Any]
        let names = (body?["circles"] as? [[String: Any]])?.compactMap { $0["name"] as? String }
        #expect(names == ["Family", "Friends", "Others"])
    }

    @Test("a refused order goes back")
    func refusedOrder() async {
        let server = LifeServer([
            "GET /v0/people": (200, Self.people),
            "PUT /v0/people/circles": (400, #"{"error":{"code":"invalid","message":"No."}}"#),
        ])
        let life = LifePeople(client: server.client)
        await life.refresh()
        #expect(await life.reorder(["Others", "Family", "Friends"]) == false)
        #expect(life.people?.circles.map(\.name) == ["Friends", "Family", "Others"])
    }

    @Test("someone's page has their card, moments and places")
    func page() async throws {
        let server = LifeServer([
            "GET /v0/people/omar": (
                200,
                #"{"person":{"id":"omar","name":"Omar","circle":"Friends","coming_up":[]},"page":"memory:people/omar","card":{"uid":"c-omar","name":"Omar Haddad","phones":[{"value":"07700 900142","label":"mobile"},{"value":"0131 496 0000","preferred":true}],"emails":[{"value":"omar@example.com"}],"addresses":[{"street":"21 Kestrel Lane","city":"Edinburgh","region":"","postcode":"EH11 2AB","country":"United Kingdom"}]},"markdown":"- Plays five-a-side on Tuesdays.\n- Vegetarian.","moments":[{"day":"2026-11-20","text":"Orrin's.","from":"journal","page":"memory:journal/2026-11-20"}],"places":[{"place":"memory:places/orrins","title":"Orrin's"},{"place":"p_pitch","title":"Five-a-side"}],"together":{"since":"2026-08-26","days":9,"hours":21.5}}"#
            )
        ])
        let life = LifePeople(client: server.client)
        let page = try await life.page("omar")
        #expect(page.card?.orderedPhones.first == "0131 496 0000")
        #expect(
            page.card?.addresses.first?.line
                == "21 Kestrel Lane, Edinburgh, EH11 2AB, United Kingdom")
        #expect(
            LifeReading.knownLines(page.markdown) == [
                "Plays five-a-side on Tuesdays.", "Vegetarian.",
            ])
        #expect(page.places.map(\.page) == ["memory:places/orrins", nil])
        #expect(page.places.last?.placeID == "p_pitch")
    }
}

@Suite("Life: questions, words and adapters")
@MainActor
struct LifeWordsTests {
    @Test("place and contact questions carry what Kumo on the map and the cards need")
    func questionKinds() throws {
        let json = #"""
            {"tracks":[],"recent":[],"questions":[
            {"id":"q1","track":"places","state":"open","understood":"","missing":"Tuesday, 2 hours here. What was it?","why":"","options":["Five-a-side","A class"],"asked_at":"2026-11-24T09:00:00.000Z","changed_at":"2026-11-24T09:00:00.000Z","kind":"place","place":{"place":"p_dalry","latitude":55.94,"longitude":-3.22,"arrived_at":"2026-11-17T19:40:00.000Z","departed_at":"2026-11-17T21:40:00.000Z","minutes":120,"visits":4,"hours":8,"street":"Dalry Road"}},
            {"id":"q2","track":"people","state":"open","understood":"","missing":"Is this Omar from your contacts?","why":"","options":["c-1","c-2"],"asked_at":"2026-11-24T09:00:00.000Z","changed_at":"2026-11-24T09:00:00.000Z","kind":"contact","contact":{"person":"omar","name":"Omar","candidates":[{"uid":"c-1","name":"Omar Haddad","hint":"mobile · Edinburgh"},{"uid":"c-2","name":"Omar Lindqvist","hint":"work · Halcyon"}]}},
            {"id":"q3","track":"x","state":"open","understood":"","missing":"?","why":"","options":[],"asked_at":"2026-11-24T09:00:00.000Z","changed_at":"2026-11-24T09:00:00.000Z","kind":"riddle"}]}
            """#
        let understanding = try JSONDecoder().decode(Understanding.self, from: Data(json.utf8))
        let (place, contact, other) = (
            understanding.questions[0], understanding.questions[1], understanding.questions[2]
        )
        #expect(place.kind == .place && place.place?.minutes == 120)
        #expect(contact.kind == .contact && contact.contact?.candidates.count == 2)
        #expect(other.kind?.isKnown == false, "a kind Ari doesn't know reads as a plain question")
        let reply = try JSONEncoder().encode(QuestionReply(notInContacts: true))
        #expect(String(data: reply, encoding: .utf8) == #"{"not_in_contacts":true}"#)
    }

    @Test("people's words: when last seen, what's coming up and how soon")
    func peopleWords() throws {
        let decoder = JSONDecoder()
        func seen(_ json: String) throws -> LastSeen {
            try decoder.decode(LastSeen.self, from: Data(json.utf8))
        }
        let today = "2026-11-24"
        #expect(
            LifeReading.lastSeen(
                try seen(
                    #"{"day":"2026-11-24","kind":"place","at":"2026-11-24T08:00:00.000Z","what":"home"}"#
                ),
                today: today
            ).hasSuffix("· home"))
        #expect(
            LifeReading.lastSeen(try seen(#"{"day":"2026-11-23","kind":"chat"}"#), today: today)
                == "Yesterday")
        #expect(
            LifeReading.lastSeen(
                try seen(#"{"day":"2026-11-19","kind":"journal","what":"his place"}"#), today: today
            ) == "Thursday · his place")
        #expect(
            LifeReading.lastSeen(try seen(#"{"day":"2026-08-10","kind":"journal"}"#), today: today)
                == "Not since August")
        let birthday = try decoder.decode(
            PersonComingUp.self,
            from: Data(#"{"kind":"birthday","day":"2026-12-04","title":"x"}"#.utf8))
        #expect(LifeReading.comingUp(birthday, today: today) == "Birthday · Fri 4")
        #expect(LifeReading.soon(birthday, today: today))
        #expect(!LifeReading.soon(birthday, today: "2026-11-01"))
        func coming(_ json: String) throws -> PersonComingUp {
            try decoder.decode(PersonComingUp.self, from: Data(json.utf8))
        }
        let run = try coming(
            #"{"kind":"event","day":"2026-11-24","at":"2026-11-24T17:30:00.000Z","title":"Run with Leo"}"#
        )
        #expect(LifeReading.comingUp(run, today: today, name: "Leo") == "Run tonight")
        let christmas = try coming(
            #"{"kind":"event","day":"2026-12-23","title":"Mum's here for Christmas"}"#)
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
            LifeReading.without(name: "Omar", in: "Dinner with Leo and Omar") == "Dinner with Leo")
        #expect(
            LifeReading.without(name: "Omar Haddad", in: "Five-a-side with Omar") == "Five-a-side")
        #expect(
            LifeReading.without(name: "Clara Voss", in: "Northwind's answer")
                == "Northwind's answer")
        #expect(
            LifeReading.without(name: "Leo", in: "Leo") == "Leo", "nothing left keeps the title")
        #expect(LifeReading.without(name: "Leo", in: "Leonie's party") == "Leonie's party")
    }

    @Test("Kumo's line about who's drifting comes only from what the box knows")
    func driftLine() throws {
        let people = try JSONDecoder().decode(
            [PersonSummary].self,
            from: Data(
                #"[{"id":"mira","name":"Mira","circle":"Partner","last_seen":{"day":"2026-11-24","kind":"place"},"coming_up":[]},{"id":"tilly","name":"Tilly","circle":"Friends","last_seen":{"day":"2026-08-22","kind":"journal"},"coming_up":[{"kind":"event","day":"2026-12-03","title":"Tilly's back in town"}]},{"id":"anya","name":"Anya","circle":"Friends","last_seen":{"day":"2026-07-12","kind":"journal"},"coming_up":[]}]"#
                    .utf8))
        #expect(
            LifeReading.drift(people, today: "2026-11-24")
                == "Tilly's drifted: not since August. Back in town on Thu 3. Anya too, not since July."
        )
        #expect(LifeReading.drift(Array(people.prefix(1)), today: "2026-11-24") == nil)
    }

    @Test("durations and a place's visits read plainly")
    func placeWords() throws {
        #expect(LifeReading.duration(minutes: 50) == "50\u{00A0}min")
        #expect(LifeReading.duration(minutes: 245) == "4\u{00A0}h\u{00A0}05")
        #expect(LifeReading.hours(159.6) == "160\u{00A0}h")
        #expect(LifeReading.distance(metres: 1340) == "1.3\u{00A0}km")
        let page = try JSONDecoder().decode(
            PlacePage.self,
            from: Data(
                #"{"place":\#(place("p_orrin", "Orrin's", kind: "restaurant", hours: 7.5)),"visits":[{"arrived_at":"2026-11-20T19:40:00.000Z","departed_at":"2026-11-20T22:10:00.000Z","minutes":150},{"arrived_at":"2026-10-09T19:30:00.000Z","minutes":150},{"arrived_at":"2026-10-02T19:30:00.000Z","minutes":150}]}"#
                    .utf8))
        #expect(
            LifeReading.visits(page)
                == "3 visits since October · Fridays, about\u{00A0}2\u{00A0}h\u{00A0}30",
            "a duration never breaks across lines")
        #expect(page.companions.isEmpty && page.moment == nil && page.line == nil)
        let full = try JSONDecoder().decode(
            PlacePage.self,
            from: Data(
                #"{"place":\#(place("p_orrin", "Orrin's", kind: "restaurant", hours: 7.5)),"visits":[],"companions":[{"person":"omar","name":"Omar","photo":"omar.jpg","visits":2,"last":"2026-11-20"},{"person":"leo","name":"Leo","visits":1,"last":"2026-10-06"},{"person":"mira","name":"Mira","visits":0,"next":{"day":"2026-11-24","at":"2026-11-24T19:30:00.000Z"}}],"moment":{"day":"2026-11-20","text":"The fig thing was the best all month.","journal":"memory:journal/2026-11-20"},"line":"You come back for the fig thing."}"#
                    .utf8))
        #expect(
            LifeReading.companions(full, today: "2026-11-24")
                == "Omar twice, Leo once · Mira tonight")
        #expect(full.moment?.journal.rawValue == "memory:journal/2026-11-20")
        #expect(full.line == "You come back for the fig thing.")
        #expect(LifeReading.naming(page.place) == "My name for it · Apple calls it Orrin's Kitchen")
    }

    @Test("search without a source, or on a server without search, says it's waiting")
    func searchWaits() async {
        let search = LifeSearch()
        await search.search("dinner with Omar")
        #expect(search.state == .unavailable)
        struct Refused: LifeSearching {
            func search(_ text: String) async throws(RequestError) -> SearchAnswer {
                throw .refused(status: 404, error: nil, retryAfter: nil)
            }
        }
        search.source = Refused()
        await search.search("dinner")
        #expect(search.state == .unavailable)
        search.clear()
        #expect(search.state == .idle)
    }
}

@Suite("Life against the golden transcripts")
@MainActor
struct LifeTranscriptTests {
    /// Life's requests in the places and people transcripts, made through the real client and its
    /// stores. The trail and photo seeds going up are the collector's, played in PlacesTests.
    @Test(
        arguments: [
            "101-a-day-of-places", "103-naming-a-place", "104-heat-and-trips",
            "105-linking-your-people", "106-your-people", "107-searching-your-life",
            "108-your-week-and-month", "109-going-on-and-what-kumo-knows",
            "110-a-place-from-the-phones-guess", "111-the-way-between",
        ])
    func transcripts(_ name: String) async throws {
        let transcript = try Fixtures.transcript(name)
        let life: @Sendable (Route) -> Bool = { route in
            route.isOutsideSession && route != .locationBatches && route != .locationPhotos
        }
        let server = TranscriptServer(transcript, only: life)
        let client = server.client
        let people = LifePeople(client: client)
        let places = LifePlaces(client: client)
        let understanding = UnderstandingYou(client: client)
        let summaries = LifeSummaries(client: client)
        let search = LifeSearch(source: ServerSearch(client: client))
        for case .app(let request) in transcript.steps where life(request.route) {
            let query = URLComponents(string: request.path)?.queryItems ?? []
            let value = { (name: String) in query.first { $0.name == name }?.value }
            switch request.route {
            case .places: _ = try await client.places(from: value("from"), to: value("to"))
            case .place(let id): _ = try await places.page(id)
            case .changePlace(let id):
                _ = try await client.changePlace(
                    id, try #require(request.body).decode(PlaceChange.self))
            case .guessPlace(let id):
                try await places.guess(id, try #require(request.body).decode(PlaceGuess.self))
            case .placeDay(let day): _ = try await client.placeDay(day)
            case .dayTrail(let day): _ = try await client.dayTrail(day)
            case .location: _ = try await client.location()
            case .trips: _ = try await client.trips(from: value("from"), to: value("to"))
            case .heat:
                _ = try await client.heat(
                    from: value("from") ?? "", to: value("to") ?? "",
                    precision: Int(value("precision") ?? "") ?? 6)
            case .forgetLocation:
                try await client.forgetLocation(
                    try #require(request.body).decode(ForgetLocation.self))
            case .people:
                await people.refresh()
                #expect(people.load == .loaded)
            case .person(let id): _ = try await people.page(id)
            case .changeCircles:
                _ = try await client.changeCircles(
                    try #require(request.body).decode(CircleOrderChange.self))
            case .understanding: await understanding.refresh()
            case .lifeSearch:
                await search.search(value("query") ?? "")
                guard case .found(let found) = search.state else {
                    Issue.record("no answer: \(search.state)")
                    continue
                }
                #expect(!found.isEmpty)
            case .lifeDays:
                let range = DayRange(from: value("from") ?? "", to: value("to") ?? "", zoom: .week)
                await summaries.refresh(range)
                #expect(summaries.days[range] != nil)
            case .goingOn:
                await summaries.refreshGoingOn()
                #expect(summaries.goingOnLoad == .loaded)
            case .aboutYou:
                await summaries.refreshAboutYou()
                #expect(summaries.aboutYou != nil)
            case .answerQuestion(let id):
                _ = try await understanding.answer(
                    id, try #require(request.body).decode(QuestionReply.self))
            default: Issue.record("no action for \(request.method) \(request.path)")
            }
        }
        let mismatches = await server.mismatches
        #expect(mismatches.isEmpty, "\(mismatches)")
        #expect(await server.unanswered == 0)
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
