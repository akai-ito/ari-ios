import Foundation
import Observation

/// Things in motion and pages Kumo made, as their pages draw them: each one's content read for its
/// kind, your taps on it, and which pinned lines you put away. The store keeps what the server
/// sent, offline too; this reads that into each kind's shape once, off the main thread, and fetches
/// a page again when the thing changes. The pinned line, In motion and the pages share one.
@MainActor
@Observable
public final class MotionPages {
    /// Each thing in motion's page, by id, once read.
    public private(set) var details: [String: MotionDetail] = [:]
    /// Each page Kumo made, by id, once read.
    public private(set) var made: [String: MadeDetail] = [:]
    /// Things and pages the server no longer has: a line or a card still names them, but they've
    /// been forgotten since.
    public private(set) var gone: Set<String> = []
    /// Things whose pinned line you swiped away, at the version you did. One comes back when Kumo
    /// changes it again.
    public private(set) var dismissed: [String: Int]

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let defaults: UserDefaults
    /// What each page was read from, so it's read again only once the store's copy has moved.
    @ObservationIgnored private var readFrom: [String: Wire.MotionDetail] = [:]
    @ObservationIgnored private var madeFrom: [String: Wire.MadeDetail] = [:]
    /// Fetches on their way, so two views opening the same thing share one request.
    @ObservationIgnored private var fetches: [String: Task<ItoProblem?, Never>] = [:]

    private static let dismissedKey = "motion.dismissed"

    public init(ito: Ito, store: Store, defaults: UserDefaults = .standard) {
        self.ito = ito
        self.store = store
        self.defaults = defaults
        dismissed = defaults.dictionary(forKey: Self.dismissedKey) as? [String: Int] ?? [:]
    }

    // MARK: - Things in motion

    /// The pinned line: the most recently changed thing that's pinned, going on and not swiped
    /// away, and how many more are pinned besides.
    public var pinned: (motion: Wire.Motion, more: Int)? {
        let shown = store.motions.values.filter { motion in
            motion.status != .done && motion.pinned
                && (dismissed[motion.id].map { $0 < motion.version } ?? true)
        }
        guard let first = shown.max(by: { $0.changedAt < $1.changedAt }) else { return nil }
        return (first, shown.count - 1)
    }

    /// Shows a thing's page as the store kept it, then fetches it again. A thing the server no
    /// longer has goes into `gone`; any other problem is thrown, with the kept page still shown.
    public func open(_ id: String) async throws(ItoProblem) {
        await readKept(id)
        let key = "motion \(id)"
        let fetch = fetches[key] ?? Task { await self.fetch(id) }
        fetches[key] = fetch
        let problem = await fetch.value
        fetches[key] = nil
        if let problem { throw problem }
    }

    /// Reads the pages of things whose lines show what's in them, such as the pinned line and In
    /// motion's rows: each one only once it's older than the thing, one at a time.
    public func keepCurrent(_ ids: [String]) async {
        for id in ids {
            await readKept(id)
            guard let motion = store.motions[id] else { continue }
            if let kept = store.motionDetails[id], kept.motion.version >= motion.version,
                kept.motion.changedAt >= motion.changedAt
            {
                continue
            }
            try? await open(id)
        }
    }

    /// Ticks an item, or unticks it, at once on screen: `false` if the server didn't take it, and
    /// the tick goes back.
    public func tick(_ motion: String, list: String, item: String, done: Bool) async -> Bool {
        let before = details[motion]?.state
        details[motion]?.state[list, default: [:]][item] = MotionTick(done: done)
        do {
            _ = try await ito.tapMotion(
                Wire.Tap(list: list, item: item, done: done), motion: motion)
            return true
        } catch {
            if let before { details[motion]?.state = before }
            return false
        }
    }

    /// Your choice for one of a trip's places, at once on screen; `nil` takes it back. `false` if
    /// the server didn't take it, and the choice goes back. Kumo fits it in a few seconds later.
    public func choose(_ motion: String, place: String, status: PlaceStatus?) async -> Bool {
        let before = details[motion]?.state
        details[motion]?.state[TripReading.placesList, default: [:]][place] = status.map(
            MotionTick.init(status:))
        do {
            _ = try await ito.tapMotion(
                Wire.Tap(list: TripReading.placesList, item: place, status: status?.rawValue),
                motion: motion)
            return true
        } catch {
            if let before { details[motion]?.state = before }
            return false
        }
    }

    /// What changed in a version, from the thing's page; `nil` if it's older than the page keeps.
    public func change(_ motion: String, version: Int) -> MotionChange? {
        details[motion]?.changes.first { $0.version == version }
    }

    /// Swipes a thing's pinned line away until Kumo next changes it. It stays in In motion.
    public func dismiss(_ motion: Wire.Motion) {
        dismissed[motion.id] = motion.version
        defaults.set(dismissed, forKey: Self.dismissedKey)
    }

    private func fetch(_ id: String) async -> ItoProblem? {
        do {
            store.take(try await ito.readMotion(motion: id))
            gone.remove(id)
        } catch {
            guard error.status == 404 else { return error }
            gone.insert(id)
            details[id] = nil
            readFrom[id] = nil
            return nil
        }
        await readKept(id)
        return nil
    }

    /// Reads what the store keeps for a thing, unless it's what was read last. Your taps since
    /// stay until the store's copy moves.
    private func readKept(_ id: String) async {
        guard let wire = store.motionDetails[id], readFrom[id] != wire else { return }
        readFrom[id] = wire
        let detail = await MotionDetail.reading(wire)
        // A newer copy read meanwhile wins.
        guard readFrom[id] == wire else { return }
        details[id] = detail
    }

    // MARK: - Pages Kumo made

    /// Shows a page Kumo made as the store kept it, then fetches it again, as for a thing.
    public func openMade(_ id: String) async throws(ItoProblem) {
        await readKeptMade(id)
        let key = "made \(id)"
        let fetch = fetches[key] ?? Task { await self.fetchMade(id) }
        fetches[key] = fetch
        let problem = await fetch.value
        fetches[key] = nil
        if let problem { throw problem }
    }

    /// Ticks an item on a page, or unticks it, at once on screen: `false` if the server didn't
    /// take it, and the tick goes back.
    public func tick(made id: String, item: String, done: Bool, at now: Date = .now) async
        -> Bool
    {
        let before = made[id]?.state
        made[id]?.state.ticks[item] = done
        made[id]?.state.tickedAt[item] = done ? now : nil
        do {
            _ = try await ito.tickMade(Wire.MadeTick(item: item, done: done), made: id)
            return true
        } catch {
            if let before { made[id]?.state = before }
            return false
        }
    }

    private func fetchMade(_ id: String) async -> ItoProblem? {
        do {
            store.take(try await ito.readMade(made: id))
            gone.remove(id)
        } catch {
            guard error.status == 404 else { return error }
            gone.insert(id)
            made[id] = nil
            madeFrom[id] = nil
            return nil
        }
        await readKeptMade(id)
        return nil
    }

    private func readKeptMade(_ id: String) async {
        guard let wire = store.madeDetails[id], madeFrom[id] != wire else { return }
        madeFrom[id] = wire
        let detail = await MadeDetail.reading(wire)
        guard madeFrom[id] == wire else { return }
        made[id] = detail
    }
}
