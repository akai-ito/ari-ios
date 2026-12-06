import Foundation
import Observation

/// A thread's conversation as the chat draws it, worked out from its ``ThreadLog``, what's still
/// sending, and what you asked for that the server hasn't answered yet (a Stop, a Try again, an
/// answer to Kumo's question). It's never kept: the store is what's kept, and this is read from it.
public struct Conversation: Sendable, Equatable {
    /// The side thread, or `nil` for the main chat.
    public var place: String?
    public var entries: [Entry] = []
    public var steps: [TrailStep] = []
    /// Where each of Kumo's questions sits: after the latest message of its turn.
    public var askPositions: [String: Int] = [:]
    public var asks: [Wire.Ask] = []
    /// The turn running now.
    public var turn: Turn?
    public var lastEndedTurn: EndedTurn?
    /// A Stop asked for and not yet heard back.
    public var pendingStop: String?
    public var retriedTurns: Set<String> = []
    public var settling: [String: Settling] = [:]
    /// The side thread this is, as the server describes it.
    public var thread: Wire.Thread?
    public var openThreads: [Wire.Thread] = []
    /// Every side thread the main chat knows, for their lines among its messages.
    public var threads: [Wire.Thread] = []
    /// The message a side thread started under, shown at its top.
    public var anchor: Wire.Message?
    public var hasEarlierMessages = false
    /// Moves with the log and with what's sending, for work derived from this to be redone only
    /// when it moved.
    public var revision = 0

    public init(place: String? = nil) {
        self.place = place
    }

    /// One of its entries, by id: looked for from the newest, where the reveal's are.
    public subscript(id: String) -> Entry? {
        entries.last { $0.id == id }
    }

    /// Kumo's question waiting on you, if any.
    public var waitingAsk: Wire.Ask? {
        asks.last { $0.state == .open && settling[$0.id] == nil }
    }

    public struct Entry: Sendable, Equatable, Identifiable {
        public let id: String
        public var role: Role
        public var kind: Kind?
        public var turn: String?
        public var text: String
        /// In UTF-16 units, as a reveal counts.
        public var length: Int
        public var at: Date?
        public var position: Int?
        public var endedAt: Date?
        public var outcome: Wire.Outcome?
        public var error: String?
        public var delivery: Delivery?
        public var answers: String?
        public var attachments: [Wire.Attachment] = []
        public var urgent = false
        /// The line this message replies to, quoted above it.
        public var quotes: Quote?
        /// Yours, while Kumo works: taken into what it's doing, or waiting to be next.
        public var mark: Mark?
        /// Yours, from the share sheet: the link and text you shared besides your note.
        public var share: Wire.Shared?

        public enum Mark: Sendable, Equatable { case next, read }

        public enum Role: Sendable, Equatable { case user, agent }

        /// A reply answers you; a post is Kumo speaking up on its own, from a wake-up, your mail or
        /// its work; a note is what it says along the way.
        public enum Kind: Sendable, Equatable { case reply, post, note }

        public enum Delivery: Sendable, Equatable { case sending, delivered }

        public struct Quote: Sendable, Equatable {
            public var message: String?
            public var text: String
        }

        /// Its first line, as a list or a notification shows it.
        public var line: String {
            let first = text.split(separator: "\n").lazy
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty && !$0.hasPrefix("```") && !$0.hasPrefix(">") }
            if let first { return first.count > 200 ? String(first.prefix(199)) + "…" : first }
            if attachments.contains(where: { $0.mediaType.hasPrefix("image/") }) {
                return "A photo"
            }
            return attachments.isEmpty ? "A message" : "A file"
        }

        /// Shown in the conversation: what you said, and Kumo's replies and posts.
        public var isShown: Bool {
            role == .user || (role == .agent && kind != .note)
        }

        public init(
            _ message: Wire.Message, startedBy: Wire.StartedBy? = nil
        ) {
            id = message.id
            role = message.role == .you ? .user : .agent
            if message.role == .you {
                kind = nil
            } else if message.kind == .note {
                kind = .note
            } else {
                kind = startedBy.map { $0 == .you ? .reply : .post } ?? .reply
            }
            turn = message.turn
            if let quoted = message.quotes {
                text = message.text
                quotes = Quote(message: quoted.message, text: quoted.text)
            } else {
                // Why: messages sent before replies were threads quoted with a leading "> ".
                let (quote, body) = Self.split(message.text)
                text = message.role == .you ? body : message.text
                quotes = message.role == .you ? quote.map { Quote(message: nil, text: $0) } : nil
            }
            share = message.share
            length = text.utf16.count
            at = message.at
            position = message.position
            outcome = message.outcome
            delivery = message.role == .you ? .delivered : nil
            attachments = message.attachments
        }

        public init(sending message: Wire.NewMessage, refused: String?) {
            id = message.id
            role = .user
            let (quote, body) = Self.split(message.text)
            text = body
            quotes = quote.map { Quote(message: nil, text: $0) }
            length = body.utf16.count
            delivery = .sending
            error = refused
        }

