import Foundation
import Markdown

/// A reply's Markdown, read into blocks Ari draws itself. Parsing is Apple's swift-markdown, so it
/// follows GitHub's rules exactly; drawing stays Ari's, which the reading pace needs. Every run of
/// text knows where it starts in the source, in UTF-16 units (the unit of Stop's cut), so the
/// screen can hide what hasn't been revealed yet without moving anything.
public struct ReplyDocument: Sendable, Equatable {
    public var blocks: [Block] {
        didSet { shapes = Self.shapes(in: blocks) }
    }
    /// The reply's shapes, by the index of the block that holds each: `nil` for an `ari:` block
    /// this Ari can't read. Read once with the blocks: a reply revealing draws every frame, and
    /// decoding each block's JSON again on every one of them was waste.
    public private(set) var shapes: [Int: ReplyShape?]

    /// A paragraph, heading, code block or rule. A list item's paragraphs are blocks too, deeper
    /// in, with the item's marker on the first.
    public struct Block: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            case paragraph
            case heading(Int)
            case code(language: String?)
            case rule
        }

        public var kind: Kind
        /// How many lists deep it sits; 0 outside any.
        public var depth: Int
        /// The list item's marker, "•" or "1.", on its first block only. A task list's items are
        /// "☐" and "☑".
        public var marker: String?
        /// Inside a block quote.
        public var quoted: Bool
        public var runs: [Run]
        /// Where it starts in the source: it shows once the reveal gets here.
        public var start: Int
    }

    /// Text in one style. Its characters map one to one onto the source from `start`, except for
    /// the rare escape (`\*`).
    public struct Run: Sendable, Equatable {
        public var text: String
        public var style: Style
        public var link: URL?
        public var start: Int
    }

    public struct Style: OptionSet, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let strong = Style(rawValue: 1 << 0)
        public static let emphasis = Style(rawValue: 1 << 1)
        public static let code = Style(rawValue: 1 << 2)
        public static let strikethrough = Style(rawValue: 1 << 3)
        /// When a page's words were true, such as "as of 21 Oct": small, at the end of its block.
        public static let stamp = Style(rawValue: 1 << 4)
    }

    /// Reads `markdown`, which may be a reply still arriving: a bold or code span left open at
    /// the end is read as closed, so its markers never flash on screen.
    public init(markdown: String) {
        self = Reading(markdown).document
    }

    init(blocks: [Block], shapes: [Int: ReplyShape?]) {
        self.blocks = blocks
        self.shapes = shapes
    }

    /// What to add at the end of `text` so an unclosed `**` or backtick in its last paragraph
    /// reads as closed, given how many fences (```) it holds. Inside an open code fence nothing
    /// is added: the parser already runs the block to the end.
    static func closers(for text: String, fences: Int) -> String {
        guard fences % 2 == 0 else { return "" }
        let tail = lastParagraph(of: text)
        var closers = ""
        let ticks = tail.replacingOccurrences(of: "```", with: "").filter { $0 == "`" }.count
        if ticks % 2 == 1 { closers += "`" }
        if (tail.components(separatedBy: "**").count - 1) % 2 == 1 { closers += "**" }
        return closers
    }

    /// What follows the last blank line ("\n\n"), found from the end, byte by byte, so a long reply
    /// isn't split up, or bridged, on every piece.
    static func lastParagraph(of text: String) -> Substring {
        let bytes = text.utf8
        var index = bytes.endIndex
        var newlineAfter = false
        while index > bytes.startIndex {
            let before = bytes.index(before: index)
            let isNewline = bytes[before] == UInt8(ascii: "\n")
            if isNewline, newlineAfter { return text[bytes.index(after: index)...] }
            newlineAfter = isNewline
            index = before
        }
        return text[...]
    }

    /// How many fences (```) `text` holds.
    static func fences(in text: some StringProtocol) -> Int {
        text.components(separatedBy: "```").count - 1
    }

    static func shapes(in blocks: some Collection<Block>, from first: Int = 0)
        -> [Int: ReplyShape?]
    {
        var shapes: [Int: ReplyShape?] = [:]
        for (offset, block) in blocks.enumerated() {
            guard case .code(let language) = block.kind, language?.hasPrefix("ari:") == true else {
                continue
            }
            shapes[first + offset] = ReplyShape(
                language: language, json: block.runs.map(\.text).joined())
        }
        return shapes
    }
}

