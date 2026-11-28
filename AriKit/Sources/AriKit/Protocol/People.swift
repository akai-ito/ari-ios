import Foundation

// People: Kumo's People pages joined with the cards in your iCloud Contacts, grouped by circle in
// the order you set. Days are `YYYY-MM-DD`.

/// A person, by their People page's name in memory, such as `omar` for memory:people/omar.
public struct PersonID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A card's uid in your iCloud Contacts, as the box reads them. The phone's own ids differ.
public struct ContactUID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A Contacts photo, named by what's in it: a name always means the same bytes.
public struct PhotoName: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// The answer to `GET /v0/people`: every circle in your order, Others last unless you moved it.
public struct People: Sendable, Equatable, Decodable {
    public let circles: [PeopleCircle]
    /// How many people have a People page.
    public let count: Int
    /// How many of them are linked to a card in your Contacts.
    public let linked: Int

    public init(circles: [PeopleCircle], count: Int, linked: Int) {
        self.circles = circles
        self.count = count
        self.linked = linked
    }
}

public struct PeopleCircle: Sendable, Equatable, Hashable, Identifiable, Decodable {
    /// As you named it, such as "Friends".
    public let name: String
    /// The catch-all, for anyone whose circle isn't in your list.
    public let others: Bool
    public let people: [PersonSummary]

    public var id: String { name }

    public init(name: String, others: Bool = false, people: [PersonSummary]) {
        self.name = name
        self.others = others
        self.people = people
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        others = try c.decodeIfPresent(Bool.self, forKey: .others) ?? false
        people = try c.decode([PersonSummary].self, forKey: .people)
    }

    enum CodingKeys: String, CodingKey { case name, others, people }
}

/// Someone as the People list shows them.
public struct PersonSummary: Sendable, Equatable, Hashable, Identifiable, Decodable {
    public let id: PersonID
    /// What Kumo calls them.
    public let name: String
    public let gist: String?
    /// The circle they're listed under.
    public let circle: String
    /// The card their page is linked to, once it is.
    public let contact: ContactUID?
    public let photo: PhotoName?
    public let lastSeen: LastSeen?
    /// Soonest first, at most five.
    public let comingUp: [PersonComingUp]

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(PersonID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        gist = try c.decodeIfPresent(String.self, forKey: .gist)
        circle = try c.decode(String.self, forKey: .circle)
        contact = try c.decodeIfPresent(ContactUID.self, forKey: .contact)
        photo = try c.decodeIfPresent(PhotoName.self, forKey: .photo)
        lastSeen = try c.decodeIfPresent(LastSeen.self, forKey: .lastSeen)
        comingUp = try c.decodeIfPresent([PersonComingUp].self, forKey: .comingUp) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, name, gist, circle, contact, photo
        case lastSeen = "last_seen"
        case comingUp = "coming_up"
    }
}

/// The latest evidence of time with someone.
public struct LastSeen: Sendable, Equatable, Hashable, Decodable {
    public struct Kind: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let calendar = Kind(rawValue: "calendar")
        public static let place = Kind(rawValue: "place")
        public static let journal = Kind(rawValue: "journal")
        public static let dayNote = Kind(rawValue: "day_note")
        public static let chat = Kind(rawValue: "chat")
        public static let known = [calendar, place, journal, dayNote, chat]
    }

    public let day: String
    public let kind: Kind
    public let at: Timestamp?
    /// What it was, in a few words.
    public let what: String?
}

/// Something coming up with someone: their birthday, an event with them, or a wake-up of Kumo's
/// that names them.
public struct PersonComingUp: Sendable, Equatable, Hashable, Decodable {
    public struct Kind: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let birthday = Kind(rawValue: "birthday")
        public static let event = Kind(rawValue: "event")
        public static let wakeUp = Kind(rawValue: "wake_up")
        public static let known = [birthday, event, wakeUp]
    }

    public let kind: Kind
    public let day: String
    public let at: Timestamp?
    public let title: String
    /// An event's iCalendar UID.
    public let event: String?
    public let wakeUp: WakeUpID?

    enum CodingKeys: String, CodingKey {
        case kind, day, at, title, event
        case wakeUp = "wake_up"
    }
}

/// The answer to `GET /v0/people/{person}`: someone's page.
public struct PersonPage: Sendable, Equatable, Decodable {
    public let person: PersonSummary
    public let page: PageAddress
    public let card: ContactCard?
    /// What Kumo knows about them, as Markdown.
    public let markdown: String
    /// Lines from journal days and day notes that mention them, newest first.
    public let moments: [PersonMoment]
    public let places: [SharedPlace]
    public let together: TimeTogether
}