        /// A message that starts with a quote of what it replies to: the quote, and what's said.
        static func split(_ text: String) -> (quote: String?, body: String) {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            let quoted = lines.prefix { $0.hasPrefix(">") }
            guard !quoted.isEmpty else { return (nil, text) }
            let quote = quoted.map { $0.dropFirst().trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
            let rest = lines.dropFirst(quoted.count)
                .drop { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            return (quote, rest.joined(separator: "\n"))
        }
    }

    public struct Turn: Sendable, Equatable {
        public let id: String
        public var inputs: [String]
        public var retryOf: String?
        public var status: Status?
        public var startedAt: Date?
    }

    /// What Kumo is doing now, in its own words ("Thinking it through"), and roughly, for the
    /// character's pose.
    public struct Status: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            case thinking, working, writing, adjusting, waiting, stopping
        }

        public var kind: Kind
        public var label: String
        public var detail: String?

        /// The server sends only the words; the pose is read from them.
        public init(label: String, detail: String? = nil) {
            self.label = label
            self.detail = detail
            let words = label.lowercased()
            kind =
                if words.hasPrefix("writ") { .writing } else if words.hasPrefix("adjust") {
                    .adjusting
                } else if words.hasPrefix("waiting") {
                    .waiting
                } else if words.hasPrefix("stopping") { .stopping } else if words.hasPrefix("think")
                { .thinking } else { .working }
        }
    }

    public struct EndedTurn: Sendable, Equatable {
        public let id: String
        public let outcome: Wire.Outcome
        public let error: String?
    }

    public enum Settling: Sendable, Equatable {
        case answering(String)
        case cancelling
    }
}

extension Conversation {
    /// The conversation of a thread as the store holds it now.
    @MainActor
    public init(
        log: ThreadLog, store: Store, sending: [Wire.NewMessage], refused: [String: String],
        intents: ChatIntents
    ) {
        self.init(place: log.thread == "main" ? nil : log.thread)
        let turns = log.turns
        entries = log.messages.map { message in
            Entry(message, startedBy: message.turn.flatMap { turns[$0]?.startedBy })
        }
        let shown = Set(entries.map(\.id))
        entries += sending.filter { $0.thread == log.thread && !shown.contains($0.id) }
            .map { Entry(sending: $0, refused: refused[$0.id]) }
        var wire = log.messages.compactMap(\.turn).reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }.flatMap { log.steps[$0] ?? [] }
        if let running = log.running {
            wire += (log.steps[running.id] ?? []).filter { step in
                !wire.contains { $0.id == step.id }
            }
            turn = Turn(
                id: running.id, inputs: running.inputs,
                status: running.status.map { Status(label: $0) }, startedAt: running.startedAt)
        }
        steps = wire.map(TrailStep.init(wire:))
        asks = log.asks.values.sorted { $0.at < $1.at }
        for ask in asks {
            let last = log.messages.last { $0.turn == ask.turn }?.position
            let stepAt = wire.last { $0.turn == ask.turn }?.position
            askPositions[ask.id] = max(last ?? 0, stepAt ?? 0)
        }
        if let ended = turns.values.filter({ $0.state == .ended && $0.outcome != nil })
            .max(by: { ($0.endedAt ?? $0.startedAt) < ($1.endedAt ?? $1.startedAt) }),
            let outcome = ended.outcome
        {
            lastEndedTurn = EndedTurn(id: ended.id, outcome: outcome, error: ended.error)
        }
        if let running = log.running {
            markYours(during: running)
        }
        pendingStop = turn.flatMap { intents.stopping.contains($0.id) ? $0.id : nil }
        retriedTurns = intents.retried
        settling = intents.settling
        thread = store.threads[log.thread]
        threads = store.threads.values.filter { $0.id != "main" }
        openThreads = threads.filter { $0.state == .open }.sorted { $0.startedAt > $1.startedAt }
        hasEarlierMessages = log.more
        revision = log.revision &+ sending.count &+ intents.revision
    }
}

extension Conversation {
    /// While a turn runs, what you said since it started is either taken in (Kumo read it and
    /// adjusts) or waits to be the next turn.
    fileprivate mutating func markYours(during running: Wire.Turn) {
        let taken = Set(running.inputs.dropFirst())
        for index in entries.indices where entries[index].role == .user {
            let entry = entries[index]
            if taken.contains(entry.id) {
                entries[index].mark = .read
            } else if !running.inputs.contains(entry.id),
                entry.at.map({ $0 >= running.startedAt }) ?? true
            {
                entries[index].mark = .next
            }
        }
    }
}

/// What you asked of a conversation that the server hasn't answered yet: a Stop, a Try again, an
/// answer to Kumo's question. Shown at once, until the store says how it went.
@MainActor
@Observable
public final class ChatIntents {
    public var stopping: Set<String> = []
    public var retried: Set<String> = []
    public var settling: [String: Conversation.Settling] = [:]
    public var revision: Int { stopping.count &+ retried.count &* 31 &+ settling.count &* 977 }

    public init() {}
}
