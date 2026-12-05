import Foundation

/// What to notify about when the app itself hears it, as the Mac does from its live stream rather
/// than through push: each message Kumo finishes in the main chat, each thread's news, and each
/// draft that comes to wait for you, once each. What was already there the first time it looks
/// counts as seen, so opening the app doesn't repeat the past.
public struct LiveNotices: Sendable {
    public struct Notice: Sendable, Equatable {
        /// The notification's identifier: the message's, or the card's.
        public let id: String
        /// The thread it's in, or `nil` for the main chat.
        public let thread: ThreadID?
        /// The thread's name, for the notification's subtitle.
        public let threadTitle: String?
        public let text: String
        /// A draft that waits for you, whose notification opens it or puts it off.
        public let draft: CardID?
    }

    private var seen: Set<String> = []
    private var primed = false

    public init() {}

    /// What's new since the last call. The first call only learns what's there.
    public mutating func update(_ conversation: Conversation, desk: Desk?) -> [Notice] {
        var notices: [Notice] = []
        for entry in conversation.entries
        where entry.role == .agent && entry.isShown && entry.outcome != nil
            && !entry.text.isEmpty
        {
            if seen.insert(entry.id.rawValue).inserted {
                notices.append(
                    Notice(
                        id: entry.id.rawValue, thread: nil, threadTitle: nil,
                        text: Self.words(entry.text), draft: nil))
            }
        }
        for thread in conversation.threads.values.sorted(by: { $0.lastAt.date < $1.lastAt.date }) {
            guard let news = thread.news, seen.insert(news.message.rawValue).inserted else {
                continue
            }
            notices.append(
                Notice(
                    id: news.message.rawValue, thread: thread.id, threadTitle: thread.title,
                    text: Self.words(news.text), draft: nil))
        }
        for card in desk?.waiting ?? [] where card.kind == .draft {
            guard seen.insert(card.id.rawValue).inserted else { continue }
            // Said in the same breath as a message: that message's notification carries it.
            if let last = notices.indices.last, notices[last].draft == nil {
                let said = notices[last]
                notices[last] = Notice(
                    id: said.id, thread: said.thread, threadTitle: said.threadTitle,
                    text: said.text, draft: card.id)
            } else {
                notices.append(
                    Notice(
                        id: card.id.rawValue, thread: nil, threadTitle: nil,
                        text: "\(card.title). Nothing goes until you say.", draft: card.id))
            }
        }
        defer { primed = true }
        return primed ? notices : []
    }

    /// A notification's worth: the words without Markdown's marks, cut at a word near 240
    /// characters.
    static func words(_ text: String) -> String {
        let plain = ReplyDocument(markdown: text).plainText
            .split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        guard plain.count > 240 else { return plain }
        let cut = plain.prefix(240)
        let end = cut.lastIndex(of: " ") ?? cut.endIndex
        return String(cut[..<end]) + "…"
    }
}
