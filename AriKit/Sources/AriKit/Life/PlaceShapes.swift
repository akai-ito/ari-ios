import Foundation

// Your places as Life's screens read them, in main's shapes, each built once from what the server
// sent. Where the server doesn't send something yet, `LifeShims` says so and it reads as absent.

public typealias PlaceKind = Wire.PlaceKind
public typealias PlaceGuess = Wire.PlaceGuess

extension Wire.PlaceKind {
    /// As Ari draws it: one it doesn't know is other.
    public var shown: Wire.PlaceKind { Self.allCases.contains(self) ? self : .other }
}

/// Somewhere your visits gathered, as Life lists it.
public struct Place: Sendable, Equatable, Hashable, Identifiable {
    /// Who named a place.
    public struct Namer: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let you = Namer(rawValue: "you")
        public static let kumo = Namer(rawValue: "kumo")
        public static let known = [you, kumo]
    }

    public let id: PlaceID
    public let name: String?
    public let appleName: String?
    public let kind: PlaceKind
    public let latitude: Double
    public let longitude: Double
    public let radius: Int
    public let hours: Double
    public let visits: Int
    public let firstVisit: Date?
    public let lastVisit: Date?
    /// You're there now: a visit there that hasn't ended.
    public let here: Bool
    public let street: String?
    public let locality: String?
    public let country: String?
    public let countryCode: String?
    /// Known only from your photos' locations: rough, so its name says "near".
    public let fromPhotos: Bool
    public let namedBy: Namer?
    public let area: String?
    public let guess: PlaceGuess?

    public init(
        id: PlaceID, name: String? = nil, appleName: String? = nil, kind: PlaceKind = .unknown,
        latitude: Double, longitude: Double, radius: Int = 50, hours: Double = 0, visits: Int = 0,
        firstVisit: Date? = nil, lastVisit: Date? = nil, here: Bool = false,
        street: String? = nil, locality: String? = nil, country: String? = nil,
        countryCode: String? = nil, fromPhotos: Bool = false, namedBy: Namer? = nil,
        area: String? = nil, guess: PlaceGuess? = nil
    ) {
        self.id = id
        self.name = name
        self.appleName = appleName
        self.kind = kind
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
        self.hours = hours
        self.visits = visits
        self.firstVisit = firstVisit
        self.lastVisit = lastVisit
        self.here = here
        self.street = street
        self.locality = locality
        self.country = country
        self.countryCode = countryCode
        self.fromPhotos = fromPhotos
        self.namedBy = namedBy
        self.area = area
        self.guess = guess
    }

    /// A place as the server sends it; `here` when a visit there hasn't ended.
    public init(_ wire: Wire.Place, here: Bool = false) {
        self.init(
            id: PlaceID(wire.id), name: wire.name, appleName: wire.appleName,
            kind: wire.home ? .home : wire.kind, latitude: wire.latitude,
            longitude: wire.longitude, radius: wire.radius, hours: wire.hours,
            visits: wire.visits, firstVisit: wire.firstVisit, lastVisit: wire.lastVisit,
            here: here, street: wire.street, locality: wire.locality, country: wire.country,
            countryCode: wire.countryCode, fromPhotos: wire.fromPhotos,
            namedBy: wire.namedBy.map(Namer.init(rawValue:)), area: wire.area, guess: wire.guess)
    }

    /// Its name, or Apple's, or its street, or the town it's in.
    public var title: String {
        name ?? appleName ?? street
            ?? Self.somewhere(locality: locality, area: area ?? country, rough: fromPhotos)
    }

    /// A place with no name yet: "A spot in Leith", or "Near Leith" when it's only from photos.
    public static func somewhere(locality: String?, area: String?, rough: Bool) -> String {
        guard let town = locality ?? area else { return "A spot" }
        return rough ? "Near \(town)" : "A spot in \(town)"
    }

    /// Unnamed but worth a name: not home, an hour or more there or two visits, no guess yet.
    public var wantsGuess: Bool {
        kind != .home && name == nil && guess == nil && (hours >= 1 || visits >= 2)
    }
}

