import Foundation

// What Life tells, in main's shapes, each built once from what the server sent: a range of days
// with Kumo's line, what's going on, what Kumo knows about you, and the search at the top.

/// A range of days told: every day up to today, newest first, its weeks, the chapters it
/// overlaps, its trips and Kumo's line for it.
public struct LifeDays: Sendable, Equatable {
    public let from: String
    public let to: String
    /// Kumo's line for the range, once written.
    public let line: String?
    public let days: [LifeDay]
    /// For a range of 8 to 62 days, newest first.
    public let weeks: [LifeWeek]
    /// Earliest first.
    public let chapters: [Chapter]
    public let trips: [AwayTrip]

    public init(
        from: String, to: String, line: String? = nil, days: [LifeDay] = [],
        weeks: [LifeWeek] = [], chapters: [Chapter] = [], trips: [AwayTrip] = []
    ) {
        self.from = from
        self.to = to
        self.line = line
        self.days = days
        self.weeks = weeks
        self.chapters = chapters
        self.trips = trips
    }

    public init(_ wire: Wire.LifeDays, now: Date = .now) {
        self.init(
            from: wire.start.rawValue, to: wire.end.rawValue, line: wire.line,
            days: wire.days.map { LifeDay($0, now: now) },
            weeks: wire.weeks.map {
                LifeWeek(from: $0.start.rawValue, to: $0.end.rawValue, line: $0.line)
            },
            chapters: wire.chapters.compactMap(Chapter.init),
            trips: wire.trips.map(AwayTrip.init))
    }

    public subscript(day: String) -> LifeDay? { days.first { $0.day == day } }

    /// The chapters as spans.
    public var spans: [ChapterSpan] { chapters.map(ChapterSpan.init) }
}

public struct LifeDay: Sendable, Equatable {
    public let day: String
    /// The journal's line for it, once the dream has written the day.
    public let gist: String?
    public let journal: PageAddress?
    /// For a range of up to 31 days, its thread of places, when it has stops.
    public let thread: PlaceDay?

    public init(day: String, gist: String? = nil, journal: PageAddress? = nil, thread: PlaceDay?) {
        self.day = day
        self.gist = gist
        self.journal = journal
        self.thread = thread
    }

    public init(_ wire: Wire.LifeDay, now: Date = .now) {
        self.init(
            day: wire.day.rawValue, gist: wire.gist, journal: wire.journal.map(PageAddress.init),
            thread: wire.thread.map { PlaceDay($0, now: now) })
    }
}

public struct LifeWeek: Sendable, Equatable, Hashable {
    public let from: String
    public let to: String
    /// Kumo's line for the week.
    public let line: String?

    public init(from: String, to: String, line: String?) {
        self.from = from
        self.to = to
        self.line = line
    }
}

/// A chapter of your life as a span of days.
public struct ChapterSpan: Sendable, Equatable, Hashable, Identifiable {
    public let page: PageAddress
    public let title: String
    public let gist: String?
    public let began: String
    /// Absent while you're in it.
    public let ended: String?

    public var id: PageAddress { page }

    public init(page: PageAddress, title: String, gist: String?, began: String, ended: String?) {
        self.page = page
        self.title = title
        self.gist = gist
        self.began = began
        self.ended = ended
    }

    public init(_ chapter: Chapter) {
        self.init(
            page: chapter.address, title: chapter.title, gist: chapter.gist,
            began: Self.day(chapter.began.rawValue),
            ended: chapter.ended.map { Self.day($0.rawValue) })
    }

    /// Whether it touches a range.
    public func touches(_ range: DayRange, today: String) -> Bool {
        began <= range.to && (ended ?? today) >= range.from
    }

    /// The first day a local time names: `2026-10` is the 1st of October.
    static func day(_ time: String) -> String {
        let day = String(time.prefix(10))
        return day.count == 7 ? day + "-01" : day.count == 4 ? day + "-01-01" : day
    }
}

