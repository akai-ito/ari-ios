import Foundation

// What the box made of the trail: places, the heat of where the time went, a day's thread of
// places, its trail and the trips away. Days are `YYYY-MM-DD`, in your own time zone.

/// A place's id. Opaque: the box makes it when visits first gather at a spot.
public struct PlaceID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// What sort of place it is: `unknown` until it's named. One Ari doesn't know reads as `other`.
public struct PlaceKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let home = PlaceKind(rawValue: "home")
    public static let work = PlaceKind(rawValue: "work")
    public static let gym = PlaceKind(rawValue: "gym")
    public static let friend = PlaceKind(rawValue: "friend")
    public static let family = PlaceKind(rawValue: "family")
    public static let cafe = PlaceKind(rawValue: "cafe")
    public static let restaurant = PlaceKind(rawValue: "restaurant")
    public static let bar = PlaceKind(rawValue: "bar")
    public static let shop = PlaceKind(rawValue: "shop")
    public static let school = PlaceKind(rawValue: "school")
    public static let health = PlaceKind(rawValue: "health")
    public static let outdoors = PlaceKind(rawValue: "outdoors")
    public static let travel = PlaceKind(rawValue: "travel")
    public static let other = PlaceKind(rawValue: "other")
    public static let unknown = PlaceKind(rawValue: "unknown")
    public static let known = [
        home, work, gym, friend, family, cafe, restaurant, bar, shop, school, health, outdoors,
        travel, other, unknown,
    ]

    /// As Ari treats it: one it doesn't know is `other`.
    public var shown: PlaceKind { isKnown ? self : .other }
}

/// A spot your visits gathered at, within about 75 m.
public struct Place: Sendable, Equatable, Hashable, Identifiable, Decodable {
    public let id: PlaceID
    /// Yours or Kumo's, once it has one.
    public let name: String?
    /// Apple's, as the phone gave it.
    public let appleName: String?
    public let kind: PlaceKind
    public let latitude: Double
    public let longitude: Double
    /// How far its visits spread, in metres.
    public let radius: Int
    /// True hours there, in the range asked or all time.
    public let hours: Double
    public let visits: Int
    public let firstVisit: Timestamp
    public let lastVisit: Timestamp
    /// You're there now.
    public let here: Bool
    public let street: String?
    public let locality: String?
    public let country: String?
    public let countryCode: String?
    /// Known only from where photos were taken.
    public let fromPhotos: Bool

    /// What to call it: its name, else Apple's, else its street.
    public var title: String { name ?? appleName ?? street ?? "Somewhere unnamed" }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(PlaceID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        appleName = try c.decodeIfPresent(String.self, forKey: .appleName)
        kind = try c.decode(PlaceKind.self, forKey: .kind)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        radius = try c.decode(Int.self, forKey: .radius)
        hours = try c.decode(Double.self, forKey: .hours)
        visits = try c.decode(Int.self, forKey: .visits)
        firstVisit = try c.decode(Timestamp.self, forKey: .firstVisit)
        lastVisit = try c.decode(Timestamp.self, forKey: .lastVisit)
        here = try c.decodeIfPresent(Bool.self, forKey: .here) ?? false
        street = try c.decodeIfPresent(String.self, forKey: .street)
        locality = try c.decodeIfPresent(String.self, forKey: .locality)
        country = try c.decodeIfPresent(String.self, forKey: .country)
        countryCode = try c.decodeIfPresent(String.self, forKey: .countryCode)
        fromPhotos = try c.decodeIfPresent(Bool.self, forKey: .fromPhotos) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case id, name, kind, latitude, longitude, radius, hours, visits, here, street, locality
        case country
        case appleName = "apple_name"
        case firstVisit = "first_visit"
        case lastVisit = "last_visit"
        case countryCode = "country_code"
        case fromPhotos = "from_photos"
    }
}

/// One stay at a place.
public struct PlaceVisit: Sendable, Equatable, Hashable, Decodable {
    public let arrivedAt: Timestamp?
    /// Absent while you're there.
    public let departedAt: Timestamp?
    public let minutes: Int
    /// Seen in photos taken there, not a visit iOS recorded.
    public let fromPhotos: Bool

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        arrivedAt = try c.decodeIfPresent(Timestamp.self, forKey: .arrivedAt)
        departedAt = try c.decodeIfPresent(Timestamp.self, forKey: .departedAt)
        minutes = try c.decode(Int.self, forKey: .minutes)
        fromPhotos = try c.decodeIfPresent(Bool.self, forKey: .fromPhotos) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case minutes
        case arrivedAt = "arrived_at"
        case departedAt = "departed_at"
        case fromPhotos = "from_photos"
    }
}

/// The answer to `GET /v0/places`: ranked by true hours, most first.
public struct PlaceList: Sendable, Equatable, Decodable {
    public let places: [Place]
}