/// The facts on someone's card in your iCloud Contacts, for the one-tap actions.
public struct ContactCard: Sendable, Equatable, Hashable, Decodable {
    public struct Birthday: Sendable, Equatable, Hashable, Decodable {
        public let month: Int
        public let day: Int
        public let year: Int?
    }

    public let uid: ContactUID
    public let name: String
    public let nickname: String?
    public let organisation: String?
    public let jobTitle: String?
    public let phones: [ContactValue]
    public let emails: [ContactValue]
    public let addresses: [ContactAddress]
    public let birthday: Birthday?
    public let photo: PhotoName?

    /// The preferred value first.
    public var orderedPhones: [String] { Self.ordered(phones) }
    public var orderedEmails: [String] { Self.ordered(emails) }

    private static func ordered(_ values: [ContactValue]) -> [String] {
        (values.filter(\.preferred) + values.filter { !$0.preferred }).map(\.value)
    }

    enum CodingKeys: String, CodingKey {
        case uid, name, nickname, organisation, phones, emails, addresses, birthday, photo
        case jobTitle = "job_title"
    }
}

public struct ContactValue: Sendable, Equatable, Hashable, Decodable {
    public let value: String
    public let label: String?
    public let preferred: Bool

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        value = try c.decode(String.self, forKey: .value)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        preferred = try c.decodeIfPresent(Bool.self, forKey: .preferred) ?? false
    }

    enum CodingKeys: String, CodingKey { case value, label, preferred }
}

public struct ContactAddress: Sendable, Equatable, Hashable, Decodable {
    public let label: String?
    public let street: String
    public let city: String
    public let region: String
    public let postcode: String
    public let country: String

    /// On one line, for Maps.
    public var line: String {
        [street, city, postcode, country].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

public struct PersonMoment: Sendable, Equatable, Hashable, Decodable {
    public struct Source: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let journal = Source(rawValue: "journal")
        public static let dayNote = Source(rawValue: "day_note")
        public static let known = [journal, dayNote]
    }

    public let day: String
    /// The line that mentions them.
    public let text: String
    public let from: Source
    /// The journal day it's from.
    public let page: PageAddress?
}

/// A place you share with someone. `place` is a reference to pass through: a place's page in
/// memory for now, a place's id once places have them.
public struct SharedPlace: Sendable, Equatable, Hashable, Decodable {
    public let place: String
    public let title: String

    /// The place's page in memory, when the reference is one.
    public var page: PageAddress? {
        place.hasPrefix("memory:") ? PageAddress(rawValue: place) : nil
    }

    /// The place's id, when the reference is one.
    public var placeID: PlaceID? { page == nil ? PlaceID(place) : nil }
}

/// Time together since `since` (the last 90 days), from evidence.
public struct TimeTogether: Sendable, Equatable, Hashable, Decodable {
    public let since: String
    /// The days with something together on them.
    public let days: Int
    /// The hours known, from events with them and visits.
    public let hours: Double
}

/// The answer to `GET` and `PUT /v0/people/circles`.
public struct CircleOrder: Sendable, Equatable, Decodable {
    public struct Circle: Sendable, Equatable, Hashable, Decodable {
        public let name: String
        public let count: Int
        public let others: Bool

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            count = try c.decode(Int.self, forKey: .count)
            others = try c.decodeIfPresent(Bool.self, forKey: .others) ?? false
        }

        enum CodingKeys: String, CodingKey { case name, count, others }
    }

    public let circles: [Circle]
}

/// The body of `PUT /v0/people/circles`: every circle in the order you want, Others among them.
public struct CircleOrderChange: Sendable, Equatable, Encodable {
    public struct Circle: Sendable, Equatable, Encodable {
        public var name: String
        /// Its name before, when you renamed it.
        public var was: String?

        public init(name: String, was: String? = nil) {
            self.name = name
            self.was = was
        }
    }

    public var circles: [Circle]

    public init(circles: [Circle]) { self.circles = circles }
}

/// "Is this Omar from your contacts?": a People page Kumo couldn't link on its own, with up to
/// three cards that could be them. Answer with a card's uid in `picked`, none fit for Neither, or
/// not in contacts.
public struct ContactQuestion: Sendable, Equatable, Hashable, Decodable {
    public let person: PersonID
    /// What Kumo calls them, such as "Omar".
    public let name: String
    public let candidates: [ContactCandidate]
}

/// A card that could be the person, with only what Contacts knows about it.
public struct ContactCandidate: Sendable, Equatable, Hashable, Decodable {
    public let uid: ContactUID
    public let name: String
    /// What tells it apart, such as "mobile · Edinburgh · in Five-a-side".
    public let hint: String
    public let photo: PhotoName?
}