extension ReplyDocument {
    /// A reply read as it streams in. Each new piece is read again only from the last block more
    /// text could still change, so a piece costs as little at the end of a long reply as at its
    /// start; reading the whole reply on every piece cost more the longer it grew. What it reads is
    /// exactly what ``ReplyDocument/init(markdown:)`` reads from the same text.
    ///
    /// Markdown's blocks close in order: once a line starts a new top-level block, or a new item of
    /// a top-level list, nothing after it can change what came before. Two things break that rule,
    /// so a reply holding either is read whole each time: a link definition (`[a]: …`), which can
    /// turn earlier words into links, and a carriage return, which counts lines differently.
    public struct Reading: Sendable {
        public private(set) var text = ""
        public private(set) var document = ReplyDocument(blocks: [], shapes: [:])
        /// Where reading can start again, in order.
        private var restarts: [Restart] = []
        /// How many lines `text` has: a block starting on the last can still change.
        private var lines = 1
        /// The reply holds a link definition or a carriage return.
        private var readsWhole = false

        public init(_ text: String) {
            read(text)
        }

        /// The reply as it is now: read again from where it could have changed, or whole when it
        /// isn't the text before with more on the end.
        public mutating func read(_ next: String) {
            let count = text.utf8.count
            if next.utf8.count > count, next.utf8.prefix(count).elementsEqual(text.utf8) {
                // Only what's new can bring a definition or a carriage return, and the ":" may
                // follow a "]" that was already there.
                let new = next.utf8.index(next.utf8.startIndex, offsetBy: max(0, count - 1))
                if Self.breaksOrder(next[new...]) { readsWhole = true }
                let restart =
                    readsWhole ? Restart.start : restarts.last { $0.line < lines } ?? .start
                read(next, from: restart)
            } else if next != text || restarts.isEmpty {
                readsWhole = Self.breaksOrder(next[...])
                read(next, from: .start)
            }
        }

        private static func breaksOrder(_ text: Substring) -> Bool {
            text.contains("]:") || text.utf8.contains(UInt8(ascii: "\r"))
        }

        private mutating func read(_ next: String, from restart: Restart) {
            let tail = String(
                next[next.utf8.index(next.utf8.startIndex, offsetBy: restart.utf8)...])
            let map = SourceMap(tail)
            var reader = Reader(map: map, base: restart.utf16)
            // No smart punctuation: "--" becoming "–" would shift every offset after it, and the
            // text should be exactly what the server sent.
            let closers = ReplyDocument.closers(
                for: next, fences: restart.fences + ReplyDocument.fences(in: tail))
            reader.readTop(
                Document(parsing: tail + closers, options: .disableSmartOpts),
                continuing: restart.number)

            var blocks = Array(document.blocks.prefix(restart.blocks))
            var shapes = document.shapes.filter { $0.key < restart.blocks }
            shapes.merge(ReplyDocument.shapes(in: reader.blocks, from: blocks.count)) { $1 }
            blocks += reader.blocks
            document = ReplyDocument(blocks: blocks, shapes: shapes)

            restarts.removeAll { $0.line >= restart.line }
            var fences = restart.fences
            var counted = tail.utf8.startIndex
            // Read whole, the reply never starts again partway, and a carriage return would put
            // the parser's lines out of step with the map's.
            for found in reader.restarts where !readsWhole && found.line <= map.lineCount {
                let at = tail.utf8.index(tail.utf8.startIndex, offsetBy: map.utf8Start(found.line))
                fences += ReplyDocument.fences(in: tail[counted..<at])
                counted = at
                restarts.append(
                    Restart(
                        line: restart.line - 1 + found.line,
                        utf8: restart.utf8 + map.utf8Start(found.line),
                        utf16: restart.utf16 + map.utf16Start(found.line),
                        blocks: restart.blocks + found.blocks, fences: fences,
                        number: found.number))
            }
            lines = restart.line - 1 + map.lineCount
            text = next
        }
    }

    /// The start of a line where reading can start again.
    struct Restart: Sendable {
        /// Counted from 1, in the whole reply.
        var line: Int
        /// Where the line starts in the reply, in UTF-8 and in UTF-16 units.
        var utf8: Int
        var utf16: Int
        /// How many blocks come before it.
        var blocks: Int
        /// How many fences (```) come before it.
        var fences: Int
        /// An item of an ordered list: the number it shows, which read on its own it wouldn't know.
        var number: Int?

        static let start = Restart(line: 1, utf8: 0, utf16: 0, blocks: 0, fences: 0)
    }
}

