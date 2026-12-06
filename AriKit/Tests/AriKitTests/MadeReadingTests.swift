import Foundation
import Testing

@testable import AriKit

/// Pages Kumo made, as their pages read them: the server's answer read into sections, your ticks,
/// what changed last, the shelf, and the page as text to share.
@Suite("Pages Kumo made")
struct MadeReadingTests {
    private static func made(
        _ id: String, _ at: String, version: Int = 1, note: String? = nil, thread: String? = nil,
        cover: Wire.Picture? = nil
    ) -> Wire.Made {
        Wire.Made(
            id: id, title: id, summary: "", cover: cover, version: version,
            madeAt: Samples.date(at), changedAt: Samples.date(at), note: note, thread: thread)
    }

    @Test("ito-core's page reads into its sections, with what you ticked")
    func transcript() throws {
        let data = try Samples.answer(
            in: "motion/kumo-makes-a-page-you-tick.json", to: "/v1/made/md_1")
        let detail = MadeDetail(reading: try Wire.decodeNow(Wire.MadeDetail.self, from: data))
        #expect(detail.made.title == "Gallery guide" && detail.made.thread == "main")
        #expect(detail.content.intro == "Two hours at the Northwind Gallery.")
        #expect(detail.content.sections.map(\.id) == ["s1"])
        #expect(detail.content.sections.first?.items.map(\.title) == ["The Kestrel room"])
        #expect(detail.state.isTicked("i1"))
        #expect(detail.state.tickedAt("i1") == Samples.date("2026-12-04T09:00:00Z"))
        #expect(detail.made.position == 1)
        // Its words are read as Markdown with it, so the page never parses while it draws.
        #expect(detail.intro?.plainText.contains("Northwind Gallery") == true)
        #expect(MadeReading.latestChange(detail) == nil)
    }

    @Test("content that doesn't read leaves a page with no sections, not no page")
    func unreadable() throws {
        let wire = Wire.MadeDetail(
            made: Self.made("md_2", "2026-12-04T09:00:00Z"),
            content: ["sections": .string("nope")], ticks: [:], tickedAt: [:], cursor: 1)
        let detail = MadeDetail(reading: wire)
        #expect(detail.content.sections.isEmpty && detail.made.id == "md_2")
    }

    @Test("a tick shows when it was ticked; one from before the server kept times says only that")
    func tickTimes() {
        let at = Samples.date("2026-12-04T14:32:00Z")
        let state = MadeState(
            ticks: ["column": true, "leaf": true, "dome": false],
            tickedAt: ["column": at, "dome": at])
        #expect(state.tickedAt("column") == at)
        #expect(state.isTicked("leaf") && state.tickedAt("leaf") == nil)
        #expect(state.tickedAt("dome") == nil)
    }

    @Test("what Kumo changed last shows once it has changed the page, from the page's note")
    func latestChange() {
        let changed = MadeDetail(
            made: Self.made("guide", "2026-11-21T18:10:15Z", version: 3, note: "Room 46 is shut"),
            content: MadeContent(sections: []))
        #expect(MadeReading.latestChange(changed)?.note == "Room 46 is shut")
        #expect(MadeReading.latestChange(changed)?.version == 3)
        let unsaid = MadeDetail(
            made: Self.made("guide", "2026-11-21T18:10:15Z", version: 3),
            content: MadeContent(sections: []))
        #expect(MadeReading.latestChange(unsaid) == nil)
    }

