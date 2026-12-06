import Foundation

// A page Kumo made, as its page draws it: the server sends its content as open JSON, checked
// against its made schema, and these read it once, off the main thread.

/// The page under its title: an opening, then its sections in order, as `MadeContent` in the made
/// schema describes.
public struct MadeContent: Sendable, Equatable, Decodable {
    /// A few sentences under the title, in Markdown, which may hold `ari:` blocks.
    public let intro: String?
    /// The word for ticking an item off, such as "Spotted"; `nil` when nothing ticks.
    public let check: String?
    public let sections: [MadeSection]

    public init(intro: String? = nil, check: String? = nil, sections: [MadeSection]) {
        self.intro = intro
        self.check = check
        self.sections = sections
    }

    enum CodingKeys: String, CodingKey { case intro, check, sections }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intro = try c.decodeIfPresent(String.self, forKey: .intro)
        check = try c.decodeIfPresent(String.self, forKey: .check)
        // A section this Ari can't read is left out, not the page.
        sections = (try c.decodeIfPresent([Lenient<MadeSection>].self, forKey: .sections) ?? [])
            .compactMap(\.value)
    }
}

/// One part of a page, such as a room. A numbered one folds; an unnumbered one is a small heading
/// over what it holds, always open.
public struct MadeSection: Sendable, Equatable, Decodable, Identifiable {
    public let id: String
    public let title: String
    /// Such as "Room 46a–b · 25 min".
    public let detail: String?
    /// A word or two Kumo wants seen, such as "Back in".
    public let badge: String?
    public let numbered: Bool
    public let image: Photo?
    /// Markdown, which may hold `ari:` blocks.
    public let text: String?
    public let items: [MadeItem]

    public init(
        id: String, title: String, detail: String? = nil, badge: String? = nil,
        numbered: Bool = true, image: Photo? = nil, text: String? = nil, items: [MadeItem] = []
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.badge = badge
        self.numbered = numbered
        self.image = image
        self.text = text
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case id, title, detail, badge, numbered, image, text, items
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        badge = try c.decodeIfPresent(String.self, forKey: .badge)
        numbered = try c.decodeIfPresent(Bool.self, forKey: .numbered) ?? true
        image = try? c.decodeIfPresent(Photo.self, forKey: .image)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        items = (try c.decodeIfPresent([Lenient<MadeItem>].self, forKey: .items) ?? []).compactMap(
            \.value)
    }
}

/// One thing in a section, such as something to spot.
public struct MadeItem: Sendable, Equatable, Decodable, Identifiable {
    public let id: String
    public let title: String
    public let detail: String?
    public let image: Photo?

    public init(id: String, title: String, detail: String? = nil, image: Photo? = nil) {
        self.id = id
        self.title = title
        self.detail = detail
        self.image = image
    }

    enum CodingKeys: String, CodingKey { case id, title, detail, image }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        image = try? c.decodeIfPresent(Photo.self, forKey: .image)
    }
}

/// A value that may not read, as from a newer server: `nil` instead of failing what holds it.
private struct Lenient<Value: Decodable & Sendable>: Decodable, Sendable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
extension Wire.Made: Identifiable {}

/// What you've ticked on a page, by item id.
public struct MadeState: Sendable, Equatable {
    public var ticks: [String: Bool]
    /// When each was ticked, for "Spotted at 14:32".
    public var tickedAt: [String: Date]

    public init(ticks: [String: Bool] = [:], tickedAt: [String: Date] = [:]) {
        self.ticks = ticks
        self.tickedAt = tickedAt
    }

    public func isTicked(_ item: String) -> Bool { ticks[item] == true }

    /// When an item was ticked; `nil` while it isn't.
    public func tickedAt(_ item: String) -> Date? { isTicked(item) ? tickedAt[item] : nil }
}

/// What Kumo changed last on a page, as "Updated" says it.
public struct MadeChange: Sendable, Equatable, Identifiable {
    public let version: Int
    public let at: Date
    public let note: String

    public var id: Int { version }

    public init(version: Int, at: Date, note: String) {
        self.version = version
        self.at = at
        self.note = note
    }
}

/// One page Kumo made, with its content read and what you've ticked.
public struct MadeDetail: Sendable, Equatable {
    public let made: Wire.Made
    public let content: MadeContent
    public var state: MadeState
    /// The intro and each section's words, read as Markdown with the page, so the page never
    /// parses while it draws.
    public let intro: ReplyDocument?
    public let texts: [String: ReplyDocument]

    public init(made: Wire.Made, content: MadeContent, state: MadeState = MadeState()) {
        self.made = made
        self.content = content
        self.state = state
        intro = content.intro.map(ReplyDocument.init(markdown:))
        texts = Dictionary(
            content.sections.compactMap { section in
                section.text.map { (section.id, ReplyDocument(markdown: $0)) }
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// Reads what the server sent. It decodes, so it runs off the main thread.
    @concurrent
    public static func reading(_ wire: Wire.MadeDetail) async -> MadeDetail {
        MadeDetail(reading: wire)
    }

    /// Reads what the server sent, on the caller's thread: for tests and what's already off the
    /// main thread. Content that doesn't read leaves a page with no sections, not no page.
    public init(reading wire: Wire.MadeDetail) {
        let data = (try? JSONEncoder().encode(wire.content)) ?? Data("{}".utf8)
        self.init(
            made: wire.made,
            content: (try? JSONDecoder().decode(MadeContent.self, from: data))
                ?? MadeContent(sections: []),
            state: MadeState(ticks: wire.ticks, tickedAt: wire.tickedAt))
    }

    /// Its cover, as a photo with its credit where the server has one.
    public var cover: Photo? { made.cover.flatMap(Photo.init) }
}

extension Photo {
    /// A picture as the server describes one: its source always, its credit where there is one.
    /// One whose source doesn't read as an address can't say where it came from, so it isn't
    /// shown as found on the web.
    public init?(_ picture: Wire.Picture) {
        guard let source = URL(string: picture.sourceUrl) else { return nil }
        self.init(
            attachment: picture.attachment, alt: picture.alt, sourceURL: source,
            credit: picture.credit ?? source.host() ?? "")
    }
}
