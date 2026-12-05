import Foundation
import Observation

// What Life tells: a range of days with Kumo's line, the journal's lines, weeks and chapters;
// what's going on as one list; what Kumo knows about you; and the search at the top.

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

/// Life's own answers from the server, kept as they were last read: a range of days told, what's
/// going on, and what Kumo knows about you. A refresh that fails keeps what was shown.
@MainActor
@Observable
public final class LifeSummaries {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(RequestError)
    }

    public private(set) var days: [DayRange: LifeDays] = [:]
    public private(set) var goingOn: [GoingOnThread]?
    public private(set) var goingOnLoad = Load.loading
    public private(set) var aboutYou: AboutYou?

    @ObservationIgnored private let client: ItoClient

    public init(client: ItoClient) {
        self.client = client
    }

    /// Shows what was kept on the device last time, read away from the main thread, unless the
    /// server has answered since.
    public func restore() async {
        let goingOn: GoingOn? = await client.kept("/v0/life/going-on")
        let aboutYou: AboutYou? = await client.kept("/v0/life/about-you")
        if let goingOn, goingOnLoad != .loaded {
            self.goingOn = goingOn.threads
            goingOnLoad = .loaded
        }
        if self.aboutYou == nil { self.aboutYou = aboutYou }
    }

    /// A range of days told: every day with its journal line, the weeks, the chapters, the trips
    /// and Kumo's line.
    public func refresh(_ range: DayRange) async {
        if days[range] == nil {
            let kept = await client.keptLifeDays(from: range.from, to: range.to)
            if days[range] == nil { days[range] = kept }
        }
        if let told = try? await client.lifeDays(from: range.from, to: range.to) {
            days[range] = told
        }
    }

    public func refreshGoingOn() async {
        do {
            goingOn = try await client.goingOn().threads
            goingOnLoad = .loaded
        } catch {
            if goingOnLoad != .loaded { goingOnLoad = .failed(error) }
        }
    }

    public func refreshAboutYou() async {
        if let about = try? await client.aboutYou() { aboutYou = about }
    }
}

/// Searches your life, and asks Kumo.
public protocol LifeSearching: Sendable {
    func search(_ text: String) async throws(RequestError) -> SearchAnswer
}

/// Searching on your server: `GET /v0/life/search`.
public struct ServerSearch: LifeSearching {
    let client: ItoClient

    public init(client: ItoClient) { self.client = client }

    public func search(_ text: String) async throws(RequestError) -> SearchAnswer {
        try await client.lifeSearch(text)
    }
}

/// The search at the top of Life: what it found for what you typed.
@MainActor
@Observable
public final class LifeSearch {
    public enum State: Equatable, Sendable {
        case idle
        case searching
        case found(SearchAnswer)
        case failed(RequestError)
        /// The server can't search: it's older than this app.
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
        guard let source else {
            state = .unavailable
            return
        }
        asked += 1
        let mine = asked
        state = .searching
        do {
            let found = try await source.search(query)
            if mine == asked { state = .found(found) }
        } catch {
            guard mine == asked else { return }
            // A server without search answers 404: it needs an update, it isn't broken.
            state = error.status == 404 ? .unavailable : .failed(error)
        }
    }

    public func clear() {
        asked += 1
        state = .idle
    }
}
