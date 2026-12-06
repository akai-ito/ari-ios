import Foundation
import Observation

/// Understanding you, for Getting to know you: Kumo's tracks, the questions it would like you to
/// explain, and what you answered lately. What's kept is the store's; this adds an answer as its
/// card shows it at once, and the answers that didn't reach the server.
@MainActor
@Observable
public final class UnderstandingYou {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(String)
    }

    /// An answer you just gave, as its card shows it at once: what you said. The card confirms,
    /// then moves on after a beat, while the answer goes to the server.
    public struct Confirming: Sendable, Equatable {
        /// The question as it was, so its card stays in its place while it confirms.
        public let question: Wire.Question
        /// What you said, in a few words: "Orrin's", "Not sure".
        public let words: String
        /// Where it was among the open questions.
        let index: Int
    }

    public private(set) var load = Load.loading
    /// Answers given here whose cards are confirming them.
    public private(set) var confirming: [String: Confirming] = [:]
    /// Answers that didn't reach the server, with why: their questions are back, asking again.
    public private(set) var unsent: [String: String] = [:]
    /// Answered here and moved on, while the server hasn't said so yet.
    private var leaving: Set<String> = []
    /// How long a card shows its confirmation before it moves on.
    @ObservationIgnored public var beat: Duration = .milliseconds(1100)
    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
        if store.hasRead(.question) { load = .loaded }
    }

    /// Kumo's tracks, in the order it opened them.
    public var tracks: [Wire.Track] {
        store.tracks.values.sorted { ($0.since, $0.id) < ($1.since, $1.id) }
    }

    /// The open questions as the server has them: those you haven't set aside first, then oldest
    /// first.
    public var open: [Wire.Question] {
        store.questions.values.filter { $0.state == .open }
            .sorted {
                ($0.laterAt != nil ? 1 : 0, $0.askedAt) < ($1.laterAt != nil ? 1 : 0, $1.askedAt)
            }
    }

    /// The questions to ask, in order: the open ones, with those you just answered still in their
    /// place while their cards confirm, and none you've answered since.
    public var asked: [Wire.Question] {
        var list = open.filter { !leaving.contains($0.id) }
        let held = confirming.values
            .filter { held in !list.contains { $0.id == held.question.id } }
            .sorted { $0.index < $1.index }
        for item in held { list.insert(item.question, at: min(item.index, list.count)) }
        return list
    }

    /// How many questions wait on you: open, and not just answered.
    public var waiting: Int {
        asked.filter { $0.state == .open && confirming[$0.id] == nil }.count
    }

    /// The open questions to show: at most `limit`, those you haven't set aside first.
    public func shown(limit: Int = 3) -> [Wire.Question] {
        Array(asked.filter { $0.state == .open }.prefix(limit))
    }

    /// Questions answered or settled lately, newest first.
    public var settled: [Wire.Question] {
        Array(
            store.questions.values.filter { $0.state != .open }
                .sorted { $0.changedAt > $1.changedAt }.prefix(30))
    }

    /// Asks again, such as when Getting to know you opens.
    public func refresh() async {
        do throws(ItoProblem) {
            store.take(try await ito.readUnderstanding())
            load = .loaded
            leaving = leaving.filter { id in store.questions[id]?.state == .open }
        } catch {
            if load != .loaded { load = .failed(error.title) }
        }
    }

    /// Answers at once on screen: the card confirms with your words and moves on after a beat,
    /// while the answer goes to the server. If it doesn't get there, the question asks again, with
    /// why.
    public func send(_ question: String, _ reply: Wire.QuestionAnswer, saying words: String? = nil)
    {
        Task { try? await answer(question, reply, saying: words) }
    }

    /// Answers a question: taps, your words, or none fit or not sure. It moves on at once; Kumo
    /// files what it learned in the background.
    @discardableResult
    public func answer(
        _ question: String, _ reply: Wire.QuestionAnswer, saying words: String? = nil
    )
        async throws(ItoProblem) -> Wire.Question
    {
        let beat = confirm(question, words ?? Self.words(reply))
        do throws(ItoProblem) {
            let answered = try await ito.answerQuestion(reply, question: question)
            store.take(question: answered)
            return answered
        } catch {
            beat.cancel()
            askAgain(question, because: error.title)
            throw error
        }
    }

    /// Moves a question on at once for something done elsewhere: its card confirms with `words`
    /// and leaves after the beat while `work` runs; if `work` fails, the question asks again.
    public func handled(
        _ question: String, saying words: String,
        by work: @escaping @MainActor () async throws(ItoProblem) -> Void
    ) {
        let beat = confirm(question, words)
        Task {
            do throws(ItoProblem) {
                try await work()
            } catch {
                beat.cancel()
                askAgain(question, because: error.title)
                return
            }
            await refresh()
        }
    }

    /// "Not now", at once on screen: the card steps aside while the server hears it.
    public func setAside(_ question: String) {
        leaving.insert(question)
        Task {
            do throws(ItoProblem) {
                store.take(question: try await ito.notNow(question: question))
            } catch {
                askAgain(question, because: error.title)
                return
            }
            leaving.remove(question)
        }
    }

    /// Confirms an answer on its card at once, and moves it on after the beat.
    private func confirm(_ question: String, _ words: String) -> Task<Void, Never> {
        unsent[question] = nil
        if confirming[question] == nil, let index = open.firstIndex(where: { $0.id == question }) {
            confirming[question] = Confirming(question: open[index], words: words, index: index)
        }
        return Task { [beat] in
            try? await Task.sleep(for: beat)
            guard !Task.isCancelled else { return }
            self.moveOn(question)
        }
    }

    /// The card's beat is over: it leaves, and stays gone while the server catches up.
    private func moveOn(_ question: String) {
        guard confirming.removeValue(forKey: question) != nil else { return }
        if store.questions[question]?.state == .open { leaving.insert(question) }
    }

    /// The answer didn't reach the server: the question comes back, saying why.
    private func askAgain(_ question: String, because why: String) {
        confirming[question] = nil
        leaving.remove(question)
        unsent[question] = why
    }

    /// What a reply said, in a few words for its card.
    static func words(_ reply: Wire.QuestionAnswer) -> String {
        var parts = reply.picked ?? []
        if let text = reply.text, !text.isEmpty { parts.append("“\(text)”") }
        if reply.noneFit { parts.append("None fit") }
        if reply.notSure { parts.append("Not sure") }
        return parts.joined(separator: ", ")
    }
}
