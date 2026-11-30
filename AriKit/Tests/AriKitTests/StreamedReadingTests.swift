import AriKit
import Foundation
import Testing

/// A reply streaming in is read again only from its last block that can still change. Whatever the
/// pieces, it must read exactly as the whole text read at once does, or the text on screen would
/// shift as the reply grows.
@Suite("Reading a reply as it streams")
struct StreamedReadingTests {
    /// Every reply in the transcripts, as the deltas brought it.
    static func transcriptReplies() throws -> [[String]] {
        var replies: [[String]] = []
        for transcript in try Fixtures.transcripts() {
            var pieces: [MessageID: [String]] = [:]
            for logged in transcript.events {
                switch logged.event.payload {
                case .messageStarted(let started):
                    pieces[started.message.id] = [started.message.text]
                case .messageDelta(let delta):
                    pieces[delta.message, default: [""]].append(delta.text)
                default: break
                }
            }
            replies += pieces.values.filter { $0.count > 1 }
        }
        return replies
    }

    /// Replies made to break block boundaries: lists continuing, renumbering and nesting, fences
    /// opening and closing, headings underlined late, tables, quotes, open bold and code, shapes,
    /// link definitions and carriage returns.
    static let tricky = [
        "Here's what I found:\n\n1. **One** first\n2. Two\n\n3. Three, loose\n   still three\n4) a new list\n\n10. ten\n11. eleven",
        "1. a\n1. b\n1. c\n1. d\n\nAfter.",
        "- a\n  - nested\n  - nested two\n\n  more of a\n- b\n\n      code in b\n- c\n\nOut.\n\n* star list\n+ plus list",
        "Intro\n\n```swift\nlet x = 1\n\n\nprint(x)\n```\n\nAfter the fence `with code` and **bold**.\n\n````\n```\nnested fence\n```\n````\n\nEnd",
        "Title line\n===\n\nAnother\n---\n\n- - -\n\nPara\nlazy *line* here\n> quote\nlazy quote\n\n> - list in quote\n> - two",
        "| Name | Note |\n|---|---|\n| Kiln | **booked** |\n| Leo | run at 7 |\n\nAfter the table.",
        "Some **bold that never closes and `code that never closes\n\nNext paragraph with **bold** and ~~struck~~ text and a <span>tag</span>.\n\n<div>\nhtml block\n</div>\n\nDone.",
        "Pick one:\n\n```ari:choices\n{\"options\":[\"Yes\",\"No\"]}\n```\n\nThen a table:\n\n```ari:table\n{\"columns\":[\"A\"],\"rows\":[[\"1\"]]}\n```\n\nAnd words.",
        "See [the menu][menu] and [this][].\n\n- item\n\n[menu]: https://example.com/menu\n[this]: https://example.com/this",
        "Footnote here[^1].\n\nMore words.\n\n[^1]: The note.",
        "Windows lines\r\nstill one paragraph\r\n\r\n- item\r\n- item two\r\n",
        "- [ ] a task\n- [x] done task\n\n1. [ ] numbered task\n2. [x] done\n\nNo trailing newline",
        "Héllo — “quotes” and naïve café 日本語 text, ünïcödé **bold é** `cödé`\n\n1. éé\n2. ïï\n\n# Heading ü\n\nEnd ✓",
        "Text\n\n    indented code\n    more\n\nText\n\n***\n\n___\n\n# H1 #\n## H2\n###### H6\n\n####### not a heading",
        "\n\n\nStarts with blank lines\n\n\n\nand has many\n\n\n\n",
        "*\n**\n***\n- \n-\n1.\n1. \n`\n``\n```\n````",
    ]

    static func pieces(_ text: String, size: Int) -> [String] {
        var result: [String] = []
        var piece = ""
        for character in text {
            piece.append(character)
            if piece.utf16.count >= size {
                result.append(piece)
                piece = ""
            }
        }
        if !piece.isEmpty { result.append(piece) }
        return result
    }

    /// Streams `pieces` into one reading and checks it against a whole reading at every step. It
    /// gives way after each reply: the whole readings are slow on purpose, and tests that run
    /// alongside need the threads too.
    static func check(_ pieces: [String], _ label: String) async {
        var reading = ReplyDocument.Reading("")
        var text = ""
        for piece in pieces {
            text += piece
            reading.read(text)
            let whole = ReplyDocument(markdown: text)
            guard reading.document == whole else {
                Issue.record("\(label): streamed reading differs at \(text.debugDescription)")
                return
            }
        }
        await Task.yield()
    }

    @Test("every transcript's reply reads the same streamed as whole, however it's cut")
    func transcripts() async throws {
        let replies = try Self.transcriptReplies()
        #expect(replies.count > 20)
        for pieces in replies {
            let text = pieces.joined()
            await Self.check(pieces, "as delivered")
            await Self.check(Self.pieces(text, size: 24), "in 24s")
            await Self.check(Self.pieces(text, size: 5), "in 5s")
        }
    }

    @Test("lists, fences, headings, tables, quotes and open spans read the same streamed")
    func trickyReplies() async {
        for text in Self.tricky {
            for size in [1, 2, 3, 7, 24] {
                await Self.check(Self.pieces(text, size: size), "in \(size)s")
            }
        }
    }

    @Test("a reply that isn't the last text with more on the end is read again whole")
    func replaced() {
        var reading = ReplyDocument.Reading("- one\n- two\n- three")
        reading.read("- one\n- two")
        #expect(reading.document == ReplyDocument(markdown: "- one\n- two"))
        reading.read("Something else entirely.\n\n1. a\n2. b")
        #expect(
            reading.document == ReplyDocument(markdown: "Something else entirely.\n\n1. a\n2. b"))
        reading.read("")
        #expect(reading.document.blocks.isEmpty)
    }

    @Test("a shape is read with its block, and kept as more of the reply arrives")
    func shapesWithBlocks() throws {
        let choices =
            "```ari:choices\n{\"options\":[\"Yes\",\"Not now\"]}\n```"
        var reading = ReplyDocument.Reading("Pick:\n\n" + choices)
        guard case .choices(let read)?? = reading.document.shapes[1] else {
            Issue.record("no choices in \(reading.document.shapes)")
            return
        }
        #expect(read.options == ["Yes", "Not now"])
        reading.read("Pick:\n\n" + choices + "\n\nAnd more words after it.")
        #expect(reading.document.shapes.count == 1)
        #expect(reading.document.shapes[1] != nil)
        #expect(reading.document.withoutShapes.shapes.isEmpty)
    }
}