/// One visit to a place.
public struct PlaceVisit: Sendable, Equatable, Hashable, Identifiable {
    /// The server's id for it, to move it to another place or split it off; absent for a visit
    /// only seen in photos.
    public let id: String?
    public let arrivedAt: Date?
    public let departedAt: Date?
    public let minutes: Int
    public let fromPhotos: Bool
    /// Where the phone was, to find the places near it.
    public let latitude: Double?
    public let longitude: Double?

    public init(
        id: String? = nil, arrivedAt: Date?, departedAt: Date?, minutes: Int,
        fromPhotos: Bool = false, latitude: Double? = nil, longitude: Double? = nil
    ) {
        self.id = id
        self.arrivedAt = arrivedAt
        self.departedAt = departedAt
        self.minutes = minutes
        self.fromPhotos = fromPhotos
        self.latitude = latitude
        self.longitude = longitude
    }

    /// A visit as the server sends it: one still going counts up to `now`.
    public init(_ wire: Wire.Visit, now: Date = .now) {
        self.init(
            id: wire.id, arrivedAt: wire.arrivedAt, departedAt: wire.departedAt,
            minutes: Self.minutes(from: wire.arrivedAt, to: wire.departedAt ?? now),
            latitude: wire.latitude, longitude: wire.longitude)
    }

    static func minutes(from start: Date, to end: Date) -> Int {
        max(0, Int((end.timeIntervalSince(start) / 60).rounded()))
    }
}

/// Someone you've been to a place with, or are going with.
public struct PlaceCompanion: Sendable, Equatable, Hashable, Identifiable {
    public struct Next: Sendable, Equatable, Hashable {
        public let day: String
        public let at: Date?
        public init(day: String, at: Date?) {
            self.day = day
            self.at = at
        }
    }

    public var id: PersonID { person }
    public let person: PersonID
    public let name: String
    public let photo: PhotoName?
    public let visits: Int
    public let last: String?
    public let next: Next?

    public init(
        person: PersonID, name: String, photo: PhotoName? = nil, visits: Int, last: String? = nil,
        next: Next? = nil
    ) {
        self.person = person
        self.name = name
        self.photo = photo
        self.visits = visits
        self.last = last
        self.next = next
    }
}

/// A line from the journal about a place: a moment there.
public struct PlaceMoment: Sendable, Equatable, Hashable {
    public let day: String
    public let text: String
    public let journal: PageAddress
    public init(day: String, text: String, journal: PageAddress) {
        self.day = day
        self.text = text
        self.journal = journal
    }
}

/// A place's page: the place, every visit, who you went with, a moment there and Kumo's line.
public struct PlacePage: Sendable, Equatable {
    public let place: Place
    public let visits: [PlaceVisit]
    public let companions: [PlaceCompanion]
    public let moment: PlaceMoment?
    public let line: String?

    public init(
        place: Place, visits: [PlaceVisit], companions: [PlaceCompanion] = [],
        moment: PlaceMoment? = nil, line: String? = nil
    ) {
        self.place = place
        self.visits = visits
        self.companions = companions
        self.moment = moment
        self.line = line
    }

    public init(_ wire: Wire.PlacePage, now: Date = .now) {
        self.init(
            place: Place(wire.place, here: wire.visits.contains { $0.departedAt == nil }),
            visits: wire.visits.map { PlaceVisit($0, now: now) }, companions: wire.companions,
            moment: wire.moment, line: wire.line)
    }

    public func with(_ place: Place) -> PlacePage {
        PlacePage(place: place, visits: visits, companions: companions, moment: moment, line: line)
    }
}

/// A trip away from home.
public struct AwayTrip: Sendable, Equatable, Hashable, Identifiable {
    public struct Country: Sendable, Equatable, Hashable {
        public let name: String
        public let code: String?
        public init(name: String, code: String? = nil) {
            self.name = name
            self.code = code
        }
    }

    public struct Bounds: Sendable, Equatable, Hashable {
        public let south: Double
        public let west: Double
        public let north: Double
        public let east: Double
        public init(south: Double, west: Double, north: Double, east: Double) {
            self.south = south
            self.west = west
            self.north = north
            self.east = east
        }
    }

