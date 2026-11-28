import Foundation
import Observation

// What Life tells about a stretch of days, what's going on and what a search found. These sit
// behind small adapters: today they're read from the journal, the chapters and what's in motion;
// the server's Life API takes their place as it lands, without the screens changing.

// MARK: - Days: Kumo's line, the journal's lines and the chapters

/// What Life tells about a range of days.
public struct RangeStory: Sendable, Equatable {
    /// Kumo's line for the range, when the server has one.
    public var line: String?
    /// Kumo's mood saying it, as the Desk names moods.
    public var mood: String?
    /// The journal's line for each day (`YYYY-MM-DD`) or, in a month or a year, for each week by
    /// its Monday.
    public var gists: [String: String]
    /// The chapters that touch the range, oldest first.
    public var chapters: [ChapterSpan]

    public init(
        line: String? = nil, mood: String? = nil, gists: [String: String] = [:],
        chapters: [ChapterSpan] = []
    ) {
        self.line = line
        self.mood = mood
        self.gists = gists
        self.chapters = chapters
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
            began: Self.day(chapter.began.rawValue), ended: chapter.ended.map { Self.day($0.rawValue) })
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

/// Tells a range of days.
public protocol LifeStories: Sendable {
    func story(of range: DayRange, today: String) async throws(RequestError) -> RangeStory
}

/// Days told from memory as it is: the journal's day lines and the chapters Kumo noticed. It has
/// no line of Kumo's for a range: that comes with the server's Days summaries.
public struct MemoryStories: LifeStories {
    let client: ItoClient

    public init(client: ItoClient) { self.client = client }

    public func story(of range: DayRange, today: String) async throws(RequestError) -> RangeStory {
        async let chapters = try? client.chapters()
        let journal = try await client.pages(on: "journal").pages
        var gists: [String: String] = [:]
        for page in journal {
            guard let day = Self.journalDay(page.address), day >= range.from, day <= range.to,
                let gist = page.gist
            else { continue }
            gists[day] = gist
        }
        let spans = (await chapters)?.chapters.map(ChapterSpan.init) ?? []
        return RangeStory(
            gists: gists,
            chapters: spans.filter { $0.touches(range, today: today) }.sorted { $0.began < $1.began })
    }

    /// The day a journal page is for, from its address: `memory:journal/2026-11-24`.
    public static func journalDay(_ address: PageAddress) -> String? {
        let raw = address.rawValue
        guard raw.hasPrefix("memory:journal/") else { return nil }
        let day = String(raw.dropFirst("memory:journal/".count))
        return LifeCalendar.date(day) == nil ? nil : day
    }
}

// MARK: - Search

/// What a search of your life found: Kumo's answer first, then the day, the place and the people.
public struct LifeFound: Sendable, Equatable {
    public struct FoundDay: Sendable, Equatable {
        public var day: String
        /// The stretch the answer is about, in hours since midnight, for the day's strip.
        public var from: Double?
        public var to: Double?
        /// The journal's line for the day.
        public var gist: String?

        public init(day: String, from: Double? = nil, to: Double? = nil, gist: String? = nil) {
            self.day = day
            self.from = from
            self.to = to
            self.gist = gist
        }
    }

    public var line: String?
    public var mood: String?
    public var day: FoundDay?
    /// Other times it happened, in a line.
    public var others: String?
    public var place: Place?
    public var people: [PersonSummary]
    public var pages: [PageSummary]

    public init(
        line: String? = nil, mood: String? = nil, day: FoundDay? = nil, others: String? = nil,
        place: Place? = nil, people: [PersonSummary] = [], pages: [PageSummary] = []
    ) {
        self.line = line
        self.mood = mood
        self.day = day
        self.others = others
        self.place = place
        self.people = people
        self.pages = pages
    }

    public var isEmpty: Bool {
        line == nil && day == nil && place == nil && people.isEmpty && pages.isEmpty
    }
}

/// Searches your life, and asks Kumo.
public protocol LifeSearching: Sendable {
    func search(_ text: String) async throws(RequestError) -> LifeFound
}

/// The search at the top of Life: what you typed and what it found. With no source, search waits
/// for the server's search and says so, rather than guessing on the phone.
@MainActor
@Observable
public final class LifeSearch {
    public enum State: Equatable, Sendable {
        case idle
        case searching
        case found(LifeFound)
        case failed(RequestError)
        /// The server can't search yet.
        case unavailable
    }

