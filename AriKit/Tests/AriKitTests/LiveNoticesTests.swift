import AriKit
import Foundation
import Testing

/// The Mac notifies from its live stream: each message Kumo finishes, each thread's news and each
/// draft waiting for you, once, and nothing from before it started listening.
@MainActor
@Suite("Live notices")
struct LiveNoticesTests {
    @Test("a reply notifies once it ends, never while it streams, and the past stays quiet")
    func reply() {
        var notices = LiveNotices()
        var conversation = Conversation()
        conversation.entries = [Self.reply("m_old", "Last night's answer.", ended: true)]
        #expect(notices.update(conversation, desk: nil).isEmpty)

        conversation.entries.append(Self.reply("m_new", "Here's a **short** list", ended: false))
        #expect(notices.update(conversation, desk: nil).isEmpty)

        conversation.entries[1] = Self.reply("m_new", "Here's a **short** list", ended: true)
        let said = notices.update(conversation, desk: nil)
        #expect(said.map(\.id) == ["m_new"])
        #expect(said.first?.text == "Here's a short list", "Markdown's marks don't show")
        #expect(notices.update(conversation, desk: nil).isEmpty)
    }

    @Test("a draft waiting for you rides on the message that tells you about it")
    func draft() {
        var notices = LiveNotices()
        var conversation = Conversation()
        #expect(notices.update(conversation, desk: Desk()).isEmpty)

        conversation.entries = [Self.reply("m_1", "I drafted a reply to Tess.", ended: true)]
        let draft = DeskCard(id: "c_1", kind: .draft, at: .now, title: "Draft to Tess")
        let said = notices.update(conversation, desk: Desk(waiting: [draft]))
        #expect(said.count == 1)
        #expect(said.first?.id == "m_1" && said.first?.draft == "c_1")
    }

    private static func reply(_ id: String, _ text: String, ended: Bool) -> Conversation.Entry {
        Conversation.Entry(
            Wire.Message(
                id: id, thread: "main", turn: "t_\(id)", role: .kumo, kind: .reply, text: text,
                at: .now, position: 1, outcome: ended ? .completed : nil, attachments: []),
            startedBy: .you)
    }
}
