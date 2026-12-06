import Foundation

// Your people as Life's screens read them, in main's shapes, each built once from what the server
// sent: Kumo's People pages joined with your Contacts cards, by circle in your order. Days are
// `YYYY-MM-DD`.

/// Every circle in your order, Others last unless you moved it.
public struct People: Sendable, Equatable {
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

    public init(_ wire: Wire.PeopleRead) {
        self.init(
            circles: wire.circles.map(PeopleCircle.init), count: wire.count, linked: wire.linked)
    }
}

public struct PeopleCircle: Sendable, Equatable, Hashable, Identifiable {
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

    public init(_ wire: Wire.Circle) {
        self.init(
            name: wire.name, others: wire.others,
            people: wire.people.map { PersonSummary($0, circle: wire.name) })
    }
}

/// Someone as the People list shows them.
public struct PersonSummary: Sendable, Equatable, Hashable, Identifiable {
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

    public init(
        id: PersonID, name: String, gist: String? = nil, circle: String,
        contact: ContactUID? = nil, photo: PhotoName? = nil, lastSeen: LastSeen? = nil,
        comingUp: [PersonComingUp] = []
    ) {
        self.id = id
        self.name = name
        self.gist = gist
        self.circle = circle
        self.contact = contact
        self.photo = photo
        self.lastSeen = lastSeen
        self.comingUp = comingUp
    }

    /// Someone as the server sends them; `circle` is the one they're listed under when the server
    /// doesn't name it. Their photo is their linked card's, when it has one.
    public init(_ wire: Wire.PersonSummary, circle: String? = nil) {
        self.init(
            id: PersonID(address: wire.address), name: wire.name, gist: wire.gist,
            circle: wire.circle ?? circle ?? "Others", contact: wire.contact.map(ContactUID.init),
            photo: wire.photo ? wire.contact.map(PhotoName.init) : nil, lastSeen: wire.lastSeen,
            comingUp: wire.comingUp)
    }
}

/// The latest evidence of time with someone.
public struct LastSeen: Sendable, Equatable, Hashable {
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
    public let at: Date?
    /// What it was, in a few words.
    public let what: String?

    public init(day: String, kind: Kind, at: Date? = nil, what: String? = nil) {
        self.day = day
        self.kind = kind
        self.at = at
        self.what = what
    }
}

/// Something coming up with someone: their birthday, an event with them, or a wake-up of Kumo's
/// that names them.
public struct PersonComingUp: Sendable, Equatable, Hashable {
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
    public let at: Date?
    public let title: String
    /// An event's iCalendar UID.
    public let event: String?
    public let wakeUp: String?

    public init(
        kind: Kind, day: String, at: Date? = nil, title: String, event: String? = nil,
        wakeUp: String? = nil
    ) {
        self.kind = kind
        self.day = day
        self.at = at
        self.title = title
        self.event = event
        self.wakeUp = wakeUp
    }
}

/// Someone's page: who they are, their card, what Kumo knows, moments, places and time together.
public struct PersonPage: Sendable, Equatable {
    public let person: PersonSummary
    public let page: PageAddress
    public let card: ContactCard?
    /// What Kumo knows about them, as Markdown.
    public let markdown: String
    /// Lines from journal days and day notes that mention them, newest first.
    public let moments: [PersonMoment]
    public let places: [SharedPlace]
    /// Time together lately; absent until the server counts it.
    public let together: TimeTogether?

    public init(
        person: PersonSummary, page: PageAddress, card: ContactCard? = nil, markdown: String,
        moments: [PersonMoment] = [], places: [SharedPlace] = [], together: TimeTogether? = nil
    ) {
        self.person = person
        self.page = page
        self.card = card
        self.markdown = markdown
        self.moments = moments
        self.places = places
        self.together = together
    }

    public init(_ wire: Wire.PersonPage) {
        let person = PersonSummary(wire.person)
        self.init(
            person: person, page: PageAddress(wire.person.address),
            card: wire.card.map { ContactCard($0, uid: person.contact, photo: person.photo) },
            markdown: wire.markdown, moments: wire.moments.map(PersonMoment.init),
            places: wire.places.map(SharedPlace.init),
            together: wire.together.map(TimeTogether.init))
    }
}

/// The facts on someone's card in your iCloud Contacts, for the one-tap actions.
public struct ContactCard: Sendable, Equatable, Hashable {
    public let uid: ContactUID?
    public let name: String
    public let work: String?
    /// The preferred first, as the card has them.
    public let orderedPhones: [String]
    public let orderedEmails: [String]
    public let addresses: [ContactAddress]
    public let birthday: String?
    public let photo: PhotoName?

