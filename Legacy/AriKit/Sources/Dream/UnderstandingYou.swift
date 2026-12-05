import Foundation
import Observation

/// Understanding you, for Getting to know you: Kumo's tracks, the questions it would like you to
/// explain, and what you answered lately. The session hands it every event; `question.changed`
/// carries each question as it moves on, and a snapshot asks again. A refresh that fails keeps what
/// was shown.
@MainActor
@Observable
public final class UnderstandingYou {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(RequestError)
    }

    /// An answer you just gave, as its card shows it at once: what you said. The card confirms,
    /// then moves on after a beat, while the answer goes to the server.
    public struct Confirming: Sendable, Equatable {
        /// The question as it was, so its card stays in its place while it confirms.
        public let question: Question
        /// What you said, in a few words: "Orrin's", "Not sure", "Aloud".
        public let words: String
        /// Where it was among the open questions.
        let index: Int
    }

    /// As the server last said, with every question since.
    public private(set) var current: Understanding?
    public private(set) var load = Load.loading
    /// Answers given here whose cards are confirming them.
    public private(set) var confirming: [QuestionID: Confirming] = [:]
    /// Answers that didn't reach the server, with why: their questions are back, asking again.
    public private(set) var unsent: [QuestionID: RequestError] = [:]
    /// Answered here and moved on, while the server hasn't said so yet.
    private var leaving: Set<QuestionID> = []

    /// How long a card shows its confirmation before it moves on.
    @ObservationIgnored public var beat: Duration = .milliseconds(1100)
    @ObservationIgnored private let client: ItoClient

    public init(client: ItoClient) {
        self.client = client
    }

    /// The questions to ask, in order: the open ones, with those you just answered still in their
    /// place while their cards confirm, and none you've answered since.
    public var asked: [Question] {
        var list = (current?.questions ?? []).filter { !leaving.contains($0.id) }
        let held = confirming.values
            .filter { held in !list.contains { $0.id == held.question.id } }
            .sorted { $0.index < $1.index }
        for item in held { list.insert(item.question, at: min(item.index, list.count)) }
        return list
    }

    /// How many questions wait on you: open, and not just answered.
    public var waiting: Int {
        asked.filter { $0.isOpen && confirming[$0.id] == nil }.count
    }

    /// The open questions to show: at most `limit`, those you haven't set aside first.
    public func shown(limit: Int = 3) -> [Question] {
        Array(asked.filter(\.isOpen).prefix(limit))
    }

    /// Answers at once on screen: the card confirms with your words and moves on after a beat,
    /// while the answer goes to the server. If it doesn't get there, the question asks again, with
    /// why. `words` says what you picked when the reply alone can't, such as a contact's name.
    public func send(_ question: QuestionID, _ reply: QuestionReply, saying words: String? = nil) {
        Task { try? await answer(question, reply, saying: words) }
    }

    /// Questions answered or settled lately, newest first.
    public var settled: [Question] { current?.recent ?? [] }

    /// Asks again, such as when Getting to know you opens.
    public func refresh() async {
        do {
            let fresh = try await client.understanding()
            current = fresh
            load = .loaded
            // Answered here and now settled there: nothing left to hide.
            leaving = leaving.filter { id in fresh.questions.contains { $0.id == id } }
        } catch {
            if load != .loaded { load = .failed(error) }
        }
    }

    /// Answers a question: taps, your words or a recording, or none fit or not sure. It moves on at
    /// once; Kumo files what it learned in the background.
    @discardableResult
    public func answer(_ question: QuestionID, _ reply: QuestionReply, saying words: String? = nil)
        async throws(RequestError) -> Question
    {
        let beat = confirm(question, words ?? Self.words(reply))
        do {
            let answered = try await client.answer(question, reply)
            take(answered)
            return answered
        } catch {
            beat.cancel()
            askAgain(question, because: error)
            throw error
        }
    }

    /// Answers a question aloud: the recording goes up first, then the answer names it. The server
    /// hears it on its own GPU, and the answer's words follow in `question.changed`.
    @discardableResult
    public func answer(
        _ question: QuestionID, recording bytes: Data, mediaType: String = "audio/mp4",
        id: AttachmentID = AttachmentID(UUID().uuidString.lowercased())
    ) async throws(RequestError) -> Question {
        let beat = confirm(question, "Aloud")
        let uploaded: AttachmentResult
        do {
            uploaded = try await client.upload(
                id, name: "Your answer.m4a", mediaType: mediaType, bytes: bytes)
        } catch {
            beat.cancel()
            askAgain(question, because: error)
            throw error
        }
        return try await answer(
            question, QuestionReply(audio: uploaded.attachment.id), saying: "Aloud")
    }

    /// Confirms an answer on its card at once, and moves it on after the beat.
    private func confirm(_ question: QuestionID, _ words: String) -> Task<Void, Never> {
        unsent[question] = nil
        if confirming[question] == nil,
            let index = current?.questions.firstIndex(where: { $0.id == question }),
            let open = current?.questions[index]
        {
            confirming[question] = Confirming(question: open, words: words, index: index)
        }
        return Task { [beat] in
            try? await Task.sleep(for: beat)
            guard !Task.isCancelled else { return }
            self.moveOn(question)
        }
    }

    /// The card's beat is over: it leaves, and stays gone while the server catches up.
    private func moveOn(_ question: QuestionID) {
        guard confirming.removeValue(forKey: question) != nil else { return }
        if current?.questions.contains(where: { $0.id == question }) == true {
            leaving.insert(question)
        }
    }

    /// The answer didn't reach the server: the question comes back, saying why.
    private func askAgain(_ question: QuestionID, because error: RequestError) {
        confirming[question] = nil
        leaving.remove(question)
        unsent[question] = error
    }

    /// What a reply said, in a few words for its card.
    static func words(_ reply: QuestionReply) -> String {
        var parts = reply.picked
        if let text = reply.text, !text.isEmpty { parts.append("“\(text)”") }
        if reply.audio != nil { parts.append("Aloud") }
        if reply.noneFit { parts.append("None fit") }
        if reply.notSure { parts.append("Not sure") }
        if reply.notInContacts { parts.append("Not in your contacts") }
        return parts.joined(separator: ", ")
    }

    /// "Not now": it stays open, after the rest, with no reminder.
    @discardableResult
    public func notNow(_ question: QuestionID) async throws(RequestError) -> Question {
        let later = try await client.notNow(question)
        take(later)
        return later
    }

    /// Moves a question on at once for something done elsewhere, such as "Not a place": its card
    /// confirms with `words` and leaves after the beat while `work` runs; if `work` fails, the
    /// question asks again.
    public func handled(
        _ question: QuestionID, saying words: String,
        by work: @escaping @MainActor () async throws(RequestError) -> Void
    ) {
        let beat = confirm(question, words)
        Task {
            do throws(RequestError) {
                try await work()
            } catch {
                beat.cancel()
                askAgain(question, because: error)
                return
            }
            await refresh()
        }
    }

    /// "Not now", at once on screen: the card steps aside while the server hears it.
    public func setAside(_ question: QuestionID) {
        leaving.insert(question)
        Task {
            do throws(RequestError) {
                try await notNow(question)
            } catch {
                askAgain(question, because: error)
                return
            }
            leaving.remove(question)
        }
    }

    /// Follows the stream: a question added or moved on, on any device. A snapshot means asking
    /// again.
    public func apply(_ event: Event) {
        switch event.payload {
        case .snapshot:
            Task { await refresh() }
        case .questionChanged(let changed):
            take(changed.question)
        default:
            break
        }
    }

    /// A question as the server now has it, unless what's shown is newer.
    private func take(_ question: Question) {
        guard let current else { return }
        let known = (current.questions + current.recent).first { $0.id == question.id }
        if let known {
            if known.changedAt.date > question.changedAt.date { return }
            // Filed and answered at the same moment: an answer arriving after the filing keeps it.
            if known.changedAt == question.changedAt, known.filed != nil, question.filed == nil {
                return
            }
        }
        self.current = current.with(question)
        if !question.isOpen { leaving.remove(question.id) }
    }
}
