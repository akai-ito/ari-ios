import AriKit
import Foundation
import Testing

/// The Mac notifies from its live stream: each message Kumo finishes, each thread's news and each
/// draft waiting for you, once, and nothing from before it started listening.
@MainActor
@Suite("Live notices")
struct LiveNoticesTests {
    @Test(
        "Scenario 5: a reply notifies once it ends, never while it streams, and the past stays quiet"
    )
    func reply() throws {
        var replay = Replay(try Fixtures.transcript("05-the-reply-streams"))
        var notices = LiveNotices()
        // The reply cached from last night was already there.
        #expect(notices.update(replay.conversation, desk: replay.desk).isEmpty)

        try replay.play(throughLine: 30)
        #expect(notices.update(replay.conversation, desk: replay.desk).isEmpty)

        try replay.play()
        let said = notices.update(replay.conversation, desk: replay.desk)
        #expect(said.count == 1)
        let notice = try #require(said.first)
        #expect(notice.id == "m_0002_24233" && notice.thread == nil && notice.draft == nil)
        #expect(notice.text.hasPrefix("Here's a sh"))
        // Markdown's marks don't show in a banner.
        #expect(!notice.text.contains("**") && !notice.text.contains("\n"))
        #expect(notice.text.count <= 241)

        // Nothing new, nothing said.
        #expect(notices.update(replay.conversation, desk: replay.desk).isEmpty)
    }

    @Test("Scenario 89: Kumo's news in a thread notifies with the thread's name")
    func threadNews() throws {
        var replay = Replay(try Fixtures.transcript("89-kumo-comes-back-to-a-thread"))
        try replay.play(throughLine: 35)
        var notices = LiveNotices()
        #expect(notices.update(replay.conversation, desk: replay.desk).isEmpty)

        try replay.play(throughLine: 38)
        let said = notices.update(replay.conversation, desk: replay.desk)
        #expect(said.count == 1)
        let notice = try #require(said.first)
        #expect(notice.thread == "h_0001_29990" && notice.threadTitle == "Haircut")
        #expect(notice.text == "Theo confirmed you for 11:30 on Saturday. It's in your calendar.")
    }

    @Test("Scenario 66: a draft waiting for you rides on the message that tells you about it")
    func draft() throws {
        var replay = Replay(try Fixtures.transcript("66-a-mail-arrives"))
        try replay.play(throughLine: 5)
        var notices = LiveNotices()
        #expect(notices.update(replay.conversation, desk: replay.desk).isEmpty)

        try replay.play()
        let said = notices.update(replay.conversation, desk: replay.desk)
        let drafts = said.compactMap(\.draft)
        #expect(drafts.count == 1)
        #expect(drafts.first == replay.desk?.waiting.first { $0.kind == .draft }?.id)
        // One notification for the message and its draft, not one each.
        #expect(said.count == 1)
    }
}
