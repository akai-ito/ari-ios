import Foundation

// Life's own answers: a search of your life with Kumo's answer first, a range of days told,
// what's going on as one list, and what Kumo knows about you.

/// The answer to `GET /v0/life/search`: Kumo's answer, then grouped hits.
public struct SearchAnswer: Sendable, Equatable, Decodable {
    public let query: String
    /// Kumo's answer, in a line or two.
    public let answer: String?
    /// Best first, at most five.
    public let days: [SearchDay]
    public let places: [Place]
    public let people: [PersonSummary]
    public let goingOn: [GoingOnThread]
    public let made: [Made]
    public let messages: [SearchMessage]

    public var isEmpty: Bool {
        answer == nil && days.isEmpty && places.isEmpty && people.isEmpty && goingOn.isEmpty
            && made.isEmpty && messages.isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case query, answer, days, places, people, made, messages
        case goingOn = "going_on"
    }
}

/// A day a search found, to open in Days.
public struct SearchDay: Sendable, Equatable, Decodable {
    public let day: String
    public let gist: String?
    public let journal: PageAddress?
    /// What it says that matched.
    public let excerpt: String
    public let thread: PlaceDay?
}

/// A message a search found, to open at its position.
public struct SearchMessage: Sendable, Equatable, Hashable, Decodable {
    public let message: MessageID
    /// Absent in the main chat.
    public let thread: ThreadID?
    public let position: Int
    public let at: Timestamp
    /// You sent it; otherwise it's Kumo's.
    public let yours: Bool
    public let excerpt: String
}

/// The answer to `GET /v0/life/days`: every day of a range up to today, newest first, its weeks,
/// the chapters it overlaps, its trips and Kumo's line for it.
public struct LifeDays: Sendable, Equatable, Decodable {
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

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = try c.decode(String.self, forKey: .from)
        to = try c.decode(String.self, forKey: .to)
        line = try c.decodeIfPresent(String.self, forKey: .line)
        days = try c.decode([LifeDay].self, forKey: .days)
        weeks = try c.decodeIfPresent([LifeWeek].self, forKey: .weeks) ?? []
        chapters = try c.decode([Chapter].self, forKey: .chapters)
        trips = try c.decode([AwayTrip].self, forKey: .trips)
    }

    public subscript(day: String) -> LifeDay? { days.first { $0.day == day } }

    /// The chapters as spans.
    public var spans: [ChapterSpan] { chapters.map(ChapterSpan.init) }

    enum CodingKeys: String, CodingKey { case from, to, line, days, weeks, chapters, trips }
}

public struct LifeDay: Sendable, Equatable, Decodable {
    public let day: String
    /// The journal's line for it, once the dream has written the day.
    public let gist: String?
    public let journal: PageAddress?
    /// How many notes Kumo keeps about it, while it keeps them.
    public let notes: Int?
    /// For a range of up to 31 days, its thread of places, when it has stops.
    public let thread: PlaceDay?
}

public struct LifeWeek: Sendable, Equatable, Hashable, Decodable {
    public let from: String
    public let to: String
    /// Kumo's line for the week.
    public let line: String?
}

/// The answer to `GET /v0/life/going-on`.
public struct GoingOn: Sendable, Equatable, Decodable {
    public let threads: [GoingOnThread]
}

/// Something going on, as a thread beside time: a matter, a project or a goal.
public struct GoingOnThread: Sendable, Equatable, Hashable, Identifiable, Decodable {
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

    public struct Mark: Sendable, Equatable, Hashable, Decodable {
        public let at: Timestamp
        public let note: String?
    }

    public struct Step: Sendable, Equatable, Hashable, Decodable {
        public let title: String
        /// `done`, `doing` or `planned`.
        public let status: String

        public var isDone: Bool { status == "done" }
    }

    public struct Next: Sendable, Equatable, Hashable, Decodable {
        public let text: String
        /// Local time, or a day.
        public let at: String?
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
    public let motion: MotionID?
    public let kind: MotionKind?
    public let salience: String?
    public let page: PageAddress?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        group = try c.decode(Group.self, forKey: .group)
        title = try c.decode(String.self, forKey: .title)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        line = try c.decodeIfPresent(String.self, forKey: .line)
        began = try c.decode(String.self, forKey: .began)
        ends = try c.decodeIfPresent(String.self, forKey: .ends)
        marks = try c.decode([Mark].self, forKey: .marks)
        steps = try c.decodeIfPresent([Step].self, forKey: .steps) ?? []
        next = try c.decodeIfPresent(Next.self, forKey: .next)
        working = try c.decode(Bool.self, forKey: .working)
        motion = try c.decodeIfPresent(MotionID.self, forKey: .motion)
        kind = try c.decodeIfPresent(MotionKind.self, forKey: .kind)
        salience = try c.decodeIfPresent(String.self, forKey: .salience)
        page = try c.decodeIfPresent(PageAddress.self, forKey: .page)
    }

    enum CodingKeys: String, CodingKey {
        case id, group, title, status, line, began, ends, marks, steps, next, working, motion
        case kind, salience, page
    }
}

/// The answer to `GET /v0/life/about-you`: what Kumo knows about you, short, each part naming its
/// page so a correction can go to the right one.
public struct AboutYou: Sendable, Equatable, Decodable {
    public struct Portrait: Sendable, Equatable, Decodable {
        public let text: String
        public let address: PageAddress
    }

    public struct Helping: Sendable, Equatable, Decodable {
        public let lines: [String]
        public let address: PageAddress
    }

    public struct Taste: Sendable, Equatable, Hashable, Decodable {
        public let text: String
        public let address: PageAddress
    }

    public let portrait: Portrait?
    public let helping: Helping?
    public let tastes: [Taste]
    /// Newest first.
    public let learnt: [LearntLine]
    public let tracks: [Track]
    /// How many questions wait in Understanding you.
    public let toAsk: Int

    enum CodingKeys: String, CodingKey {
        case portrait, helping, tastes, learnt, tracks
        case toAsk = "to_ask"
    }
}