    public init(
        uid: ContactUID? = nil, name: String, work: String? = nil, orderedPhones: [String] = [],
        orderedEmails: [String] = [], addresses: [ContactAddress] = [], birthday: String? = nil,
        photo: PhotoName? = nil
    ) {
        self.uid = uid
        self.name = name
        self.work = work
        self.orderedPhones = orderedPhones
        self.orderedEmails = orderedEmails
        self.addresses = addresses
        self.birthday = birthday
        self.photo = photo
    }

    public init(_ wire: Wire.ContactCard, uid: ContactUID?, photo: PhotoName?) {
        self.init(
            uid: uid, name: wire.name, work: wire.work, orderedPhones: wire.phones,
            orderedEmails: wire.emails, addresses: wire.addresses.map(ContactAddress.init),
            birthday: wire.birthday, photo: photo)
    }
}

/// An address on a card, on one line, for Maps.
public struct ContactAddress: Sendable, Equatable, Hashable {
    public let line: String
    public init(line: String) { self.line = line }
}

/// A line from a journal day or a day note that mentions someone.
public struct PersonMoment: Sendable, Equatable, Hashable {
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

    public init(day: String, text: String, from: Source, page: PageAddress? = nil) {
        self.day = day
        self.text = text
        self.from = from
        self.page = page
    }
}

/// A place you share with someone: a place's page in memory, or a place's id.
public struct SharedPlace: Sendable, Equatable, Hashable {
    public let place: String
    public let title: String

    public init(place: String, title: String) {
        self.place = place
        self.title = title
    }

    /// The place's page in memory, when the reference is one.
    public var page: PageAddress? { place.hasPrefix("memory:") ? PageAddress(place) : nil }
    /// The place's id, when the reference is one.
    public var placeID: PlaceID? { page == nil ? PlaceID(place) : nil }
}

/// Time together since `since` (the last 90 days), from evidence.
public struct TimeTogether: Sendable, Equatable, Hashable {
    public let since: String
    /// The days with something together on them.
    public let days: Int
    /// The hours known, from events with them and visits.
    public let hours: Double

    public init(since: String, days: Int, hours: Double) {
        self.since = since
        self.days = days
        self.hours = hours
    }
}

// MARK: - Questions about places and people

/// What sort of question it is, when it isn't a plain one: `place` is a spot Kumo can't name yet,
/// drawn as Kumo on the map; `contact` asks which card in your Contacts a person is. One Ari
/// doesn't know reads as a plain question.
public struct QuestionKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let place = QuestionKind(rawValue: "place")
    public static let contact = QuestionKind(rawValue: "contact")
    public static let known = [place, contact]
}

/// A spot Kumo can't name yet, for Kumo on the map in a `place` question.
public struct PlaceAsk: Sendable, Equatable, Hashable {
    public let place: PlaceID
    public let latitude: Double
    public let longitude: Double
    public let arrivedAt: Date
    public let departedAt: Date?
    public let minutes: Int
    public let visits: Int
    public let hours: Double
    public let appleName: String?
    public let street: String?
    public let locality: String?
    public let title: String?
    public let guess: String?

    public init(
        place: PlaceID, latitude: Double, longitude: Double, arrivedAt: Date,
        departedAt: Date? = nil, minutes: Int, visits: Int, hours: Double,
        appleName: String? = nil, street: String? = nil, locality: String? = nil,
        title: String? = nil, guess: String? = nil
    ) {
        self.place = place
        self.latitude = latitude
        self.longitude = longitude
        self.arrivedAt = arrivedAt
        self.departedAt = departedAt
        self.minutes = minutes
        self.visits = visits
        self.hours = hours
        self.appleName = appleName
        self.street = street
        self.locality = locality
        self.title = title
        self.guess = guess
    }
}

/// "Is this Omar from your contacts?": a People page Kumo couldn't link on its own, with up to
/// three cards that could be them.
public struct ContactQuestion: Sendable, Equatable, Hashable {
    public let person: PersonID
    /// What Kumo calls them, such as "Omar".
    public let name: String
    public let candidates: [ContactCandidate]

    public init(person: PersonID, name: String, candidates: [ContactCandidate]) {
        self.person = person
        self.name = name
        self.candidates = candidates
    }
}

/// A card that could be the person, with only what Contacts knows about it.
public struct ContactCandidate: Sendable, Equatable, Hashable {
    public let uid: ContactUID
    public let name: String
    /// What tells it apart, such as "mobile · Edinburgh · in Five-a-side".
    public let hint: String
    public let photo: PhotoName?

    public init(uid: ContactUID, name: String, hint: String, photo: PhotoName? = nil) {
        self.uid = uid
        self.name = name
        self.hint = hint
        self.photo = photo
    }
}