/// Something going on, as a thread beside time: a matter, a project or a goal.
public struct GoingOnThread: Sendable, Equatable, Hashable, Identifiable {
    /// Matters, projects or goals. One Ari doesn't know shows under Matters.
    public struct Group: OpenValue {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let matters = Group(rawValue: "matters")
        public static let projects = Group(rawValue: "projects")
        public static let goals = Group(rawValue: "goals")
        public static let known = [matters, projects, goals]

        public var shown: Group { isKnown ? self : .matters }

        public var title: String {
            switch shown {
            case .projects: "Projects"
            case .goals: "Goals"
            default: "Matters"
            }
        }
    }

    public struct Mark: Sendable, Equatable, Hashable {
        public let at: Date
        public let note: String?
        public init(at: Date, note: String?) {
            self.at = at
            self.note = note
        }
    }

    public struct Step: Sendable, Equatable, Hashable {
        public let title: String
        /// `done`, `doing` or `planned`.
        public let status: String
        public var isDone: Bool { status == "done" }
        public init(title: String, status: String) {
            self.title = title
            self.status = status
        }
    }

    public struct Next: Sendable, Equatable, Hashable {
        public let text: String
        /// Local time, or a day.
        public let at: String?
        public init(text: String, at: String?) {
            self.text = text
            self.at = at
        }
    }

    /// `motion:<id>`, or the page's address.
    public let id: String
    public let group: Group
    public let title: String
    /// Where it stands, short, such as "Final today".
    public let status: String?
    /// Kumo's line on it.
    public let line: String?
    public let began: String
    /// A goal's ringed end or a trip's last day.
    public let ends: String?
    /// Its moments, oldest first.
    public let marks: [Mark]
    public let steps: [Step]
    public let next: Next?
    /// Kumo is working on it right now.
    public let working: Bool
    public let motion: String?
    public let page: PageAddress?

    public init(
        id: String, group: Group, title: String, status: String? = nil, line: String? = nil,
        began: String, ends: String? = nil, marks: [Mark] = [], steps: [Step] = [],
        next: Next? = nil, working: Bool = false, motion: String? = nil, page: PageAddress? = nil
    ) {
        self.id = id
        self.group = group
        self.title = title
        self.status = status
        self.line = line
        self.began = began
        self.ends = ends
        self.marks = marks
        self.steps = steps
        self.next = next
        self.working = working
        self.motion = motion
        self.page = page
    }

    /// A thing in motion, as going on lists it: a matter, with Kumo's summary as its line.
    public init(_ motion: Wire.Motion) {
        self.init(
            id: "motion:\(motion.id)", group: .matters, title: motion.title,
            line: motion.summary.isEmpty ? nil : motion.summary,
            began: LifeCalendar.day(motion.startedAt), motion: motion.id)
    }
}

/// What Kumo knows about you, short, each part naming its page so a correction can go to the
/// right one.
public struct AboutYou: Sendable, Equatable {
    public struct Portrait: Sendable, Equatable {
        public let text: String
        public let address: PageAddress
    }

    public struct Helping: Sendable, Equatable {
        public let lines: [String]
        public let address: PageAddress
    }

    public struct Taste: Sendable, Equatable, Hashable {
        public let text: String
        public let address: PageAddress
    }

    public let portrait: Portrait?
    public let helping: Helping?
    public let tastes: [Taste]
    /// Newest first.
    public let learnt: [LearntLine]
    public let tracks: [Wire.Track]
    /// How many questions wait in Understanding you.
    public let toAsk: Int

    public init(_ wire: Wire.AboutYou) {
        portrait = wire.portrait.map { Portrait(text: $0.text, address: PageAddress($0.address)) }
        helping = wire.helping.map {
            Helping(lines: $0.lines, address: PageAddress($0.address))
        }
        tastes = wire.tastes.map { Taste(text: $0.text, address: PageAddress($0.address)) }
        learnt = wire.learnt.map(LearntLine.init).sorted { $0.at > $1.at }
        tracks = wire.tracks
        toAsk = wire.toAsk
    }
}