    public let id: String
    public let from: String
    public let to: String
    public let days: Int
    public let countries: [Country]
    public let cities: [String]
    /// Where it was, for the globe; absent until the server says.
    public let latitude: Double?
    public let longitude: Double?
    public let kilometres: Int
    public let fromPhotos: Bool
    public let bounds: Bounds?

    public init(
        id: String, from: String, to: String, days: Int, countries: [Country],
        cities: [String], latitude: Double? = nil, longitude: Double? = nil, kilometres: Int,
        fromPhotos: Bool = false, bounds: Bounds? = nil
    ) {
        self.id = id
        self.from = from
        self.to = to
        self.days = days
        self.countries = countries
        self.cities = cities
        self.latitude = latitude
        self.longitude = longitude
        self.kilometres = kilometres
        self.fromPhotos = fromPhotos
        self.bounds = bounds
    }

    public init(_ wire: Wire.Trip) {
        self.init(
            id: wire.id.rawValue, from: wire.start.rawValue, to: wire.end.rawValue,
            days: wire.days, countries: wire.countries.map { Country(name: $0) },
            cities: wire.cities, latitude: wire.latitude, longitude: wire.longitude,
            kilometres: wire.kilometres, fromPhotos: wire.fromPhotos, bounds: wire.bounds)
    }

    public var title: String { countries.first?.name ?? cities.first ?? "Away" }
}

/// Where the time went in a range, as cells lit by hours.
public struct Heat: Sendable, Equatable {
    public let from: String
    public let to: String
    public let precision: Int
    public let cells: [HeatCell]

    public init(from: String, to: String, precision: Int, cells: [HeatCell]) {
        self.from = from
        self.to = to
        self.precision = precision
        self.cells = cells
    }

    public init(_ wire: Wire.Heat) {
        self.init(
            from: wire.start.rawValue, to: wire.end.rawValue, precision: wire.precision,
            cells: wire.cells.map { HeatCell($0, precision: wire.precision) })
    }
}

/// One geohash cell of heat, with its edges.
public struct HeatCell: Sendable, Equatable, Hashable, Identifiable {
    public let cell: String
    public let latitude: Double
    public let longitude: Double
    public let south: Double
    public let west: Double
    public let north: Double
    public let east: Double
    public let hours: Double
    public let glow: Double
    public var id: String { cell }

    public init(
        cell: String, latitude: Double, longitude: Double, south: Double, west: Double,
        north: Double, east: Double, hours: Double, glow: Double
    ) {
        self.cell = cell
        self.latitude = latitude
        self.longitude = longitude
        self.south = south
        self.west = west
        self.north = north
        self.east = east
        self.hours = hours
        self.glow = glow
    }

    /// A cell as the server sends it: its edges follow from its centre and its geohash's length,
    /// which halves longitude and latitude in turn, five bits a character.
    public init(_ wire: Wire.HeatCell, precision: Int) {
        let bits = 5 * max(precision, 1)
        let width = 360 / pow(2, Double((bits + 1) / 2))
        let height = 180 / pow(2, Double(bits / 2))
        self.init(
            cell: wire.cell, latitude: wire.latitude, longitude: wire.longitude,
            south: wire.latitude - height / 2, west: wire.longitude - width / 2,
            north: wire.latitude + height / 2, east: wire.longitude + width / 2,
            hours: wire.hours, glow: wire.glow)
    }
}

/// The phone's trail for a day, for the line on a day's map.
public struct DayTrail: Sendable, Equatable {
    public struct Point: Sendable, Equatable, Hashable {
        public let at: Date
        public let latitude: Double
        public let longitude: Double
    }

    public let day: String
    public let points: [Point]

    public init(_ wire: Wire.Trail) {
        day = wire.day.rawValue
        points = wire.points.map {
            Point(at: $0.at, latitude: $0.latitude, longitude: $0.longitude)
        }
    }
}

/// A day's thread of places: its stops and the moves between them, in order.
public struct PlaceDay: Sendable, Equatable {
    public enum Item: Sendable, Equatable, Hashable {
        case stop(PlaceStop)
        case move(PlaceMove)
    }

    public let day: String
    public let items: [Item]
    public let fromPhotos: Bool