/// The answer to `GET /v0/places/{place}`: the place and every visit, newest first, then who you
/// went with, a moment from the journal there and Kumo's line about it.
public struct PlacePage: Sendable, Equatable, Decodable {
    public let place: Place
    public let visits: [PlaceVisit]
    /// Most visits together first, then whoever's on the calendar there with you soon.
    public let companions: [PlaceCompanion]
    /// The newest journal line, on a day you were there, that names the place.
    public let moment: PlaceMoment?
    /// Kumo's line about the place; absent when it has nothing to go on or couldn't write it.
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

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        place = try c.decode(Place.self, forKey: .place)
        visits = try c.decode([PlaceVisit].self, forKey: .visits)
        companions = try c.decodeIfPresent([PlaceCompanion].self, forKey: .companions) ?? []
        moment = try c.decodeIfPresent(PlaceMoment.self, forKey: .moment)
        line = try c.decodeIfPresent(String.self, forKey: .line)
    }

    /// The same page with the place as it is now, such as after a rename.
    public func with(_ place: Place) -> PlacePage {
        PlacePage(place: place, visits: visits, companions: companions, moment: moment, line: line)
    }

    enum CodingKeys: String, CodingKey {
        case place, visits, companions, moment, line
    }
}

/// Someone you went to a place with, from what's written and the calendar, never from tracking.
public struct PlaceCompanion: Sendable, Equatable, Hashable, Identifiable, Decodable {
    public struct Next: Sendable, Equatable, Hashable, Decodable {
        public let day: String
        public let at: Timestamp?
    }

    public var id: PersonID { person }
    public let person: PersonID
    public let name: String
    public let photo: PhotoName?
    /// The days you were there together.
    public let visits: Int
    /// The last day you were there together.
    public let last: String?
    /// The next time you're on the calendar there together.
    public let next: Next?
}

/// A line from the journal that names a place.
public struct PlaceMoment: Sendable, Equatable, Hashable, Decodable {
    public let day: String
    public let text: String
    /// The journal page it's from.
    public let journal: PageAddress
}

/// The body of `PATCH /v0/places/{place}`: a new name, a kind, or "not a place".
public struct PlaceChange: Sendable, Equatable, Codable {
    public var name: String?
    public var kind: PlaceKind?
    public var notAPlace: Bool

    public init(name: String? = nil, kind: PlaceKind? = nil, notAPlace: Bool = false) {
        self.name = name
        self.kind = kind
        self.notAPlace = notAPlace
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        kind = try c.decodeIfPresent(PlaceKind.self, forKey: .kind)
        notAPlace = try c.decodeIfPresent(Bool.self, forKey: .notAPlace) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(kind, forKey: .kind)
        if notAPlace { try c.encode(true, forKey: .notAPlace) }
    }

    enum CodingKeys: String, CodingKey {
        case name, kind
        case notAPlace = "not_a_place"
    }
}

/// The answer to changing a place.
public struct PlaceResult: Sendable, Equatable, Decodable {
    public let place: Place
}

/// A stretch away from home, at least 50 km from it and for at least a night.
public struct AwayTrip: Sendable, Equatable, Hashable, Identifiable, Decodable {
    public struct Country: Sendable, Equatable, Hashable, Decodable {
        public let name: String
        public let code: String?
    }

    /// Its first day; a journal entry points at it as `trip:<id>`.
    public let id: String
    public let from: String
    public let to: String
    public let days: Int
    /// Most time first.
    public let countries: [Country]
    /// Most time first.
    public let cities: [String]
    public let latitude: Double
    public let longitude: Double
    /// How far that is from home.
    public let kilometres: Int
    public let fromPhotos: Bool

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        from = try c.decode(String.self, forKey: .from)
        to = try c.decode(String.self, forKey: .to)
        days = try c.decode(Int.self, forKey: .days)
        countries = try c.decode([Country].self, forKey: .countries)
        cities = try c.decode([String].self, forKey: .cities)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        kilometres = try c.decode(Int.self, forKey: .kilometres)
        fromPhotos = try c.decodeIfPresent(Bool.self, forKey: .fromPhotos) ?? false
    }

    /// What to call it: the country, or the first city.
    public var title: String { countries.first?.name ?? cities.first ?? "Away" }

    enum CodingKeys: String, CodingKey {
        case id, from, to, days, countries, cities, latitude, longitude, kilometres
        case fromPhotos = "from_photos"
    }
}

/// The answer to `GET /v0/location/trips`: newest first.
public struct AwayTrips: Sendable, Equatable, Decodable {
    public let trips: [AwayTrip]
}

/// The answer to `GET /v0/location/heat`: hours over a range, summed into map cells, brightest
/// first.
public struct Heat: Sendable, Equatable, Decodable {
    public let from: String
    public let to: String
    public let precision: Int
    /// The hours at which a cell is fully lit.
    public let full: Double
    public let cells: [HeatCell]
}

/// One geohash cell's share of the time.
public struct HeatCell: Sendable, Equatable, Hashable, Identifiable, Decodable {
    public let cell: String
    public let latitude: Double
    public let longitude: Double
    public let south: Double
    public let west: Double
    public let north: Double
    public let east: Double
    /// Hours there, with days away counted as 14 h.
    public let hours: Double
    /// How lit it is, from 0 to 1.
    public let glow: Double