/// Walks the parsed tree into blocks.
private struct Reader {
    let map: SourceMap
    /// Where the text read starts in the whole reply, in UTF-16 units.
    let base: Int
    var blocks: [ReplyDocument.Block] = []
    /// Where reading could start again: the line of each top-level block and of each top-level
    /// list's items after the first, with the blocks before it.
    var restarts: [(line: Int, blocks: Int, number: Int?)] = []
    private var marker: String?

    init(map: SourceMap, base: Int) {
        self.map = map
        self.base = base
    }

    /// Reads a whole document. `continuing` is the number of the first item, when the text starts
    /// partway through an ordered list.
    mutating func readTop(_ document: Document, continuing: Int?) {
        for (index, child) in document.children.enumerated() {
            let continuing = index == 0 ? continuing : nil
            restart(at: child, number: continuing)
            switch child {
            case let list as UnorderedList:
                for (position, item) in list.listItems.enumerated() {
                    if position > 0 { restart(at: item, number: nil) }
                    readItem(item, marker: "•", depth: 1, quoted: false)
                }
            case let list as OrderedList:
                let first = continuing ?? Int(list.startIndex)
                for (position, item) in list.listItems.enumerated() {
                    if position > 0 { restart(at: item, number: first + position) }
                    readItem(item, marker: "\(first + position).", depth: 1, quoted: false)
                }
            default:
                read(child, depth: 0, quoted: false)
            }
        }
    }

    private mutating func restart(at markup: any Markup, number: Int?) {
        guard let line = markup.range?.lowerBound.line else { return }
        restarts.append((line, blocks.count, number))
    }

    mutating func read(_ markup: any Markup, depth: Int, quoted: Bool) {
        switch markup {
        case let paragraph as Paragraph:
            add(.paragraph, runs: runs(in: paragraph), at: paragraph, depth: depth, quoted: quoted)
        case let heading as Heading:
            add(
                .heading(heading.level), runs: runs(in: heading), at: heading, depth: depth,
                quoted: quoted)
        case let code as CodeBlock:
            let start = codeStart(code)
            var text = code.code
            if text.hasSuffix("\n") { text.removeLast() }
            let run = ReplyDocument.Run(text: text, style: .code, link: nil, start: start)
            add(
                .code(language: code.language), runs: [run], start: start, depth: depth,
                quoted: quoted)
        case let rule as ThematicBreak:
            add(.rule, runs: [], at: rule, depth: depth, quoted: quoted)
        case let list as UnorderedList:
            for item in list.listItems {
                readItem(item, marker: "•", depth: depth + 1, quoted: quoted)
            }
        case let list as OrderedList:
            for (index, item) in list.listItems.enumerated() {
                readItem(
                    item, marker: "\(Int(list.startIndex) + index).", depth: depth + 1,
                    quoted: quoted)
            }
        case let quote as BlockQuote:
            for child in quote.children { read(child, depth: depth, quoted: true) }
        case let table as Table:
            // On a phone a table reads best as one small block per row: its first cell in bold,
            // each other cell on a line of its own. The header's labels are left out.
            for row in table.body.rows {
                var cells: [ReplyDocument.Run] = []
                for (index, cell) in row.cells.enumerated() {
                    let text = runs(in: cell, style: index == 0 ? .strong : [])
                    guard !text.isEmpty else { continue }
                    if !cells.isEmpty {
                        cells.append(
                            ReplyDocument.Run(
                                text: "\n", style: [], link: nil, start: offset(of: cell)))
                    }
                    cells += text
                }
                add(.paragraph, runs: cells, at: row, depth: depth, quoted: quoted)
            }
        case let html as HTMLBlock:
            let run = ReplyDocument.Run(
                text: html.rawHTML, style: [], link: nil, start: offset(of: html))
            add(.paragraph, runs: [run], at: html, depth: depth, quoted: quoted)
        default:
            for child in markup.children { read(child, depth: depth, quoted: quoted) }
        }
    }

    private mutating func readItem(_ item: ListItem, marker: String, depth: Int, quoted: Bool) {
        self.marker = item.checkbox.map { $0 == .checked ? "☑" : "☐" } ?? marker
        for child in item.children { read(child, depth: depth, quoted: quoted) }
        self.marker = nil
    }

    private mutating func add(
        _ kind: ReplyDocument.Block.Kind, runs: [ReplyDocument.Run], at markup: any Markup,
        depth: Int, quoted: Bool
    ) {
        add(kind, runs: runs, start: offset(of: markup), depth: depth, quoted: quoted)
    }

