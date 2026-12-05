import AriKit
import Foundation

/// One row of a conversation, worked out from the thread's log and what's still sending.
enum ChatRow: Identifiable, Equatable {
    /// Older messages are on the server: tapping reads the page before.
    case earlier
    case day(String)
    case yours(Wire.Message, quote: String?, body: String)
    case sending(Wire.NewMessage, refused: String?)
    /// Kumo's answer, or a loud message it sent on its own; `from` says what started it when it
    /// wasn't you.
    case kumo(Wire.Message, document: ReplyDocument, from: Wire.StartedBy?, streaming: Bool)
    /// What Kumo says along the way, quietly.
    case note(Wire.Message, document: ReplyDocument)
    /// What Kumo did while working: its steps, and whether it's still going.
    case trail(Wire.Turn, steps: [Wire.Step])
    case ask(Wire.Ask)

    var id: String {
        switch self {
        case .earlier: "earlier"
        case .day(let day): "day-\(day)"
        case .yours(let message, _, _): message.id
        case .sending(let message, _): "sending-\(message.id)"
        case .kumo(let message, _, _, _): message.id
        case .note(let message, _): message.id
        case .trail(let turn, _): "trail-\(turn.id)"
        case .ask(let ask): "ask-\(ask.id)"
        }
    }

    /// When it happened, for the times a swipe to the left shows.
    var at: Date? {
        switch self {
        case .yours(let message, _, _), .kumo(let message, _, _, _), .note(let message, _):
            message.at
        case .ask(let ask): ask.at
        default: nil
        }
    }
}

/// A conversation's rows, worked out again only when its log or what's sending moved, with each
/// message's Markdown read once and a streaming reply read again only from where it changed.
@MainActor
final class ChatRowsCache {
    /// The newest rows shown: a plain stack, so the conversation never guesses heights (README).
    static let shown = 120

    private var key: (revision: Int, sending: [String: String?])?
    private var rows: [ChatRow] = []
    private var readings: [String: ReplyDocument.Reading] = [:]

    func rows(for log: ThreadLog, sending: [Wire.NewMessage], refused: [String: String])
        -> [ChatRow]
    {
        let waiting = sending.filter { $0.thread == log.thread }
        let now = Dictionary(
            waiting.map { ($0.id, refused[$0.id]) }, uniquingKeysWith: { first, _ in first })
        if let key, key.revision == log.revision, key.sending == now { return rows }
        key = (log.revision, now)
        rows = build(log, waiting: waiting, refused: refused)
        return rows
    }

    private func document(_ message: Wire.Message) -> ReplyDocument {
        var reading = readings[message.id] ?? ReplyDocument.Reading("")
        reading.read(message.text)
        readings[message.id] = reading
        return reading.document
    }

    private func build(_ log: ThreadLog, waiting: [Wire.NewMessage], refused: [String: String])
        -> [ChatRow]
    {
        var rows: [ChatRow] = []
        var lastDay: String?
        var trailed = Set<String>()
        let running = log.running?.id
        let shownIDs = Set(log.messages.map(\.id))
        let messages = log.messages.suffix(Self.shown)
        if log.more || messages.count < log.messages.count { rows.append(.earlier) }

        func day(of date: Date) {
            let day = Day(date).rawValue
            if day != lastDay {
                rows.append(.day(day))
                lastDay = day
            }
        }

        func trail(for turn: String?) {
            guard let turn, !trailed.contains(turn), let found = log.turns[turn] else { return }
            let steps = log.steps[turn] ?? []
            guard !steps.isEmpty || found.id == running else { return }
            trailed.insert(turn)
            rows.append(.trail(found, steps: steps))
        }

        for message in messages {
            day(of: message.at)
            switch (message.role, message.kind) {
            case (.you, _):
                let (quote, body) = Self.split(message.text)
                rows.append(.yours(message, quote: quote, body: body))
            case (_, .note?):
                trail(for: message.turn)
                rows.append(.note(message, document: document(message)))
            default:
                trail(for: message.turn)
                let turn = message.turn.flatMap { log.turns[$0] }
                let started = turn?.startedBy
                rows.append(
                    .kumo(
                        message, document: document(message),
                        from: started == .you ? nil : started,
                        streaming: turn?.id == running && message.outcome == nil))
            }
        }
        // A turn still working with nothing said yet shows its trail at the end.
        if let running, !trailed.contains(running) { trail(for: running) }
        for ask in log.asks.values.sorted(by: { $0.at < $1.at }) where ask.state == .open {
            rows.append(.ask(ask))
        }
        for message in waiting where !shownIDs.contains(message.id) {
            rows.append(.sending(message, refused: refused[message.id]))
        }
        return rows
    }

    /// A message that starts with a quote of what it replies to: the quote, and what you said.
    static func split(_ text: String) -> (quote: String?, body: String) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let quoted = lines.prefix { $0.hasPrefix(">") }
        guard !quoted.isEmpty else { return (nil, text) }
        let quote = quoted.map { $0.dropFirst().trimmingCharacters(in: .whitespaces) }
            .joined(separator: " ")
        let rest = lines.dropFirst(quoted.count).drop {
            $0.trimmingCharacters(in: .whitespaces).isEmpty
        }
        return (quote, rest.joined(separator: "\n"))
    }

    /// What you say in reply to a message: its first lines quoted, then your words.
    static func replying(to message: Wire.Message, with text: String) -> String {
        let firstLine =
            message.text.split(separator: "\n").first { !$0.isEmpty }.map(String.init) ?? ""
        let short = firstLine.count > 140 ? String(firstLine.prefix(140)) + "…" : firstLine
        return "> \(short)\n\n\(text)"
    }
}
