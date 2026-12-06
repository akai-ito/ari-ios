import AriKit
import Foundation

/// The Desk, as main's views read it, from the store's kinds; and what you do on it, through the
/// server, kept in the store as soon as the server answers so it shows before the stream says so.
extension Session {
    /// Kumo's line, the weather, its plans, what's coming up and what waits on you; `nil` until
    /// the server has said what's on the Desk.
    var desk: Desk? {
        guard store.hasRead(.card) else { return nil }
        return Desk(
            line: store.deskLine, ambient: ambient,
            plans: store.wakeUps.values.sorted { ($0.at, $0.id) < ($1.at, $1.id) },
            comingUp: store.comingUp, waiting: waitingCards, handled: store.handledToday)
    }

    /// The cards waiting on you, oldest first, each read once for each time it changed.
    var waitingCards: [DeskCard] {
        store.cards.values.sorted { ($0.at, $0.id) < ($1.at, $1.id) }.map(deskCard)
    }

    /// The weather where you roughly are.
    var ambient: Ambient? {
        store.ambient.map {
            Ambient(
                temperature: $0.temperature, condition: Weather(rawValue: $0.condition.rawValue),
                isDay: $0.isDay, sunset: $0.sunset, place: $0.place)
        }
    }

    /// What's wrong on the server right now, oldest first.
    var problems: [Wire.Issue] {
        store.issues.values.sorted { ($0.since, $0.id) < ($1.since, $1.id) }
    }

    // MARK: - Kumo's work

    /// Kumo's work for a day, today unless you name one.
    func work(day: String? = nil) async throws(ItoProblem) -> KumoWork {
        let read = try await sync.ito.readWork(day: day)
        if day == nil { for entry in read.handled + read.cleared { store.take(done: entry) } }
        return KumoWork(
            day: read.day.rawValue, handled: read.handled, cleared: read.cleared,
            tracks: read.tracks)
    }

    func undo(_ entry: String) async throws(ItoProblem) -> Wire.DoneEntry {
        let undone = try await sync.ito.undoDone(entry: entry)
        store.take(done: undone)
        return undone
    }

    /// That was wrong: what was, in your words, or nothing.
    func correct(_ entry: String, text: String?) async throws(ItoProblem) -> Wire.DoneEntry {
        let words = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let corrected = try await sync.ito.markWrong(
            Wire.Wrong(text: words?.isEmpty == false ? words : nil), entry: entry)
        store.take(done: corrected)
        return corrected
    }

    // MARK: - Cards

    /// Answers a card: it goes on working with your answer, or leaves the Desk.
    func answer(_ card: String, _ answer: Wire.CardAnswer) async throws(ItoProblem) {
        if let changed = try await sync.ito.answerCard(answer, card: card) {
            store.take(card: changed)
        } else {
            store.drop(card: card)
        }
    }

    // MARK: - Plans

    func refreshPlans() async throws(ItoProblem) {
        store.take(try await sync.ito.listWakeUps())
    }

    func cancel(_ plan: String) async throws(ItoProblem) {
        try await sync.ito.cancelWakeUp(wakeUp: plan)
        store.drop(wakeUp: plan)
    }

    /// Skips the next time a repeating plan comes round; a plan that doesn't repeat is gone.
    func skip(_ plan: String) async throws(ItoProblem) {
        let skipped = try await sync.ito.skipWakeUp(wakeUp: plan)
        if let next = skipped.wakeUp { store.take(wakeUp: next) } else { store.drop(wakeUp: plan) }
    }

    func change(_ plan: String, _ change: Wire.WakeUpEdit) async throws(ItoProblem) {
        store.take(wakeUp: try await sync.ito.changeWakeUp(change, wakeUp: plan))
    }

    // MARK: - Coming up

    /// Takes one of Kumo's blocks off your calendar.
    func remove(_ item: String) async throws(ItoProblem) {
        try await sync.ito.deleteEvent(uid: item)
        store.drop(item: item)
    }

    /// Moves one of Kumo's blocks to other times.
    func move(_ item: String, to times: (start: Date, end: Date)) async throws(ItoProblem) {
        store.take(
            item: try await sync.ito.changeEvent(
                Wire.EventEdit(start: times.start, end: times.end), uid: item))
    }

    /// Tells Kumo what you're really doing, in answer to its guess at your day.
    func answerGuess(_ item: String, _ answer: GuessAnswer) async throws(ItoProblem) {
        store.take(
            item: try await sync.ito.answerGuess(
                Wire.GuessAnswer(right: answer.right, activity: answer.activity, text: answer.text),
                uid: item))
    }
}

/// Your answer to one of Kumo's guesses: it was right, the activity it really was, or a few words
/// for something else, which become its title.
struct GuessAnswer: Sendable, Equatable, Encodable {
    let right: Bool?
    let activity: Wire.Activity?
    let text: String?

    /// The guess was right.
    static let right = GuessAnswer(right: true, activity: nil, text: nil)

    /// It was something else you do.
    init(activity: Wire.Activity) {
        self.init(right: nil, activity: activity, text: nil)
    }

    /// It was something else, in your words.
    init(text: String) {
        self.init(right: nil, activity: nil, text: text)
    }

    private init(right: Bool?, activity: Wire.Activity?, text: String?) {
        self.right = right
        self.activity = activity
        self.text = text
    }
}

extension Session {
    /// Saves a change to the settings, and keeps what the server kept.
    func saveSettings(_ change: (inout Wire.Settings) -> Void) async throws(ItoProblem) {
        guard var settings = store.settings else { return }
        change(&settings)
        let kept = try await sync.ito.putSettings(settings)
        store.take(Wire.SettingsRead(settings: kept, cursor: store.cursor))
    }

    /// Whether Kumo works outside its sandbox, and since when.
    var access: Wire.Access? { store.access }

    func refreshAccess() async throws(ItoProblem) {
        store.take(access: try await sync.ito.getAccess())
    }

    func giveFullAccess() async throws(ItoProblem) {
        store.take(access: try await sync.ito.putAccess(Wire.AccessEdit(mode: .full)))
    }

    func endFullAccess() async throws(ItoProblem) {
        store.take(access: try await sync.ito.putAccess(Wire.AccessEdit(mode: .sandboxed)))
    }
}