    private mutating func add(
        _ kind: ReplyDocument.Block.Kind, runs: [ReplyDocument.Run], start: Int, depth: Int,
        quoted: Bool
    ) {
        blocks.append(
            ReplyDocument.Block(
                kind: kind, depth: depth, marker: marker, quoted: quoted, runs: runs, start: start))
        marker = nil
    }

    private func runs(
        in container: any Markup, style: ReplyDocument.Style = [], link: URL? = nil
    ) -> [ReplyDocument.Run] {
        var result: [ReplyDocument.Run] = []
        for child in container.children {
            func run(_ text: String, _ style: ReplyDocument.Style, start: Int) {
                result.append(ReplyDocument.Run(text: text, style: style, link: link, start: start))
            }
            switch child {
            case let text as Markdown.Text:
                run(text.string, style, start: offset(of: text))
            case let code as InlineCode:
                // Past the opening backtick.
                run(code.code, style.union(.code), start: offset(of: code) + 1)
            case let strong as Strong:
                result += runs(in: strong, style: style.union(.strong), link: link)
            case let emphasis as Emphasis:
                result += runs(in: emphasis, style: style.union(.emphasis), link: link)
            case let strike as Strikethrough:
                result += runs(in: strike, style: style.union(.strikethrough), link: link)
            case let linked as Link:
                result += runs(
                    in: linked, style: style, link: linked.destination.flatMap(URL.init(string:)))
            case is SoftBreak:
                run(" ", style, start: offset(of: child))
            case is LineBreak:
                run("\n", style, start: offset(of: child))
            case let html as InlineHTML:
                run(html.rawHTML, style, start: offset(of: html))
            default:
                result += runs(in: child, style: style, link: link)
            }
        }
        return result
    }

    private func offset(of markup: any Markup) -> Int {
        markup.range.map {
            base + map.utf16(line: $0.lowerBound.line, column: $0.lowerBound.column)
        } ?? 0
    }

    /// A fenced block's code starts on the line after its fence.
    private func codeStart(_ code: CodeBlock) -> Int {
        guard let range = code.range else { return 0 }
        let fenced = map.line(range.lowerBound.line).drop { $0 == " " }
        guard fenced.hasPrefix("```") || fenced.hasPrefix("~~~") else { return offset(of: code) }
        return base + map.utf16(line: range.lowerBound.line + 1, column: 1)
    }
}

/// Turns the parser's locations (a line, and a column in UTF-8 bytes) into UTF-16 offsets.
struct SourceMap {
    private let lines: [Substring]
    private let starts: [Int]
    private let utf8Starts: [Int]
    private let length: Int

    init(_ text: String) {
        lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var starts: [Int] = []
        var utf8Starts: [Int] = []
        var offset = 0
        var bytes = 0
        for line in lines {
            starts.append(offset)
            utf8Starts.append(bytes)
            offset += line.utf16.count + 1
            bytes += line.utf8.count + 1
        }
        self.starts = starts
        self.utf8Starts = utf8Starts
        length = text.utf16.count
    }

    var lineCount: Int { lines.count }

    func line(_ number: Int) -> Substring {
        number >= 1 && number <= lines.count ? lines[number - 1] : ""
    }

    /// Where a line starts, in UTF-16 and in UTF-8 units.
    func utf16Start(_ number: Int) -> Int { starts[number - 1] }
    func utf8Start(_ number: Int) -> Int { utf8Starts[number - 1] }

    func utf16(line number: Int, column: Int) -> Int {
        guard number >= 1, number <= lines.count else { return length }
        let bytes = lines[number - 1].utf8.prefix(max(0, column - 1))
        return min(length, starts[number - 1] + String(decoding: bytes, as: UTF8.self).utf16.count)
    }
}

extension ReplyDocument {
    /// The reply as you read it, without Markdown: paragraphs apart, list items on their own lines
    /// under their markers, links as their words. For selecting and sharing text.
    public var plainText: String {
        var result = ""
        var previous: Block?
        for block in blocks {
            let text = block.kind == .rule ? "———" : block.runs.map(\.text).joined()
            let indent = String(repeating: "    ", count: max(0, block.depth - 1))
            if let previous {
                result += previous.marker != nil && block.marker != nil ? "\n" : "\n\n"
            }
            result += indent + (block.marker.map { "\($0) " } ?? "") + text
            previous = block
        }
        return result
    }
}