    public var stops: [PlaceStop] {
        items.compactMap { if case .stop(let stop) = $0 { stop } else { nil } }
    }

    public var moves: [PlaceMove] {
        items.compactMap { if case .move(let move) = $0 { move } else { nil } }
    }

    public init(day: String, items: [Item], fromPhotos: Bool = false) {
        self.day = day
        self.items = items
        self.fromPhotos = fromPhotos
    }

    /// A day as the server sends it. A move takes its times from the stops either side of it.
    public init(_ wire: Wire.DayThread, now: Date = .now) {
        var items: [Item] = []
        for (index, item) in wire.items.enumerated() {
            if let visit = item.visit {
                items.append(.stop(PlaceStop(visit: visit, place: item.place, now: now)))
            } else if let move = item.move {
                let before = wire.items[..<index].last { $0.visit != nil }?.visit
                let after = wire.items[(index + 1)...].first { $0.visit != nil }?.visit
                items.append(
                    .move(
                        PlaceMove(
                            startedAt: before?.departedAt, endedAt: after?.arrivedAt,
                            minutes: move.minutes, metres: Int((move.kilometres * 1000).rounded())
                        )))
            }
        }
        self.init(day: wire.day.rawValue, items: items, fromPhotos: wire.fromPhotos)
    }
}

/// A stop on a day's thread: a visit, and the place it was at.
public struct PlaceStop: Sendable, Equatable, Hashable {
    public let place: PlaceID
    public let name: String?
    public let appleName: String?
    public let placeKind: PlaceKind
    public let latitude: Double
    public let longitude: Double
    public let arrivedAt: Date?
    public let departedAt: Date?
    public let minutes: Int
    /// You're still there.
    public let here: Bool
    let locality: String?

    public init(
        place: PlaceID, name: String? = nil, appleName: String? = nil,
        placeKind: PlaceKind = .unknown, latitude: Double, longitude: Double,
        arrivedAt: Date? = nil, departedAt: Date? = nil, minutes: Int, here: Bool = false,
        locality: String? = nil
    ) {
        self.place = place
        self.name = name
        self.appleName = appleName
        self.placeKind = placeKind
        self.latitude = latitude
        self.longitude = longitude
        self.arrivedAt = arrivedAt
        self.departedAt = departedAt
        self.minutes = minutes
        self.here = here
        self.locality = locality
    }

    /// A visit and its place, as a day's thread sends them.
    public init(visit: Wire.Visit, place: Wire.Place?, now: Date = .now) {
        self.init(
            place: PlaceID(place?.id ?? visit.place ?? visit.id), name: place?.name,
            appleName: place?.appleName,
            placeKind: place.map { $0.home ? .home : $0.kind } ?? .unknown,
            latitude: visit.latitude, longitude: visit.longitude, arrivedAt: visit.arrivedAt,
            departedAt: visit.departedAt,
            minutes: PlaceVisit.minutes(from: visit.arrivedAt, to: visit.departedAt ?? now),
            here: visit.departedAt == nil, locality: place?.locality)
    }

    public var title: String {
        name ?? appleName ?? Place.somewhere(locality: locality, area: nil, rough: false)
    }
}

/// The way between two stops.
public struct PlaceMove: Sendable, Equatable, Hashable {
    /// How you went, when the server is sure.
    public struct Mode: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let walk = Mode(rawValue: "walk")
        public static let cycle = Mode(rawValue: "cycle")
        public static let ride = Mode(rawValue: "ride")
        public static let flight = Mode(rawValue: "flight")
        public static let known = [walk, cycle, ride, flight]
    }

    /// A place passed on the way.
    public struct Via: Sendable, Equatable, Hashable {
        public let place: PlaceID
        public let title: String
        public let latitude: Double
        public let longitude: Double
        public let minutes: Int
    }

    public let startedAt: Date?
    public let endedAt: Date?
    public let minutes: Int
    public let metres: Int
    public let mode: Mode?
    public let via: [Via]

    public init(
        startedAt: Date? = nil, endedAt: Date? = nil, minutes: Int, metres: Int,
        mode: Mode? = nil, via: [Via] = []
    ) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.minutes = minutes
        self.metres = metres
        self.mode = mode
        self.via = via
    }
}