    @Test(
        "the Made shelf goes by when things were made: this week, earlier this month, then months")
    func shelf() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        calendar.firstWeekday = 2
        let english = Locale(identifier: "en_GB")
        let now = Samples.date("2026-11-22T12:00:00Z")
        func version(_ number: Int, _ id: String, _ at: String, note: String? = nil)
            -> Wire.FileVersion
        {
            Wire.FileVersion(
                version: number,
                attachment: Wire.Attachment(
                    id: id, name: "CV – Fernhill.pdf", mediaType: "application/pdf", kind: .file,
                    size: 2048, at: Samples.date(at)),
                note: note, at: Samples.date(at))
        }
        // Each version by its own number, in whatever order they're listed.
        let cv = Wire.ShownFile(
            id: "cv-fernhill", name: "CV – Fernhill.pdf",
            versions: [
                version(2, "f_2", "2026-11-21T09:00:00Z", note: "Shorter"),
                version(1, "f_1", "2026-11-20T09:00:00Z"),
            ],
            changedAt: Samples.date("2026-11-21T09:00:00Z"))
        #expect(cv.latest == 2 && cv.version(1)?.attachment.id == "f_1")
        #expect(cv.ordered.map(\.version) == [1, 2])
        #expect(cv.version(2)?.note == "Shorter" && cv.version(3) == nil)
        let groups = MadeReading.shelf(
            pages: [
                Self.made("kiln", "2026-11-17T19:00:00Z"),
                Self.made("half-marathon", "2026-11-09T08:00:00Z"),
                Self.made("va-saturday", "2026-10-31T10:00:00Z"),
                Self.made("lisbon", "2025-12-02T10:00:00Z"),
            ],
            documents: [cv], now: now, calendar: calendar, locale: english)
        #expect(
            groups.map(\.title) == ["This week", "Earlier in November", "October", "December 2025"])
        #expect(groups.first?.items.map(\.id) == ["document cv-fernhill", "page kiln"])
        let tuesday = Samples.date("2026-11-17T19:00:00Z")
        let ninth = Samples.date("2026-11-09T08:00:00Z")
        #expect(MadeReading.shelfDay(now, now: now, calendar: calendar, locale: english) == "Today")
        #expect(
            MadeReading.shelfDay(tuesday, now: now, calendar: calendar, locale: english)
                == "Tuesday")
        #expect(
            MadeReading.shelfDay(ninth, now: now, calendar: calendar, locale: english) == "9 Nov")
    }

    @Test("a page shares as clean text: its parts, what's ticked, and its pictures' credits")
    func shares() throws {
        let cover = Wire.Picture(
            attachment: "f_1", alt: "The dome", sourceUrl: "https://example.org/dome",
            credit: "A. Example")
        let detail = MadeDetail(
            made: Wire.Made(
                id: "va-guide", title: "Your guide to the V&A", summary: "2 rooms", cover: cover,
                version: 1, madeAt: Samples.date("2026-11-21T18:10:15Z"),
                changedAt: Samples.date("2026-11-21T18:10:15Z")),
            content: MadeContent(
                intro: "Two rooms.\n\n```ari:place\n{\"name\":\"The V&A\"}\n```",
                check: "Spotted",
                sections: [
                    MadeSection(
                        id: "casts", title: "Cast Courts", detail: "25 min",
                        items: [
                            MadeItem(
                                id: "column", title: "Trajan's Column", detail: "Find the join."),
                            MadeItem(id: "leaf", title: "The fig leaf"),
                        ]),
                    MadeSection(id: "halfway", title: "Halfway", numbered: false, text: "Coffee."),
                ]),
            state: MadeState(ticks: ["column": true, "leaf": false]))

        #expect(
            MadeReading.shareText(detail) == """
                Your guide to the V&A
                2 rooms

                Two rooms.

                1. Cast Courts (25 min)
                [x] Trajan's Column: Find the join.
                [ ] The fig leaf

                HALFWAY
                Coffee.

                Pictures: A. Example, https://example.org/dome
                """)
        #expect(MadeReading.ask(detail.content) == "Spotted it?")
        #expect(MadeReading.progressLine(detail.content, state: detail.state) == "1 of 2 spotted")
        #expect(detail.texts["halfway"]?.plainText.contains("Coffee") == true)
    }

    @Test("a cover whose source isn't an address isn't shown as a picture found on the web")
    func coverWithoutSource() {
        let picture = Wire.Picture(attachment: "f_1", alt: "The dome", sourceUrl: "")
        #expect(Photo(picture) == nil)
        let sourced = Wire.Picture(
            attachment: "f_1", alt: "The dome", sourceUrl: "https://example.org/dome")
        #expect(Photo(sourced)?.credit == "example.org")
    }
}
