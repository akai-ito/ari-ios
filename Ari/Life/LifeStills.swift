#if DEBUG
    import AriKit
    import Foundation
    import SwiftUI

    /// Life without a server, for checking it against its stills. With `ARI_STILL` set (see
    /// `DeskStills`), the stills' server answers Life's requests from these samples: a made-up
    /// autumn in Edinburgh with trips to Morocco, Portugal, India and Japan, and made-up people.
    /// `ARI_LIFE` opens a screen:
    ///
    /// `day`, `week`, `month`, `year` (Days), `journal`, `search`, `places`, `place` (Orrin's),
    /// `unnamed` (a spot in Leith with the phone's guess), `visits`,
    /// `trip` (Japan), `chapter`, `people`, `orbits`, `order`, `person` (Omar), `card` (Omar's
    /// Contact card), `contacts`, `going`, `made`. On the Desk, `ARI_DESK=know` opens What I know
    /// about you and `knowyou` Getting to know you, with places to name and people to link.
    ///
    /// Everyone and everything in it is made up; the streets are Edinburgh's, the places aren't
    /// anyone's.
    nonisolated enum LifeStills {
        static let screen = ProcessInfo.processInfo.environment["ARI_LIFE"]
        static var on: Bool { ProcessInfo.processInfo.environment["ARI_STILL"] != nil }

        @MainActor
        static func open(_ finder: LifeFinder, path: Binding<NavigationPath>) {
            guard let screen else { return }
            switch screen {
            case "week": finder.zoom = .week
            case "month": finder.zoom = .month
            case "year": finder.zoom = .year
            case "search":
                finder.query = "dinner with Omar"
                finder.searching = true
                Task { await LifeSearch.shared?.search(finder.query) }
            case "places": finder.section = .places
            case "place":
                finder.section = .places
                path.wrappedValue = NavigationPath([.place("orrins")] as [LifeRoute])
            case "unnamed":
                finder.section = .places
                path.wrappedValue = NavigationPath([.place("market")] as [LifeRoute])
            case "journal":
                path.wrappedValue = NavigationPath([.journal] as [LifeRoute])
            case "visits":
                finder.section = .places
                path.wrappedValue = NavigationPath(
                    [.place("orrins"), .visits("orrins")] as [LifeRoute])
            case "trip":
                finder.section = .places
                if let trip = trips.first(where: { $0.title == "Japan" }) {
                    path.wrappedValue = NavigationPath([.trip(trip)] as [LifeRoute])
                }
            case "chapter":
                finder.zoom = .year
                path.wrappedValue = NavigationPath([.chapter(chapters.last!)] as [LifeRoute])
            case "people": finder.section = .people
            case "orbits":
                UserDefaults.standard.set(true, forKey: "peopleAsOrbits")
                finder.section = .people
            case "order":
                finder.section = .people
            case "person", "card":
                finder.section = .people
                path.wrappedValue = NavigationPath([.person("omar")] as [LifeRoute])
            case "contacts":
                finder.section = .people
                path.wrappedValue = NavigationPath([.contacts] as [LifeRoute])
            case "going": finder.section = .goingOn
            case "made": finder.section = .made
            default: break
            }
            if screen == "people" || screen == "order" {
                UserDefaults.standard.set(false, forKey: "peopleAsOrbits")
            }
        }

        // MARK: Answering

        /// Life's answer to a request, or `nil` for the Desk's stills to answer.
        static func answer(_ request: HTTPRequest) -> HTTPResponse? {
            let parts = request.path.split(separator: "?", maxSplits: 1)
            let path = String(parts.first ?? "")
            let query = Dictionary(
                (parts.count > 1 ? parts[1] : "").split(separator: "&").compactMap {
                    pair -> (String, String)? in
                    let kv = pair.split(separator: "=", maxSplits: 1)
                    return kv.count == 2
                        ? (String(kv[0]), String(kv[1]).removingPercentEncoding ?? String(kv[1]))
                        : nil
                }, uniquingKeysWith: { a, _ in a })
            guard
                request.method == .get || path.hasPrefix("/v0/places/")
                    || path == "/v0/people/circles"
            else { return nil }
            switch path {
            case "/v0/places":
                return json(#"{"places":[\#(places(query).joined(separator: ","))]}"#)
            case "/v0/location/heat": return json(heat(query))
            case "/v0/location/trips":
                return json(#"{"trips":[\#(tripsJSON.joined(separator: ","))]}"#)
            case "/v0/people": return json(peopleJSON)
            case "/v0/people/circles":
                return json(
                    #"{"circles":[\#(circles.map { #"{"name":"\#($0.0)","count":\#($0.1.count)\#($0.0 == "Others" ? #","others":true"# : "")}"# }.joined(separator: ","))]}"#
                )
            case "/v0/memory/in-mind": return json(inMind)
            case "/v0/memory/shelves":
                return json(
                    #"{"shelves":[{"shelf":"people","count":48},{"shelf":"journal","count":212},{"shelf":"projects","count":2},{"shelf":"goals","count":2},{"shelf":"places","count":23},{"shelf":"topics","count":9}]}"#
                )
            case "/v0/memory/chapters":
                return json(#"{"chapters":[\#(chaptersJSON.joined(separator: ","))]}"#)
            case "/v0/memory/learnt": return json(learnt)
            case "/v0/memory/pages": return json(pages(query["shelf"] ?? ""))
            case "/v0/motion": return json(motions)
            case "/v0/life/search": return json(searchAnswer)
            case "/v0/life/days":
                return json(lifeDays(query["from"] ?? today, query["to"] ?? today))
            case "/v0/life/going-on": return json(goingOn)
            case "/v0/life/about-you": return json(aboutYou)
            case "/v0/made": return json(made)
            case "/v0/files": return json(#"{"files":[]}"#)
            default: break
            }
            if path.hasPrefix("/v0/places/") {
                let id = String(path.dropFirst("/v0/places/".count))
                return json(placePage(id))
            }
            if path.hasPrefix("/v0/location/days/") {
                let rest = path.dropFirst("/v0/location/days/".count)
                let day = String(rest.prefix(10))
                return json(rest.hasSuffix("/trail") ? trail(day) : thread(day))
            }
            if path.hasPrefix("/v0/people/photos/") { return nil }
            if path.hasPrefix("/v0/people/") {
                return json(person(String(path.dropFirst("/v0/people/".count))))
            }
            return nil
        }

        private static func json(_ text: String) -> HTTPResponse {
            HTTPResponse(
                status: 200, headers: ["Content-Type": "application/json"], body: Data(text.utf8))
        }

        // MARK: Time

        static var today: String { LifeCalendar.day(DeskClock.now()) }
        static var year: String { String(today.prefix(4)) }

        static func day(_ offset: Int) -> String { LifeCalendar.adding(offset, to: today) }

        /// A time on a day, as the server writes it.
        static func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> String {
            let start = LifeCalendar.date(day(offset)) ?? .now
            return Timestamp(start.addingTimeInterval(Double(hour * 3600 + minute * 60))).rawValue
        }

        // MARK: Places

        struct Spot {
            let id: String
            let name: String?
            let apple: String?
            let kind: String
            let lat: Double
            let lon: Double
            let street: String
            let week: Double
            let month: Double
        }

        static let spots: [Spot] = [
            Spot(
                id: "home", name: "Home", apple: nil, kind: "home", lat: 55.9362, lon: -3.1925,
                street: "Marchmont Road", week: 41, month: 160),
            Spot(
                id: "office", name: "The office", apple: "Hearthside co-work", kind: "work",
                lat: 55.9530, lon: -3.2000, street: "George Street", week: 31, month: 118),
            Spot(
                id: "gym", name: "The gym", apple: "Leith Walk Fitness", kind: "gym", lat: 55.9625,
                lon: -3.1795, street: "Leith Walk", week: 6, month: 22),
            Spot(
                id: "cafe", name: "The morning café", apple: "Copperleaf", kind: "cafe",
                lat: 55.9445, lon: -3.1960, street: "Lauriston Place", week: 4.5, month: 15),
            Spot(
                id: "leo", name: "Leo's", apple: nil, kind: "friend", lat: 55.9712, lon: -3.1655,
                street: "Constitution Street", week: 4, month: 12),
            Spot(
                id: "meadows", name: "The Meadows loop", apple: "The Meadows", kind: "outdoors",
                lat: 55.9412, lon: -3.1905, street: "Melville Drive", week: 3, month: 11),
            Spot(
                id: "mira", name: "Mira's", apple: nil, kind: "friend", lat: 55.9368, lon: -3.2085,
                street: "Bruntsfield Place", week: 3, month: 9),
            Spot(
                id: "hill", name: "The hill", apple: "Arthur's Seat", kind: "outdoors",
                lat: 55.9441, lon: -3.1618, street: "Queen's Drive", week: 2, month: 6),
            Spot(
                id: "orrins", name: "Orrin's", apple: "Orrin's Kitchen", kind: "restaurant",
                lat: 55.9585, lon: -3.2090, street: "Raeburn Place", week: 2, month: 6),
            Spot(
                id: "northwind", name: "Northwind", apple: "Northwind Ltd", kind: "work",
                lat: 55.9760, lon: -3.1730, street: "The Shore", week: 1.5, month: 5),
            Spot(
                id: "pitch", name: "Five-a-side", apple: "Dalry pitches", kind: "gym", lat: 55.9436,
                lon: -3.2215, street: "Dalry Road", week: 2, month: 4),
            Spot(
                id: "market", name: nil, apple: nil, kind: "unknown", lat: 55.9668, lon: -3.1748,
                street: "Leith Walk", week: 0, month: 2),
        ]

        static func placeJSON(_ spot: Spot, hours: Double, visits: Int) -> String {
            var fields = [
                #""id":"\#(spot.id)""#, #""kind":"\#(spot.kind)""#, #""latitude":\#(spot.lat)"#,
                #""longitude":\#(spot.lon)"#, #""radius":40"#, #""hours":\#(hours)"#,
                #""visits":\#(visits)"#,
                #""first_visit":"\#(at(spot.id == "market" ? -9 : -54, 19, 30))""#,
                #""last_visit":"\#(at(spot.id == "office" ? 0 : -4, spot.id == "office" ? 15 : 19, 40))""#,
                #""street":"\#(spot.street)""#, #""locality":"Edinburgh""#,
                #""country":"United Kingdom""#,
                #""country_code":"GB""#,
            ]
            if let name = spot.name { fields.append(#""name":"\#(name)""#) }
            if let apple = spot.apple { fields.append(#""apple_name":"\#(apple)""#) }
            // As the server titles it: never "Somewhere unnamed".
            fields.append(#""title":"\#(title(spot))""#)
            if spot.id == "market" {
                // The phone's guess at it, from the nearest point of interest.
                fields.append(#""guess":{"name":"Leith Market","category":"Store","metres":24}"#)
            }
            if spot.id == "office" { fields.append(#""here":true"#) }
            return "{" + fields.joined(separator: ",") + "}"
        }

        /// What the server calls a spot: its name, Apple's, or where it is.
        static func title(_ spot: Spot) -> String {
            spot.name ?? spot.apple ?? "A spot in Leith"
        }

        static func places(_ query: [String: String]) -> [String] {
            let from = query["from"] ?? day(-30)
            let to = query["to"] ?? today
            let days = LifeCalendar.distance(from: from, to: to) + 1
            if let trip = trips.first(where: { $0.from == from }) {
                return trip.cities.enumerated().map { index, city in
                    #"{"id":"trip-\#(index)","name":"\#(city)","kind":"travel","latitude":\#(trip.latitude + Double(index) * 0.6),"longitude":\#(trip.longitude + Double(index) * 1.1),"radius":120,"hours":\#(60 - index * 20),"visits":\#(5 - index),"first_visit":"\#(trip.from)T09:00:00.000Z","last_visit":"\#(trip.to)T09:00:00.000Z","locality":"\#(city)","country":"\#(trip.title)"}"#
                }
            }
            let scale: (Spot) -> Double = { spot in
                days <= 7 ? spot.week : days <= 31 ? spot.month : spot.month * 9
            }
            return spots.filter { scale($0) > 0 }.sorted { scale($0) > scale($1) }.map {
                placeJSON($0, hours: scale($0), visits: max(1, Int(scale($0) / 3)))
            }
        }

        static func heat(_ query: [String: String]) -> String {
            let from = query["from"] ?? today
            let to = query["to"] ?? today
            let precision = Int(query["precision"] ?? "6") ?? 6
            let full = Double(query["full"] ?? "10") ?? 10
            let days = LifeCalendar.distance(from: from, to: to) + 1
            func glow(_ h: Double) -> Double { min(1, (1 - exp(-3 * h / full)) / (1 - exp(-3))) }
            var cells: [String] = []
            func cell(
                _ name: String, _ lat: Double, _ lon: Double, _ h: Double, _ dLat: Double,
                _ dLon: Double
            ) {
                cells.append(
                    #"{"cell":"\#(name)","latitude":\#(lat),"longitude":\#(lon),"south":\#(lat - dLat),"west":\#(lon - dLon),"north":\#(lat + dLat),"east":\#(lon + dLon),"hours":\#(h),"glow":\#((glow(h) * 100).rounded() / 100)}"#
                )
            }
            if precision <= 4 {
                cell("gcv", 55.95, -3.19, 4000, 0.7, 1.4)
                cell("gcp", 51.51, -0.13, 9 * 14, 0.7, 1.4)
                for trip in trips {
                    cell(
                        "t\(trip.id)", trip.latitude, trip.longitude, Double(trip.days * 14), 0.7,
                        1.4)
                }
            } else {
                for spot in spots {
                    let h = days <= 7 ? spot.week : days <= 31 ? spot.month : spot.month * 9
                    guard h > 0 else { continue }
                    cell(spot.id, spot.lat, spot.lon, h, 0.0028, 0.0055)
                }
            }
            return
                #"{"from":"\#(from)","to":"\#(to)","precision":\#(precision),"full":\#(full),"cells":[\#(cells.joined(separator: ","))]}"#
        }

        static func placePage(_ id: String) -> String {
            guard let spot = spots.first(where: { $0.id == id }) else {
                return #"{"error":{"code":"not_found","message":"No such place."}}"#
            }
            let visits =
                id == "orrins"
                ? [
                    #"{"arrived_at":"\#(at(-4, 19, 40))","departed_at":"\#(at(-4, 22, 10))","minutes":150}"#,
                    #"{"arrived_at":"\#(at(-46, 19, 30))","departed_at":"\#(at(-46, 22, 0))","minutes":150}"#,
                    #"{"arrived_at":"\#(at(-53, 19, 30))","departed_at":"\#(at(-53, 22, 0))","minutes":150}"#,
                ]
                : (0..<6).map { i in
                    #"{"arrived_at":"\#(at(-i * 4, 18, 0))","departed_at":"\#(at(-i * 4, 19, 30))","minutes":90}"#
                }
            // Who you went with, the journal's moment and Kumo's line, as the box gives them.
            let more =
                id == "orrins"
                ? #","companions":[{"person":"omar","name":"Omar","visits":2,"last":"\#(day(-4))"},{"person":"leo","name":"Leo","visits":1,"last":"\#(day(-53))"},{"person":"mira","name":"Mira","visits":0,"next":{"day":"\#(today)","at":"\#(at(0, 19, 30))"}}],"moment":{"day":"\#(day(-4))","text":"The fig thing was the best all month.","journal":"memory:journal/\#(day(-4))"},"line":"You come back for the fig thing. Tonight's table is at 19:30, by the window.""#
                : #","companions":[]"#
            return
                #"{"place":\#(placeJSON(spot, hours: spot.month, visits: visits.count)),"visits":[\#(visits.joined(separator: ","))]\#(more)}"#
        }

        /// A day's stops: today's is the day of the final; other days follow the week's rhythm.
        static func stops(_ day: String) -> [(String, Int, Int, Int?)] {
            let offset = LifeCalendar.distance(from: today, to: day)
            if offset == 0 {
                return [
                    ("cafe", 8 * 60 + 10, 50, nil), ("office", 9 * 60 + 20, 245, nil),
                    ("northwind", 13 * 60 + 50, 80, nil), ("office", 15 * 60 + 40, 50, 1),
                ]
            }
            switch (offset % 7 + 7) % 7 {
            case 6: return [("gym", 7 * 60, 60, nil), ("office", 8 * 60 + 30, 540, nil)]
            case 5: return [("meadows", 9 * 60 + 30, 40, nil)]
            case 4: return [("hill", 10 * 60, 120, nil), ("mira", 13 * 60, 180, nil)]
            case 3:
                return [
                    ("cafe", 8 * 60, 45, nil), ("office", 9 * 60, 420, nil),
                    ("orrins", 19 * 60 + 40, 150, nil),
                ]
            case 2: return [("office", 9 * 60, 480, nil), ("leo", 18 * 60 + 30, 240, nil)]
            default:
                return [
                    ("gym", 7 * 60, 60, nil), ("cafe", 8 * 60 + 20, 40, nil),
                    ("office", 9 * 60 + 10, 500, nil),
                ]
            }
        }

        static func thread(_ day: String) -> String {
            let offset = LifeCalendar.distance(from: today, to: day)
            guard offset <= 0 else { return #"{"day":"\#(day)","items":[]}"# }
            let list = stops(day)
            let home = spots[0]
            func spot(_ id: String) -> Spot { spots.first { $0.id == id } ?? home }
            func time(_ minutes: Int) -> String { at(offset, minutes / 60, minutes % 60) }
            var items: [String] = []
            let leave = list[0].1 - 15
            items.append(
                #"{"kind":"stop","place":"home","name":"Home","place_kind":"home","latitude":\#(home.lat),"longitude":\#(home.lon),"arrived_at":"\#(at(offset - 1, 22, 30))","departed_at":"\#(time(leave))","minutes":\#(leave)}"#
            )
            var previous = leave
            var last = home
            for (index, stop) in list.enumerated() {
                let place = spot(stop.0)
                let distance = Int(
                    hypot((place.lat - last.lat) * 111_000, (place.lon - last.lon) * 62_000))
                // A mode word only when sure; a longer way names the station it went through.
                let how =
                    distance < 1800
                    ? #","mode":"walk""#
                    : #","via":[{"place":"haymarket","title":"Haymarket","latitude":55.9457,"longitude":-3.2184,"minutes":4}]"#
                items.append(
                    #"{"kind":"move","started_at":"\#(time(previous))","ended_at":"\#(time(stop.1))","minutes":\#(stop.1 - previous),"metres":\#(distance),"traced":true\#(how)}"#
                )
                let here = stop.3 != nil
                let name = place.name.map { #""name":"\#($0)","# } ?? ""
                let apple =
                    (place.apple.map { #""apple_name":"\#($0)","# } ?? "")
                    + #""title":"\#(title(place))","#
                let departed = here ? "" : #""departed_at":"\#(time(stop.1 + stop.2))","#
                items.append(
                    #"{"kind":"stop","place":"\#(place.id)",\#(name)\#(apple)"place_kind":"\#(place.kind)","latitude":\#(place.lat),"longitude":\#(place.lon),"arrived_at":"\#(time(stop.1))",\#(departed)"minutes":\#(stop.2)\#(here ? #","here":true"# : "")}"#
                )
                previous = stop.1 + stop.2 + (index == list.count - 1 ? 0 : 10)
                last = place
            }
            return #"{"day":"\#(day)","items":[\#(items.joined(separator: ","))]}"#
        }

        static func trail(_ day: String) -> String {
            let offset = LifeCalendar.distance(from: today, to: day)
            let route =
                [spots[0]] + stops(day).compactMap { stop in spots.first { $0.id == stop.0 } }
            var points: [String] = []
            for (a, b) in zip(route, route.dropFirst()) {
                for k in 0..<6 {
                    let t = Double(k) / 6
                    let bend = sin(t * .pi) * 0.0015
                    points.append(
                        #"{"at":"\#(at(offset, 8))","latitude":\#(a.lat + (b.lat - a.lat) * t + bend),"longitude":\#(a.lon + (b.lon - a.lon) * t - bend)}"#
                    )
                }
            }
            if let end = route.last {
                points.append(
                    #"{"at":"\#(at(offset, 16))","latitude":\#(end.lat),"longitude":\#(end.lon)}"#)
            }
            return #"{"day":"\#(day)","points":[\#(points.joined(separator: ","))]}"#
        }

        // MARK: Trips and chapters

        static var tripsJSON: [String] {
            [
                ("09-10", "09-21", 12, "Japan", "JP", #"["Kyoto","Tokyo"]"#, 35.01, 135.77, 9300),
                ("07-08", "07-21", 14, "India", "IN", #"["Kochi","Goa"]"#, 9.93, 76.27, 8000),
                ("05-12", "05-19", 8, "Portugal", "PT", #"["Lisbon"]"#, 38.72, -9.14, 1800),
                ("02-14", "02-19", 6, "Morocco", "MA", #"["Marrakech"]"#, 31.63, -7.99, 2700),
            ].map { trip in
                // Where the trip went, around its towns as `places` spreads them.
                let towns = Double(trip.5.filter { $0 == "," }.count)
                let bounds =
                    #"{"south":\#(trip.6 - 0.1),"west":\#(trip.7 - 0.15),"north":\#(trip.6 + towns * 0.6 + 0.1),"east":\#(trip.7 + towns * 1.1 + 0.15)}"#
                return
                    #"{"id":"\#(year)-\#(trip.0)","from":"\#(year)-\#(trip.0)","to":"\#(year)-\#(trip.1)","days":\#(trip.2),"countries":[{"name":"\#(trip.3)","code":"\#(trip.4)"}],"cities":\#(trip.5),"latitude":\#(trip.6),"longitude":\#(trip.7),"kilometres":\#(trip.8),"bounds":\#(bounds)}"#
            }
        }

        static var trips: [AwayTrip] {
            (try? JSONDecoder().decode(
                AwayTrips.self,
                from: Data(#"{"trips":[\#(tripsJSON.joined(separator: ","))]}"#.utf8)))?.trips ?? []
        }

        static var chaptersJSON: [String] {
            [
                (
                    "winter", "Winter at the old job",
                    "The last months at the old place, and deciding to go.", "01-01", "03-18"
                ),
                (
                    "lisbon", "Leaving, then Lisbon",
                    "Notice handed in, a week in Lisbon, a spring between jobs.", "03-18", "06-15"
                ),
                (
                    "summer", "The long summer", "Anya's wedding in India, then Japan at last.",
                    "06-15", "10-01"
                ),
                (
                    "northwind", "The Northwind autumn",
                    "Interviews with Northwind, and the run-up to the final.", "10-01", nil
                ),
            ].map { c in
                let ended = c.4.map { #","ended":"\#(year)-\#($0)""# } ?? ""
                return
                    #"{"address":"memory:chapters/\#(c.0)","title":"\#(c.1)","gist":"\#(c.2)","began":"\#(year)-\#(c.3)"\#(ended),"changed_at":"\#(at(-2, 9))"}"#
            }
        }

        static var chapters: [ChapterSpan] {
            ((try? JSONDecoder().decode(
                ChapterList.self,
                from: Data(#"{"chapters":[\#(chaptersJSON.joined(separator: ","))]}"#.utf8)))?
                .chapters ?? []).map(ChapterSpan.init)
        }

        // MARK: Memory

        static var inMind: String {
            #"{"pages":[{"address":"memory:portrait","title":"Portrait","shelf":"portrait","aliases":[],"links":[],"changed_at":"\#(at(-3, 9))","markdown":"You plan in bursts, then want it all to just happen. You run to think, cook to unwind, and you'd take one long dinner over three quick drinks.\n"},{"address":"memory:now","title":"Now","gist":"The Northwind final, and training for the spring 10k","shelf":"now","aliases":[],"links":[],"changed_at":"\#(at(0, 9))","markdown":"The Northwind final today, and training for the spring 10k.\n"},{"address":"memory:how-to-help","title":"How to help you","shelf":"how-to-help","aliases":[],"links":[],"changed_at":"\#(at(-6, 9))","markdown":"- Short and straight. Reasons when you ask.\n- Drafts only. You press send.\n- Small things, just do. Big ones, ask first.\n"},{"address":"memory:tastes","title":"Your tastes","shelf":"tastes","aliases":[],"links":[],"changed_at":"\#(at(-8, 9))","markdown":"- Figs\n- Window seats\n- Old bookshops\n- Spicy, not hot\n- Long walks\n- No musicals\n"}]}"#
        }

        static var learnt: String {
            #"{"lines":[{"text":"Friends before family, in your circles","at":"\#(at(0, 9))","address":"memory:people/index","change":"c1"},{"text":"Dalry on Tuesdays is Omar's five-a-side","at":"\#(at(-6, 20))","address":"memory:people/omar","change":"c2"},{"text":"Under half an hour, you'd rather walk","at":"\#(at(-2, 18))","address":"memory:how-to-help","change":"c3"}]}"#
        }

        static func pages(_ shelf: String) -> String {
            func page(_ address: String, _ title: String, _ gist: String, _ changed: Int) -> String
            {
                #"{"address":"\#(address)","title":"\#(title)","gist":"\#(gist)","changed_at":"\#(at(changed, 9))"}"#
            }
            switch shelf {
            case "journal":
                let lines = [
                    "So far: the café, the office, Northwind.",
                    "The office, the gym, an early night.",
                    "A short run, then nothing at all.",
                    "Up the hill with Mira, then hers for lunch.",
                    "Worked from home all day. Orrin's with Omar, and the fig thing.",
                    "Leo's for the Lisbon talk.", "The gym, the office, the boiler again.",
                ]
                return
                    #"{"pages":[\#(lines.enumerated().map { page("memory:journal/\(day(-$0))", LifeCalendar.format(day(-$0), "EEEE d MMMM"), $1, -$0) }.joined(separator: ","))]}"#
            case "projects":
                return
                    #"{"pages":[\#(page("memory:projects/spare-room", "The spare room", "Shelves up. The desk comes on Thursday.", -2))]}"#
            case "goals":
                return
                    #"{"pages":[\#(page("memory:goals/portuguese", "Portuguese", "Ten minutes a day, for Lisbon. You haven't missed one.", 0))]}"#
            default:
                return #"{"pages":[]}"#
            }
        }

        static var motions: String {
            func motion(
                _ id: String, _ kind: String, _ title: String, _ summary: String, began: Int,
                changed: Int, pinned: Bool, position: Int
            ) -> String {
                #"{"id":"\#(id)","kind":"\#(kind)","title":"\#(title)","summary":"\#(summary)","status":"active","pinned":\#(pinned),"salience":"loud","version":1,"started_at":"\#(at(began, 9))","changed_at":"\#(at(changed, 9))","position":\#(position)}"#
            }
            let list = [
                motion(
                    "northwind", "career", "Northwind",
                    "You came out smiling. I'm watching for their email.", began: -50, changed: 0,
                    pinned: true, position: 1),
                motion(
                    "mira-birthday", "occasion", "Mira's birthday",
                    "The ceramics class, booked for two.", began: -14, changed: -3, pinned: false,
                    position: 2),
                motion(
                    "lisbon", "trip", "Lisbon in March",
                    "Leo's in, Omar's a maybe. I'll ask you on Saturday.", began: -22, changed: -6,
                    pinned: false, position: 3),
                motion(
                    "spring-10k", "training", "Spring 10k",
                    "Three runs a week. Tonight's is with Leo.", began: -29, changed: -1,
                    pinned: false, position: 4),
            ]
            return #"{"motions":[\#(list.joined(separator: ","))]}"#
        }

        static var made: String {
            func page(_ id: String, _ title: String, _ summary: String, changed: Int, position: Int)
                -> String
            {
                #"{"id":"\#(id)","title":"\#(title)","summary":"\#(summary)","version":1,"made_at":"\#(at(changed, 10))","changed_at":"\#(at(changed, 10))","position":\#(position)}"#
            }
            let list = [
                page(
                    "lisbon-guide", "Lisbon for three", "A guide for March", changed: -2,
                    position: 1),
                page(
                    "shoes", "Running shoes, side by side", "3 pairs compared", changed: -7,
                    position: 2),
                page(
                    "dinner", "Dinner for Mira's parents", "A menu for Saturday", changed: -9,
                    position: 3),
                page(
                    "ceramics", "Ceramics classes", "4 studios compared", changed: -12, position: 4),
                page("kyoto", "Kyoto, slowly", "A guide for September", changed: -70, position: 5),
                page(
                    "radiators", "Bleeding the radiators", "How to, in 6 steps", changed: -90,
                    position: 6),
            ]
            return #"{"made":[\#(list.joined(separator: ","))]}"#
        }

        // MARK: People

        static let circles: [(String, [(String, String)])] = [
            ("Partner", [("mira", "Mira")]),
            (
                "Friends",
                [
                    ("leo", "Leo"), ("omar", "Omar"), ("tilly", "Tilly"), ("priya", "Priya"),
                    ("jonah", "Jonah"), ("rosa", "Rosa"), ("finn", "Finn"),
                ]
            ),
            (
                "Family",
                [
                    ("mum", "Mum"), ("anya", "Anya"), ("dad", "Dad"), ("gran", "Gran"),
                    ("kit", "Kit"),
                ]
            ),
            (
                "Work",
                [
                    ("clara-voss", "Clara Voss"), ("sam", "Sam"), ("isla", "Isla"),
                    ("theo", "Theo"), ("maya", "Maya"), ("ravi", "Ravi"),
                ]
            ),
            (
                "Others",
                (1...29).map {
                    (
                        "other-\($0)",
                        [
                            "Ada", "Bram", "Cleo", "Dev", "Esme", "Felix", "Gus", "Hana", "Ivo",
                            "Jude",
                        ][$0 % 10] + " \(["N.", "K.", "R."][$0 % 3])"
                    )
                }
            ),
        ]

        static func summary(_ id: String, _ name: String, circle: String) -> String {
            let seen: String
            let coming: String
            switch id {
            case "mira":
                seen = #"{"day":"\#(today)","kind":"place","at":"\#(at(0, 8))","what":"home"}"#
                coming = #"{"kind":"birthday","day":"\#(day(10))","title":"Mira's birthday"}"#
            case "leo":
                seen = #"{"day":"\#(day(-5))","kind":"place","what":"his place"}"#
                coming =
                    #"{"kind":"event","day":"\#(today)","at":"\#(at(0, 17, 30))","title":"Run with Leo"}"#
            case "omar":
                seen = #"{"day":"\#(day(-4))","kind":"calendar","what":"Orrin's"}"#
                // Five-a-side next Tuesday, his card's birthday, and Lisbon in March, as the box
                // gives them: soonest first.
                let weekday = LifeCalendar.calendar.component(
                    .weekday, from: LifeCalendar.date(today) ?? .now)
                let tuesday = (3 - weekday + 7) % 7 == 0 ? 7 : (3 - weekday + 7) % 7
                let birthYear = today <= "\(year)-01-09" ? year : String(Int(year)! + 1)
                let birthday = "\(birthYear)-01-09"
                coming = [
                    #"{"kind":"event","day":"\#(day(tuesday))","at":"\#(at(tuesday, 19))","title":"Five-a-side with Omar","event":"five-a-side"}"#,
                    #"{"kind":"birthday","day":"\#(birthday)","title":"Omar's birthday"}"#,
                    #"{"kind":"wake_up","day":"\#(String(Int(year)! + 1))-03-06","title":"Lisbon, a maybe"}"#,
                ].joined(separator: ",")
            case "tilly":
                seen = #"{"day":"\#(year)-08-22","kind":"journal"}"#
                coming = #"{"kind":"event","day":"\#(day(9))","title":"Tilly's back in town"}"#
            case "mum":
                seen = #"{"day":"\#(day(-2))","kind":"chat","what":"a call"}"#
                coming = #"{"kind":"event","day":"\#(day(25))","title":"Mum's here for Christmas"}"#
            case "anya":
                seen = #"{"day":"\#(year)-07-12","kind":"journal","what":"her wedding"}"#
                coming =
                    #"{"kind":"birthday","day":"\#(String(Int(year)! + 1))-01-12","title":"Anya's birthday"}"#
            case "clara-voss":
                seen = #"{"day":"\#(day(-6))","kind":"calendar","what":"a call"}"#
                coming = #"{"kind":"wake_up","day":"\#(day(3))","title":"Northwind's answer"}"#
            case "sam":
                seen = #"{"day":"\#(day(-12))","kind":"calendar","what":"coffee"}"#
                coming = ""
            default:
                seen = #"{"day":"\#(day(-(id.count * 7) % 80))","kind":"journal"}"#
                coming = ""
            }
            let contact = id == "omar" || id.hasPrefix("other") ? "" : #""contact":"c-\#(id)","#
            let gist = id == "omar" ? #""gist":"five-a-side","# : ""
            return
                #"{"id":"\#(id)","name":"\#(name)",\#(gist)\#(contact)"circle":"\#(circle)","last_seen":\#(seen),"coming_up":[\#(coming)]}"#
        }

        static var peopleJSON: String {
            let list = circles.map { circle in
                #"{"name":"\#(circle.0)",\#(circle.0 == "Others" ? #""others":true,"# : "")"people":[\#(circle.1.map { summary($0.0, $0.1, circle: circle.0) }.joined(separator: ","))]}"#
            }
            return #"{"count":48,"linked":41,"circles":[\#(list.joined(separator: ","))]}"#
        }

        static func person(_ id: String) -> String {
            let found = circles.flatMap { circle in circle.1.map { ($0, circle.0) } }.first {
                $0.0.0 == id
            }
            let (name, circle) = found.map { ($0.0.1, $0.1) } ?? ("Someone", "Others")
            let card =
                id == "omar"
                ? #","card":{"uid":"c-omar","name":"Omar Haddad","phones":[{"value":"07700 900142","label":"mobile","preferred":true}],"emails":[{"value":"omar.haddad@example.com","label":"home"}],"addresses":[{"label":"home","street":"21 Kestrel Lane","city":"Edinburgh","region":"","postcode":"EH11 2AB","country":"United Kingdom"}],"birthday":{"month":1,"day":9}}"#
                : ""
            let markdown =
                id == "omar"
                ? #"- Plays five-a-side in Dalry on Tuesdays.\n- Vegetarian. Always orders the fig thing.\n- Wants to come to Lisbon if work lets him."#
                : #"- \#(name) is in your \#(circle.lowercased()) circle."#
            let moments =
                id == "omar"
                ? [
                    #"{"day":"\#(day(-4))","text":"Orrin's. The best fig thing all month.","from":"journal","page":"memory:journal/\#(day(-4))"}"#,
                    #"{"day":"\#(day(-7))","text":"Five-a-side, then chips in the rain.","from":"day_note"}"#,
                    #"{"day":"\#(day(-52))","text":"Orrin's with Leo; we stayed till close.","from":"journal"}"#,
                ] : []
            let shared =
                id == "omar"
                ? #"{"place":"orrins","title":"Orrin's"},{"place":"pitch","title":"Five-a-side"}"#
                : ""
            return
                #"{"person":\#(summary(id, name, circle: circle)),"page":"memory:people/\#(id)"\#(card),"markdown":"\#(markdown)","moments":[\#(moments.joined(separator: ","))],"places":[\#(shared)],"together":{"since":"\#(day(-90))","days":9,"hours":21.5}}"#
        }

        // MARK: Getting to know you

        /// The places to name and the people to link, as open questions, for Getting to know you.
        static var questions: [String] {
            guard on else { return [] }
            // `know-people` leaves the places out, as in the people still.
            return [contactQuestion] + (screen == "know-people" ? [] : placeQuestions)
        }

        static var placeQuestions: [String] {
            [
                #"{"id":"q_dalry","track":"places","state":"open","understood":"You were off Dalry Road for two hours on Tuesday evening, and four Tuesdays before.","missing":"Tuesday, 2 hours here. What was it?","why":"So your Tuesdays make sense to me.","options":["Five-a-side","A class","Someone's place"],"asked_at":"\#(at(-1, 9))","changed_at":"\#(at(-1, 9))","kind":"place","place":{"place":"pitch","latitude":55.9436,"longitude":-3.2215,"arrived_at":"\#(at(-7, 19, 40))","departed_at":"\#(at(-7, 21, 40))","minutes":120,"visits":5,"hours":10,"street":"12 Dalry Road","locality":"Edinburgh"}}"#,
                #"{"id":"q_market","track":"places","state":"open","understood":"Saturday morning, off Leith Walk.","missing":"Saturday, 40 minutes here, around 11. What was it?","why":"So I can name it on your map.","options":["A market","Brunch","A shop"],"asked_at":"\#(at(-1, 9))","changed_at":"\#(at(-1, 9))","kind":"place","place":{"place":"market","latitude":55.9668,"longitude":-3.1748,"arrived_at":"\#(at(-3, 10, 50))","departed_at":"\#(at(-3, 11, 30))","minutes":40,"visits":3,"hours":2,"street":"Leith Walk"}}"#,
            ]
        }

        static var contactQuestion: String {
            #"{"id":"q_omar","track":"people","state":"open","understood":"Mentioned 14 times: five-a-side, Orrin's, Lisbon.","missing":"Is this Omar from your contacts?","why":"So his page and his card are one.","options":["c-omar-h","c-omar-l"],"asked_at":"\#(at(-1, 9))","changed_at":"\#(at(-1, 9))","kind":"contact","contact":{"person":"omar","name":"Omar","candidates":[{"uid":"c-omar-h","name":"Omar Haddad","hint":"mobile · Edinburgh · in Five-a-side"},{"uid":"c-omar-l","name":"Omar Lindqvist","hint":"work · Halcyon · added in 2023"}]}}"#
        }
    }

    extension LifeSearch {
        /// The app's search, for the stills to start one.
        @MainActor static weak var shared: LifeSearch?
    }

    nonisolated extension LifeStills {
        // MARK: Life's own answers

        static let gists = [
            "So far: the café, the office, Northwind.", "The office, the gym, an early night.",
            "A short run, then nothing at all.", "Up the hill with Mira, then hers for lunch.",
            "Worked from home all day. Orrin's with Omar, and the fig thing.",
            "Leo's for the Lisbon talk.", "The gym, the office, the boiler again.",
        ]

        static func lifeDays(_ from: String, _ to: String) -> String {
            let length = LifeCalendar.distance(from: from, to: to) + 1
            let last = min(to, today)
            var days: [String] = []
            var day = last
            while day >= from, days.count < 366 {
                let ago = LifeCalendar.distance(from: day, to: today)
                var fields = [#""day":"\#(day)""#]
                if ago < gists.count {
                    fields.append(#""gist":"\#(gists[ago])""#)
                    fields.append(#""journal":"memory:journal/\#(day)""#)
                }
                if length <= 31 { fields.append(#""thread":\#(thread(day))"#) }
                days.append("{" + fields.joined(separator: ",") + "}")
                day = LifeCalendar.adding(-1, to: day)
            }
            var weeks: [String] = []
            if (8...62).contains(length) {
                let lines = [
                    "The final, and a lot of the office.",
                    "Up the hill with Mira. Orrin's with Omar.",
                    "The boiler again. Lisbon talk at Leo's.", "Settling in at Hearthside.",
                ]
                var monday = LifeCalendar.range(.week, around: last).from
                var index = 0
                while monday >= LifeCalendar.range(.week, around: from).from, index < 10 {
                    let line = index < lines.count ? #","line":"\#(lines[index])""# : ""
                    weeks.append(
                        #"{"from":"\#(max(monday, from))","to":"\#(min(LifeCalendar.adding(6, to: monday), to))"\#(line)}"#
                    )
                    monday = LifeCalendar.adding(-7, to: monday)
                    index += 1
                }
            }
            let line: String? =
                switch length {
                case 1:
                    from == today
                        ? "The final's behind you. I kept the day as you went; I'll write it up tonight."
                        : nil
                case 2...7: "Home and the office, mostly. The gym four times, Leo's on Thursday."
                case 8...31: "Home, the office, the gym most mornings. One new place I can't name."
                default: "Three continents. India was the longest: two weeks, for Anya's wedding."
                }
            let overlapping = zip(chaptersJSON, chapters).filter {
                $0.1.began <= to && ($0.1.ended ?? today) >= from
            }
            .map(\.0)
            let inside = zip(tripsJSON, trips).filter { $0.1.to >= from && $0.1.from <= to }.map(
                \.0)
            let said = line.map { #""line":"\#($0)","# } ?? ""
            return
                #"{"from":"\#(from)","to":"\#(to)",\#(said)"days":[\#(days.joined(separator: ","))],"weeks":[\#(weeks.joined(separator: ","))],"chapters":[\#(overlapping.joined(separator: ","))],"trips":[\#(inside.joined(separator: ","))]}"#
        }

        static var goingOn: String {
            func thread(
                _ id: String, _ group: String, _ title: String, status: String, line: String,
                began: Int, ends: String? = nil, marks: [Int], steps: [(String, String)] = [],
                working: Bool = false, motion: String? = nil, kind: String? = nil,
                page: String? = nil
            ) -> String {
                var fields = [
                    #""id":"\#(id)""#, #""group":"\#(group)""#, #""title":"\#(title)""#,
                    #""status":"\#(status)""#, #""line":"\#(line)""#, #""began":"\#(day(began))""#,
                    #""marks":[\#(marks.map { #"{"at":"\#(at($0, 10))"}"# }.joined(separator: ","))]"#,
                    #""working":\#(working)"#,
                ]
                if let ends { fields.append(#""ends":"\#(ends)""#) }
                if !steps.isEmpty {
                    fields.append(
                        #""steps":[\#(steps.map { #"{"title":"\#($0.0)","status":"\#($0.1)"}"# }.joined(separator: ","))]"#
                    )
                }
                if let motion { fields.append(#""motion":"\#(motion)""#) }
                if let kind { fields.append(#""kind":"\#(kind)""#) }
                if let page { fields.append(#""page":"\#(page)""#) }
                return "{" + fields.joined(separator: ",") + "}"
            }
            let next = String(Int(year)! + 1)
            let list = [
                thread(
                    "motion:northwind", "matters", "Northwind", status: "Final today",
                    line: "You came out smiling. I'm watching for their email.", began: -50,
                    marks: [-50, -36, -19, 0], working: true, motion: "northwind", kind: "career"),
                thread(
                    "motion:mira-birthday", "matters", "Mira's birthday",
                    status: LifeCalendar.format(day(10), "EEE d MMM"),
                    line: "The ceramics class, booked for two.", began: -14, ends: day(10),
                    marks: [-14, -3],
                    motion: "mira-birthday", kind: "occasion"),
                thread(
                    "motion:lisbon", "projects", "Lisbon in March", status: "Flights held till Sun",
                    line: "Leo's in, Omar's a maybe. I'll ask you on Saturday.", began: -22,
                    ends: "\(next)-03-14", marks: [-22, -6],
                    steps: [("Dates", "done"), ("Flights", "doing"), ("Flat", "planned")],
                    working: true, motion: "lisbon", kind: "trip"),
                thread(
                    "memory:projects/spare-room", "projects", "The spare room",
                    status: "2 of 5 done",
                    line: "Shelves up. The desk comes on Thursday.", began: -34, marks: [-34, -16],
                    steps: [
                        ("Clear it", "done"), ("Shelves", "done"), ("Desk", "planned"),
                        ("Lamp", "planned"), ("Paint", "planned"),
                    ],
                    page: "memory:projects/spare-room"),
                thread(
                    "motion:spring-10k", "goals", "Spring 10k", status: "Week 4 of 10",
                    line: "Three runs a week. Tonight's is with Leo.", began: -29,
                    ends: "\(next)-03-14",
                    marks: Array(stride(from: -29, through: -1, by: 3)), motion: "spring-10k",
                    kind: "training"),
                thread(
                    "memory:goals/portuguese", "goals", "Portuguese", status: "12 days running",
                    line: "Ten minutes a day, for Lisbon. You haven't missed one.", began: -12,
                    ends: "\(next)-03-01", marks: Array(-11...0), page: "memory:goals/portuguese"),
            ]
            return #"{"threads":[\#(list.joined(separator: ","))]}"#
        }

        static var aboutYou: String {
            #"{"portrait":{"text":"You plan in bursts, then want it all to just happen. You run to think, cook to unwind, and you'd take one long dinner over three quick drinks.","address":"memory:portrait"},"helping":{"lines":["Short and straight. Reasons when you ask.","Drafts only. You press send.","Small things, just do. Big ones, ask first."],"address":"memory:how-to-help"},"tastes":[\#(["Figs", "Window seats", "Old bookshops", "Spicy, not hot", "Long walks", "No musicals"].map { #"{"text":"\#($0)","address":"memory:topics/tastes"}"# }.joined(separator: ","))],"learnt":\#(learntLines),"tracks":[],"to_ask":3}"#
        }

        static var learntLines: String {
            String(learnt.dropFirst(#"{"lines":"#.count).dropLast())
        }

        static var searchAnswer: String {
            let friday = day(-4)
            let orrins = placeJSON(spots.first { $0.id == "orrins" }!, hours: 6, visits: 3)
            return
                #"{"query":"dinner with Omar","answer":"Orrin's, last \#(LifeCalendar.format(friday, "EEEE")), 19:40 to 22:10. You wrote that the fig thing was the best you'd had all month.","days":[{"day":"\#(friday)","gist":"Worked from home all day. Orrin's with Omar, and the fig thing.","journal":"memory:journal/\#(friday)","excerpt":"Orrin's with Omar","thread":\#(thread(friday))},{"day":"\#(year)-10-03","excerpt":"Orrin's with Leo and Omar"},{"day":"\#(year)-05-15","excerpt":"Dinner with Omar in Lisbon"}],"places":[\#(orrins)],"people":[\#(summary("omar", "Omar", circle: "Friends"))],"going_on":[],"made":[],"messages":[]}"#
        }
    }
#endif
