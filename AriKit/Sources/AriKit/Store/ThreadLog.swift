import Foundation
import Observation

/// One thread's conversation as the store keeps it: messages in order, the turns that made them,
/// their steps and Kumo's questions. Its own observed object, so a reply streaming in redraws only
/// the thread it's in.
@MainActor
@Observable
public final class ThreadLog {
    public let thread: String
    /// Oldest first, by position.
    public internal(set) var messages: [Wire.Message] = []
    public internal(set) var turns: [String: Wire.Turn] = [:]
    /// Each turn's steps, in order.
    public internal(set) var steps: [String: [Wire.Step]] = [:]
    public internal(set) var asks: [String: Wire.Ask] = [:]
    /// There are older messages than the first here.
    public internal(set) var more = false
    /// The messages have been read from the server at least once.
    public internal(set) var loaded = false
    /// Moves with every change, for work derived from the log to be redone only when it moved.
    public internal(set) var revision = 0

    @ObservationIgnored private var positions: [String: Int] = [:]

    init(thread: String) {
        self.thread = thread
    }

    func has(message id: String) -> Bool { positions[id] != nil }

    /// The turn running now, if any.
    public var running: Wire.Turn? {
        turns.values.filter { $0.state != .ended }.max { $0.startedAt < $1.startedAt }
    }

    /// Questions Kumo is waiting on you to answer.
    public var waitingAsks: [Wire.Ask] {
        asks.values.filter { $0.state == .open }.sorted { $0.at < $1.at }
    }

    func take(_ read: Wire.MessagesRead, older: Bool) {
        for message in read.messages { put(message, counting: false) }
        for turn in read.turns { turns[turn.id] = turn }
        for step in read.steps { put(step, counting: false) }
        if older || !loaded { more = read.more }
        loaded = true
        revision &+= 1
    }

    func put(_ message: Wire.Message, counting: Bool = true) {
        if let index = positions[message.id] {
            messages[index] = message
        } else if let last = messages.last, last.position < message.position {
            positions[message.id] = messages.count
            messages.append(message)
        } else {
            messages.append(message)
            messages.sort { $0.position < $1.position }
            reindex()
        }
        if counting { revision &+= 1 }
    }

    /// Text streaming into a message: `offset` is where it goes, in Unicode scalars, so a piece
    /// heard twice or after a gap lands where it belongs.
    func append(_ id: String, _ offset: Int, _ text: String) {
        guard let index = positions[id] else { return }
        var scalars = messages[index].text.unicodeScalars
        if offset < scalars.count {
            scalars = String.UnicodeScalarView(scalars.prefix(offset))
        } else if offset > scalars.count {
            return
        }
        scalars.append(contentsOf: text.unicodeScalars)
        messages[index].text = String(scalars)
        revision &+= 1
    }

    func put(_ turn: Wire.Turn) {
        turns[turn.id] = turn
        revision &+= 1
    }

    func put(_ step: Wire.Step, counting: Bool = true) {
        var listed = steps[step.turn] ?? []
        if let index = listed.firstIndex(where: { $0.id == step.id }) {
            listed[index] = step
        } else {
            listed.append(step)
            listed.sort { $0.position < $1.position }
        }
        steps[step.turn] = listed
        if counting { revision &+= 1 }
    }

    func put(_ ask: Wire.Ask) {
        asks[ask.id] = ask
        revision &+= 1
    }

    /// Keeps only the newest messages, as the offline copy does.
    func trimmed(to count: Int) -> [Wire.Message] {
        Array(messages.suffix(count))
    }

    private func reindex() {
        positions = Dictionary(
            messages.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { $1 })
    }
}