    public var id: String { cell }
}

/// The answer to `GET /v0/location/days/{day}/trail`: the day's route as a simplified line.
public struct DayTrail: Sendable, Equatable, Decodable {
    public struct Point: Sendable, Equatable, Hashable, Decodable {
        public let at: Timestamp
        public let latitude: Double
        public let longitude: Double
    }

    public let day: String
    public let points: [Point]
}

/// The answer to `GET /v0/location/days/{day}`: the stops and the moves between them, in order.
public struct PlaceDay: Sendable, Equatable, Decodable {
    public enum Item: Sendable, Equatable, Hashable {
        case stop(PlaceStop)
        case move(PlaceMove)
    }

    public let day: String
    public let items: [Item]
    /// The day is known only from where photos were taken.
    public let fromPhotos: Bool

    public var stops: [PlaceStop] {
        items.compactMap { if case .stop(let stop) = $0 { stop } else { nil } }
    }

    public var moves: [PlaceMove] {
        items.compactMap { if case .move(let move) = $0 { move } else { nil } }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        fromPhotos = try c.decodeIfPresent(Bool.self, forKey: .fromPhotos) ?? false
        var list = try c.nestedUnkeyedContainer(forKey: .items)
        var items: [Item] = []
        // An item of a kind Ari doesn't know is skipped.
        while !list.isAtEnd {
            let probe = try list.superDecoder()
            switch try Tagged(from: probe).kind {
            case "stop": items.append(.stop(try PlaceStop(from: probe)))
            case "move": items.append(.move(try PlaceMove(from: probe)))
            default: continue
            }
        }
        self.items = items
    }

    private struct Tagged: Decodable {
        let kind: String
    }

    enum CodingKeys: String, CodingKey {
        case day, items
        case fromPhotos = "from_photos"
    }
}

/// A stay at a place within a day. It may have begun the day before, or end the day after.
public struct PlaceStop: Sendable, Equatable, Hashable, Decodable {
    public let place: PlaceID
    public let name: String?
    public let appleName: String?
    public let placeKind: PlaceKind
    public let latitude: Double
    public let longitude: Double
    public let arrivedAt: Timestamp?
    public let departedAt: Timestamp?
    /// Minutes of it within the day.
    public let minutes: Int
    /// You're still there.
    public let here: Bool

    public var title: String { name ?? appleName ?? "Somewhere unnamed" }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        place = try c.decode(PlaceID.self, forKey: .place)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        appleName = try c.decodeIfPresent(String.self, forKey: .appleName)
        placeKind = try c.decode(PlaceKind.self, forKey: .placeKind)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        arrivedAt = try c.decodeIfPresent(Timestamp.self, forKey: .arrivedAt)
        departedAt = try c.decodeIfPresent(Timestamp.self, forKey: .departedAt)
        minutes = try c.decode(Int.self, forKey: .minutes)
        here = try c.decodeIfPresent(Bool.self, forKey: .here) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case place, name, latitude, longitude, minutes, here
        case appleName = "apple_name"
        case placeKind = "place_kind"
        case arrivedAt = "arrived_at"
        case departedAt = "departed_at"
    }
}

/// The way from one stop to the next.
public struct PlaceMove: Sendable, Equatable, Hashable, Decodable {
    /// A guess from the speed. One Ari doesn't know reads as a ride.
    public struct Mode: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let walk = Mode(rawValue: "walk")
        public static let cycle = Mode(rawValue: "cycle")
        public static let ride = Mode(rawValue: "ride")
        public static let flight = Mode(rawValue: "flight")
        public static let known = [walk, cycle, ride, flight]
    }

    public let startedAt: Timestamp
    public let endedAt: Timestamp
    public let minutes: Int
    public let metres: Int
    /// Whether `metres` follows live points rather than the straight line.
    public let traced: Bool
    public let mode: Mode

    enum CodingKeys: String, CodingKey {
        case minutes, metres, traced, mode
        case startedAt = "started_at"
        case endedAt = "ended_at"
    }
}

/// The spot a place question asks about, for Kumo on the map.
public struct PlaceAsk: Sendable, Equatable, Hashable, Decodable {
    public let place: PlaceID
    public let latitude: Double
    public let longitude: Double
    /// When the stay Kumo asks about began.
    public let arrivedAt: Timestamp
    /// When it ended; absent while you're still there.
    public let departedAt: Timestamp?
    public let minutes: Int
    /// How many times you've been there.
    public let visits: Int
    /// Your time there in all.
    public let hours: Double
    public let appleName: String?
    public let street: String?
    public let locality: String?

    enum CodingKeys: String, CodingKey {
        case place, latitude, longitude, minutes, visits, hours, street, locality
        case arrivedAt = "arrived_at"
        case departedAt = "departed_at"
        case appleName = "apple_name"
    }
}