    public private(set) var state = State.idle
    @ObservationIgnored public var source: (any LifeSearching)?
    @ObservationIgnored private var asked = 0

    public init(source: (any LifeSearching)? = nil) {
        self.source = source
    }

    public func search(_ text: String) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return clear() }
        guard let source else { return state = .unavailable }
        asked += 1
        let mine = asked
        state = .searching
        do {
            let found = try await source.search(query)
            if mine == asked { state = .found(found) }
        } catch {
            guard mine == asked else { return }
            // A server without search answers 404: it's waiting for an update, not broken.
            state = error.status == 404 ? .unavailable : .failed(error)
        }
    }

    public func clear() {
        asked += 1
        state = .idle
    }
}

// MARK: - Going on

/// Something going on, as a thread beside time: a matter, a project or a goal.
public struct GoingOnThread: Sendable, Equatable, Identifiable {
    public enum Group: String, Sendable, CaseIterable {
        case matters, projects, goals

        public var title: String {
            switch self {
            case .matters: "Matters"
            case .projects: "Projects"
            case .goals: "Goals"
            }
        }
    }

    public enum Source: Sendable, Equatable, Hashable {
        case motion(MotionID, MotionKind)
        case page(PageAddress, shelf: String)
    }

    public let id: String
    public let group: Group
    public let source: Source
    public let title: String
    /// On the right of its title, short.
    public let status: String?
    /// Under its thread, in a line.
    public let line: String?
    public let began: String
    /// A goal's or a project's end, when it has one.
    public let ends: String?
    /// Moments on it, as days.
    public let knots: [String]
    /// Kumo is on it now.
    public let kumo: Bool
}

/// Joins what's in motion with the projects and goals in memory, until the server joins them.
public enum GoingOnReading {
    public static func group(of kind: MotionKind) -> GoingOnThread.Group {
        switch kind {
        case .project, .trip: .projects
        case .training, .pursuit, .learning, .body: .goals
        default: .matters
        }
    }

    public static func threads(
        motions: [Motion], projects: [PageSummary], goals: [PageSummary], today: String
    ) -> [GoingOnThread] {
        let going = motions.filter { $0.status != .done && $0.mergedInto == nil }
        let titles = Set(going.map { $0.title.lowercased() })
        var threads = going.sorted { $0.position < $1.position }.map { motion in
            let began = LifeCalendar.day(motion.startedAt.date)
            let changed = LifeCalendar.day(motion.changedAt.date)
            return GoingOnThread(
                id: "motion:\(motion.id.rawValue)", group: group(of: motion.kind),
                source: .motion(motion.id, motion.kind), title: motion.title,
                status: changedWords(changed, today: today), line: firstSentence(motion.summary),
                began: began, ends: nil, knots: Array(Set([began, changed])).sorted(),
                kumo: motion.pinned)
        }
        for (shelf, pages) in [("projects", projects), ("goals", goals)] {
            for page in pages where !titles.contains(page.title.lowercased()) {
                let changed = page.changedAt.map { LifeCalendar.day($0.date) } ?? today
                threads.append(
                    GoingOnThread(
                        id: page.address.rawValue, group: shelf == "goals" ? .goals : .projects,
                        source: .page(page.address, shelf: shelf), title: page.title,
                        status: changedWords(changed, today: today), line: page.gist,
                        began: changed, ends: nil, knots: [changed], kumo: false))
            }
        }
        return threads
    }

    /// When it last moved: "Today", "Tue", "12 Nov".
    static func changedWords(_ day: String, today: String) -> String {
        let ago = LifeCalendar.distance(from: day, to: today)
        return ago <= 0
            ? "Today" : ago < 7 ? LifeCalendar.format(day, "EEE") : LifeCalendar.format(day, "d MMM")
    }

    static func firstSentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let end = trimmed.firstIndex(where: { ".!?".contains($0) }) else { return trimmed }
        return String(trimmed[...end])
    }
}
