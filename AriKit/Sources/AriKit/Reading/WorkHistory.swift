import Foundation

/// Kumo's work for a day, for "47 in: 3 need you, 6 handled, 38 cleared", and the areas it's
/// learning. What needs you is the Desk's `waiting`.
public struct KumoWork: Sendable, Equatable {
    /// The local day, such as `2026-11-05`.
    public let day: String
    /// What Kumo did without you that day, newest first.
    public let handled: [Wire.DoneEntry]
    /// What Kumo read and quietly left alone that day, newest first.
    public let cleared: [Wire.DoneEntry]
    /// Every area Kumo is learning, in the order it opened them, now.
    public let tracks: [Wire.Track]

    public init(
        day: String, handled: [Wire.DoneEntry] = [], cleared: [Wire.DoneEntry] = [],
        tracks: [Wire.Track] = []
    ) {
        self.day = day
        self.handled = handled
        self.cleared = cleared
        self.tracks = tracks
    }

    /// A day as the server reads it: what notified you is handled, what stayed quiet is cleared.
    public init(_ read: Wire.DoneDay, tracks: [Wire.Track]) {
        let newestFirst = read.entries.sorted { $0.at > $1.at }
        self.init(
            day: read.day.rawValue, handled: newestFirst.filter { !$0.quiet },
            cleared: newestFirst.filter(\.quiet), tracks: tracks)
    }

    /// The day's work with one entry as it is now, wherever it sits.
    public func replacing(_ entry: Wire.DoneEntry) -> KumoWork {
        let swap = { (entries: [Wire.DoneEntry]) in entries.map { $0.id == entry.id ? entry : $0 } }
        return KumoWork(day: day, handled: swap(handled), cleared: swap(cleared), tracks: tracks)
    }

    var isEmpty: Bool { handled.isEmpty && cleared.isEmpty }
}

/// Kumo's work before today, a day at a time, for Kumo's work as it scrolls back. Each step reads
/// the days before the last one shown until one has anything on it, so every day shows complete;
/// a long quiet stretch ends the history rather than asking forever.
public struct WorkHistory: Sendable, Equatable {
    /// The earlier days read so far, newest first, each with something on it.
    public private(set) var days: [KumoWork] = []
    /// Whether there's nothing earlier to read.
    public private(set) var isFinished = false

    /// How many quiet days in a row end the history.
    static let quietest = 30

    public init(days: [KumoWork] = [], isFinished: Bool = false) {
        self.days = days
        self.isFinished = isFinished
    }

    /// Reads the next earlier day with any work on it, after `today` and the days already read, or
    /// finds there's none.
    @MainActor
    public mutating func readNext(
        after today: KumoWork, calendar: Calendar = .current,
        work: @MainActor (_ day: String) async throws(ItoProblem) -> KumoWork
    ) async throws(ItoProblem) {
        guard !isFinished else { return }
        var day = days.last?.day ?? today.day
        for _ in 0..<Self.quietest {
            day = Self.day(before: day, calendar: calendar)
            let read = try await work(day)
            if !read.isEmpty {
                days.append(read)
                return
            }
        }
        isFinished = true
    }

    /// The history with one entry as it is now, such as after an Undo or a "That was wrong".
    public func replacing(_ entry: Wire.DoneEntry) -> WorkHistory {
        var history = self
        history.days = days.map { $0.replacing(entry) }
        return history
    }

    /// The local day a moment falls on, such as `2026-11-05`.
    public static func day(of date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 1, parts.day ?? 1)
    }

    /// The local day before another.
    static func day(before day: String, calendar: Calendar) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        let date =
            parts.count == 3
            ? calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
            : nil
        let start = date ?? calendar.startOfDay(for: .now)
        return Self.day(
            of: calendar.date(byAdding: .day, value: -1, to: start) ?? start, calendar: calendar)
    }
}
