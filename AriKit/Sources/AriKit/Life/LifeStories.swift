import Foundation
import Observation

/// Life's own answers from the server, as they were last read: a range of days told, what's going
/// on, and what Kumo knows about you. A refresh that fails keeps what was shown.
@MainActor
@Observable
public final class LifeSummaries {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(ItoProblem)
    }

    public private(set) var days: [DayRange: LifeDays] = [:]
    /// Projects and goals Kumo keeps as pages; what's in motion is the store's.
    public private(set) var goingOn: [GoingOnThread]?
    public private(set) var goingOnLoad = Load.loading
    public private(set) var aboutYou: AboutYou?

    @ObservationIgnored private let ito: Ito

    public init(ito: Ito) {
        self.ito = ito
    }

    /// A range of days told: every day with its journal line, the weeks, the chapters, the trips
    /// and Kumo's line.
    public func refresh(_ range: DayRange) async {
        let told = try? await ito.lifeDays(
            start: Day(rawValue: range.from), end: Day(rawValue: range.to))
        if let told { days[range] = LifeDays(told) }
    }

    public func refreshGoingOn() async {
        do throws(ItoProblem) {
            goingOn = try await ito.goingOn().threads.map(GoingOnThread.init)
            goingOnLoad = .loaded
        } catch {
            if goingOnLoad != .loaded { goingOnLoad = .failed(error) }
        }
    }

    public func refreshAboutYou() async {
        if let about = try? await ito.aboutYou() { aboutYou = AboutYou(about) }
    }
}

/// Searches your life, and asks Kumo.
public protocol LifeSearching: Sendable {
    func search(_ text: String) async throws(ItoProblem) -> SearchAnswer
}

/// Searching on your server: `GET /v1/life/search`.
public struct ServerSearch: LifeSearching {
    let ito: Ito

    public init(ito: Ito) { self.ito = ito }

    public func search(_ text: String) async throws(ItoProblem) -> SearchAnswer {
        SearchAnswer(try await ito.searchLife(query: text))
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
        case failed(ItoProblem)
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
        do throws(ItoProblem) {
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
