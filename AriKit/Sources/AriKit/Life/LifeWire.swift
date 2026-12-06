import Foundation

// Life's shapes from the server's, where the server now sends what main's screens drew.

extension PlaceCompanion {
    init(_ wire: Wire.PlaceCompanion) {
        self.init(
            person: PersonID(wire.person), name: wire.name, photo: wire.photo.map(PhotoName.init),
            visits: wire.visits, last: wire.last?.rawValue,
            next: wire.next.map { Next(day: $0.day.rawValue, at: $0.at) })
    }
}

extension PlaceMoment {
    init(_ wire: Wire.PlaceMoment) {
        self.init(day: wire.day.rawValue, text: wire.text, journal: PageAddress(wire.journal))
    }
}

extension PersonMoment {
    init(_ wire: Wire.PersonMoment) {
        self.init(
            day: wire.day.rawValue, text: wire.text, from: Source(rawValue: wire.source),
            page: wire.page.map(PageAddress.init))
    }
}

extension SharedPlace {
    init(_ wire: Wire.SharedPlace) {
        self.init(place: wire.place, title: wire.title)
    }
}

extension TimeTogether {
    init(_ wire: Wire.TimeTogether) {
        self.init(since: wire.since.rawValue, days: wire.days, hours: wire.hours)
    }
}

extension SearchMessage {
    init(_ wire: Wire.SearchMessage) {
        self.init(
            message: wire.message, thread: wire.thread == "main" ? nil : wire.thread,
            position: wire.position, at: wire.at, yours: wire.yours, excerpt: wire.excerpt)
    }
}

extension GoingOnThread {
    /// A project, goal or matter as Life's going on lists it.
    public init(_ wire: Wire.GoingOnThread) {
        self.init(
            id: wire.id, group: Group(rawValue: wire.group.rawValue), title: wire.title,
            status: wire.status, line: wire.line, began: wire.began.rawValue,
            ends: wire.ends?.rawValue, marks: wire.marks.map { Mark(at: $0.at, note: $0.note) },
            steps: wire.steps.map { Step(title: $0.title, status: $0.status) },
            next: wire.next.map { Next(text: $0.text, at: $0.at) }, working: wire.working,
            motion: wire.motion, page: wire.page.map(PageAddress.init))
    }
}

extension AwayTrip.Bounds {
    init(_ wire: Wire.TripBounds) {
        self.init(south: wire.south, west: wire.west, north: wire.north, east: wire.east)
    }
}
