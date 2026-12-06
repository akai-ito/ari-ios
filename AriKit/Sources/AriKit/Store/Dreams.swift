import Foundation
import Observation

/// Kumo's dream, for the moon and sun on the Desk and the page they open: one under way, and the
/// latest record, with each line's change to take back. What's kept is the store's; this adds
/// what's on its way (Dream now, a line taken back) and the entries behind the lines, once read.
@MainActor
@Observable
public final class Dreams {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var load = Load.loading
    /// The entries in Kumo's work behind the dreams' lines, once read, for a line's why.
    public private(set) var entries: [String: Wire.DoneEntry] = [:]
    /// Dream now, on its way to the server.
    public private(set) var asking = false
    /// Lines whose change you took back, until the record says so too.
    private var undone: Set<String> = []

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
        if store.hasRead(.dream) || !store.dreams.isEmpty { load = .loaded }
    }

    /// Where the dreams stand, from the store.
    public var state: DreamState {
        DreamState(dreams: store.dreams.values, time: store.settings?.dreamAt ?? "04:00")
    }

    /// The latest dream, once there's been one.
    public var latest: Wire.Dream? { state.latest }
    /// A dream under way, while there is one.
    public var dreaming: Wire.Dream? { state.dreaming }

    /// Asks for the dream again, such as when the Desk opens.
    public func refresh() async {
        do throws(ItoProblem) {
            store.take(try await ito.readDream())
            load = .loaded
        } catch {
            if load != .loaded { load = .failed(error.title) }
        }
    }

    /// Kumo dreams now. It shows as under way at once; the stream brings each step and the record.
    public func dreamNow() async throws(ItoProblem) {
        asking = true
        defer { asking = false }
        store.take(dream: try await ito.dreamNow())
    }

    /// When Kumo dreams each night, such as `04:00`.
    public func setTime(_ time: String) async throws(ItoProblem) {
        guard var settings = store.settings else { return }
        settings.dreamAt = time
        let kept = try await ito.putSettings(settings)
        store.take(Wire.SettingsRead(settings: kept, cursor: store.cursor))
    }

    /// You've seen a dream's record: the moon becomes the sun at once.
    public func see(_ dream: String) async {
        guard let seen = try? await ito.seeDream(dream: dream) else { return }
        store.take(dream: seen)
    }

    /// Whether a line's change was taken back, by the record or just now.
    public func isUndone(_ line: Wire.DreamLine) -> Bool {
        line.undone || line.done.map(undone.contains) == true
    }

    /// Takes back a line's change.
    public func undo(_ line: Wire.DreamLine) async throws(ItoProblem) -> Wire.DoneEntry? {
        guard let done = line.done else { return nil }
        let entry = try await ito.undoDone(entry: done)
        undone.insert(done)
        entries[done] = entry
        store.take(done: entry)
        return entry
    }

    /// "That was wrong" on a line's change, with your words or none.
    public func correct(_ line: Wire.DreamLine, text: String?) async throws(ItoProblem)
        -> Wire.DoneEntry?
    {
        guard let done = line.done else { return nil }
        let words = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = try await ito.markWrong(
            Wire.Wrong(text: words?.isEmpty == false ? words : nil), entry: done)
        entries[done] = entry
        store.take(done: entry)
        return entry
    }

    /// The entry in Kumo's work behind a line, for its why and whether it's been called wrong.
    /// `nil` for a line that changed nothing.
    public func entry(for line: Wire.DreamLine) async -> Wire.DoneEntry? {
        guard let done = line.done else { return nil }
        if let known = entries[done] ?? store.done[done] { return known }
        guard let dream = state.latest,
            let day = try? await ito.readDone(day: dream.day.rawValue)
        else { return nil }
        for entry in day.entries { entries[entry.id] = entry }
        return entries[done]
    }
}

extension Wire.Dream {
    /// Its lines in the record's groups, in the record's order, leaving out groups with none.
    public var groups: [(group: Wire.LineGroup, lines: [Wire.DreamLine])] {
        Wire.LineGroup.allCases.compactMap { group in
            let lines = lines.filter {
                (Wire.LineGroup.allCases.contains($0.group) ? $0.group : .noticed) == group
            }
            return lines.isEmpty ? nil : (group, lines)
        }
    }
}