/// What a search of your life found: Kumo's answer, then the days, places, people, what's going
/// on, pages Kumo made and messages.
public struct SearchAnswer: Sendable, Equatable {
    public let query: String
    /// Kumo's answer, in a line or two.
    public let answer: String?
    /// Best first, at most five.
    public let days: [SearchDay]
    public let places: [Place]
    public let people: [PersonSummary]
    public let goingOn: [GoingOnThread]
    public let made: [Wire.Made]
    public let messages: [SearchMessage]

    public init(
        query: String, answer: String? = nil, days: [SearchDay] = [], places: [Place] = [],
        people: [PersonSummary] = [], goingOn: [GoingOnThread] = [], made: [Wire.Made] = [],
        messages: [SearchMessage] = []
    ) {
        self.query = query
        self.answer = answer
        self.days = days
        self.places = places
        self.people = people
        self.goingOn = goingOn
        self.made = made
        self.messages = messages
    }

    /// What the server found. Its days come from the journal pages in what it found.
    public init(_ wire: Wire.LifeSearch) {
        self.init(
            query: wire.query, answer: wire.answer, days: SearchDay.days(in: wire.found),
            places: wire.places.map { Place($0) }, people: wire.people.map { PersonSummary($0) },
            goingOn: wire.goingOn.map(GoingOnThread.init), made: wire.made,
            messages: wire.messages.map(SearchMessage.init))
    }

    public var isEmpty: Bool {
        answer == nil && days.isEmpty && places.isEmpty && people.isEmpty && goingOn.isEmpty
            && made.isEmpty && messages.isEmpty
    }
}

/// A day a search found, to open in Days.
public struct SearchDay: Sendable, Equatable {
    public let day: String
    public let gist: String?
    public let journal: PageAddress?
    /// What it says that matched.
    public let excerpt: String
    public let thread: PlaceDay?

    public init(
        day: String, gist: String? = nil, journal: PageAddress? = nil, excerpt: String,
        thread: PlaceDay? = nil
    ) {
        self.day = day
        self.gist = gist
        self.journal = journal
        self.excerpt = excerpt
        self.thread = thread
    }

    /// The journal days in what a search found, in the order found. The server writes each page
    /// as its address in brackets, its title, then what matched:
    /// `[memory:journal/2026-11-27]\n2026-11-27\n\nDinner at Orrin's with Leo.`
    public static func days(in found: String) -> [SearchDay] {
        let prefix = "[memory:journal/"
        var days: [SearchDay] = []
        for part in found.components(separatedBy: "\n[") {
            let section = part.hasPrefix("[") ? part : "[" + part
            guard section.hasPrefix(prefix), let close = section.firstIndex(of: "]") else {
                continue
            }
            let address = String(section[section.index(after: section.startIndex)..<close])
            let day = String(address.dropFirst("memory:journal/".count))
            guard LifeCalendar.date(day) != nil else { continue }
            let lines = section[section.index(after: close)...]
                .split(separator: "\n", omittingEmptySubsequences: true).dropFirst()
            let excerpt = lines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            days.append(
                SearchDay(day: day, journal: PageAddress(address), excerpt: excerpt))
        }
        return days
    }
}

/// A message a search found, to open at its position.
public struct SearchMessage: Sendable, Equatable, Hashable {
    public let message: String
    /// Absent in the main chat.
    public let thread: String?
    public let position: Int
    public let at: Date
    /// You sent it; otherwise it's Kumo's.
    public let yours: Bool
    public let excerpt: String

    public init(
        message: String, thread: String?, position: Int, at: Date, yours: Bool, excerpt: String
    ) {
        self.message = message
        self.thread = thread
        self.position = position
        self.at = at
        self.yours = yours
        self.excerpt = excerpt
    }
}
