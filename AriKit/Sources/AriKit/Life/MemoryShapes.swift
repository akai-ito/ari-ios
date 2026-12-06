import Foundation

// Kumo's memory as the Library reads it, in main's shapes, each built once from what the server
// sent: a page with the pages it links to named, the chapters, what Kumo learnt, the shelves.

/// A page of what Kumo knows: Portrait, Now, How to help you, a page on a shelf, or a day of the
/// journal. Kumo writes every page; the app only reads them.
public struct MemoryPage: Sendable, Equatable, Identifiable {
    public let address: PageAddress
    public let title: String
    /// Its shelf (`people`, `goals`, `projects`, `places`, `topics`, `chapters`, `journal`), or
    /// `portrait`, `now` or `helping-you` for the three pages always in mind.
    public let shelf: String
    /// Other names Kumo knows it by.
    public let aliases: [String]
    /// The related pages, in Kumo's order.
    public let links: [MemoryLink]
    /// What the page is now, in a line Kumo keeps current.
    public let gist: String?
    public let changedAt: Date?
    /// The page as Kumo wrote it, in Markdown: the present first, then *Earlier* with dates.
    public let markdown: String
    /// The photos the page keeps with its story, each where the Markdown shows it.
    public let photos: [MemoryPhoto]
    /// On a chapter's page: when it began and ended, when Kumo noticed it, and what it drew on.
    public let chapter: ChapterFacts?

    public var id: PageAddress { address }

    public init(
        address: PageAddress, title: String, shelf: String, aliases: [String] = [],
        links: [MemoryLink] = [], gist: String? = nil, changedAt: Date? = nil, markdown: String,
        photos: [MemoryPhoto] = [], chapter: ChapterFacts? = nil
    ) {
        self.address = address
        self.title = title
        self.shelf = shelf
        self.aliases = aliases
        self.links = links
        self.gist = gist
        self.changedAt = changedAt
        self.markdown = markdown
        self.photos = photos
        self.chapter = chapter
    }

    /// A page as the server sends it, links named and photos with it.
    public init(_ wire: Wire.MemoryPage) {
        let chapter = wire.shelf == .chapters ? wire.began.flatMap { LocalTime($0.rawValue) } : nil
        self.init(
            address: PageAddress(wire.address), title: wire.title, shelf: wire.shelf.rawValue,
            aliases: wire.aliases,
            links: wire.links.map {
                MemoryLink(address: PageAddress($0.address), title: $0.title, aliases: $0.aliases)
            },
            gist: wire.gist, changedAt: wire.changedAt, markdown: wire.markdown,
            photos: wire.photos.map(MemoryPhoto.init),
            chapter: chapter.map { began in
                ChapterFacts(
                    began: began, ended: wire.ended.flatMap { LocalTime($0.rawValue) },
                    noticed: wire.noticed.flatMap { LocalTime($0.rawValue) },
                    drawnFrom: wire.drawnFrom.map {
                        ChapterFacts.DrawnFrom(journalDays: $0.journalDays, photos: $0.photos)
                    })
            })
    }
}

/// A photo a page keeps with its story: the image's source as the Markdown has it, and its name
/// in memory, to fetch its bytes by. They never change.
public struct MemoryPhoto: Sendable, Hashable {
    public let source: String
    public let name: String
    public let width: Int?
    public let height: Int?

    public init(source: String, name: String, width: Int? = nil, height: Int? = nil) {
        self.source = source
        self.name = name
        self.width = width
        self.height = height
    }

    init(_ wire: Wire.MemoryPhoto) {
        self.init(source: wire.source, name: wire.name, width: wire.width, height: wire.height)
    }
}

/// A page another links to, as it is now: its name, and the other names it goes by, for finding
/// where the words mention it.
public struct MemoryLink: Sendable, Hashable {
    public let address: PageAddress
    public let title: String
    public let aliases: [String]

    public init(address: PageAddress, title: String, aliases: [String] = []) {
        self.address = address
        self.title = title
        self.aliases = aliases
    }
}

/// A chapter of your life that Kumo noticed and named, such as "Florence with Mira", as the
/// Library's row shows it. The chapter itself is a page on the `chapters` shelf.
public struct Chapter: Sendable, Equatable, Identifiable {
    public let address: PageAddress
    public let title: String
    public let gist: String?
    public let began: LocalTime
    /// The day it ended; `nil` while it's still going.
    public let ended: LocalTime?
    /// The first photo its story shows.
    public let cover: MemoryPhoto?
    public let changedAt: Date?

    public var id: PageAddress { address }
    public var isGoing: Bool { ended == nil }

    public init(
        address: PageAddress, title: String, gist: String? = nil, began: LocalTime,
        ended: LocalTime? = nil, cover: MemoryPhoto? = nil, changedAt: Date? = nil
    ) {
        self.address = address
        self.title = title
        self.gist = gist
        self.began = began
        self.ended = ended
        self.cover = cover
        self.changedAt = changedAt
    }

    /// A chapter as the server sends it; one with no day it began can't sit on a timeline.
    public init?(_ wire: Wire.Chapter) {
        guard let began = wire.began.flatMap({ LocalTime($0.rawValue) }) else { return nil }
        self.init(
            address: PageAddress(wire.address), title: wire.title, gist: wire.gist, began: began,
            ended: wire.ended.flatMap { LocalTime($0.rawValue) },
            cover: wire.cover.map(MemoryPhoto.init),
            changedAt: wire.changedAt)
    }
}

/// What a chapter's page says about the chapter: when, when Kumo noticed it, and what it drew on.
public struct ChapterFacts: Sendable, Equatable {
    public let began: LocalTime
    public let ended: LocalTime?
    /// The day Kumo first wrote it; `nil` for a chapter that came from outside.
    public let noticed: LocalTime?
    /// What it drew on, as the server counted it; absent until the server counts it.
    public let drawnFrom: DrawnFrom?

    public struct DrawnFrom: Sendable, Equatable {
        public let journalDays: Int
        public let photos: Int
        public init(journalDays: Int, photos: Int) {
            self.journalDays = journalDays
            self.photos = photos
        }
    }

    public init(
        began: LocalTime, ended: LocalTime? = nil, noticed: LocalTime? = nil,
        drawnFrom: DrawnFrom? = nil
    ) {
        self.began = began
        self.ended = ended
        self.noticed = noticed
        self.drawnFrom = drawnFrom
    }
}

/// Something Kumo learnt about you, in its own words to you, with when and the page it keeps it
/// on.
public struct LearntLine: Sendable, Hashable, Identifiable {
    public let id: String
    public let text: String
    public let at: Date
    public let address: PageAddress?

    public init(id: String, text: String, at: Date, address: PageAddress?) {
        self.id = id
        self.text = text
        self.at = at
        self.address = address
    }

    public init(_ wire: Wire.Learnt) {
        self.init(
            id: wire.id, text: wire.text, at: wire.at, address: wire.address.map(PageAddress.init))
    }
}

/// A shelf and how many pages are on it.
public struct Shelf: Sendable, Equatable, Identifiable {
    public let shelf: String
    public let count: Int
    public var id: String { shelf }

    public init(shelf: String, count: Int) {
        self.shelf = shelf
        self.count = count
    }
}

/// One update to a page, as its Markdown before and after.
public struct PageChange: Sendable, Equatable {
    public let change: String
    public let address: PageAddress
    public let title: String
    public let at: Date
    /// The page before, or `nil` when the update created it.
    public let before: String?
    /// The page after, or `nil` when the update deleted it.
    public let after: String?

    public init(
        change: String, address: PageAddress, title: String, at: Date, before: String?,
        after: String?
    ) {
        self.change = change
        self.address = address
        self.title = title
        self.at = at
        self.before = before
        self.after = after
    }

    /// A change as the server sends it: no words before means it made the page, none after that
    /// it took the page away.
    public init(_ wire: Wire.MemoryChangeDetail, change: String) {
        self.init(
            change: change, address: PageAddress(wire.address), title: wire.title, at: wire.at,
            before: wire.before.isEmpty ? nil : wire.before,
            after: wire.after.isEmpty ? nil : wire.after)
    }

    /// The present as the page now reads: everything above its *Earlier* section.
    public var present: String { Self.split(after ?? "").present }

    /// The lines that moved into *Earlier* with this update.
    public var movedToEarlier: [String] {
        let old = Set(Self.split(before ?? "").earlier)
        return Self.split(after ?? "").earlier.filter { !old.contains($0) }
    }

    /// A page's Markdown, cut at its `## Earlier` heading.
    static func split(_ markdown: String) -> (present: String, earlier: [String]) {
        var present: [Substring] = []
        var earlier: [String] = []
        var inEarlier = false
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.trimmingCharacters(in: .whitespaces).lowercased() == "## earlier" {
                inEarlier = true
            } else if inEarlier {
                let item = line.trimmingCharacters(in: .whitespaces)
                if !item.isEmpty { earlier.append(item) }
            } else {
                present.append(line)
            }
        }
        return (
            present.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
            earlier
        )
    }
}

extension PageSummary {
    /// A page as a shelf lists it; `circle` from the person it's about, on the People shelf.
    public init(_ ref: Wire.PageRef, circle: String? = nil) {
        self.init(
            address: ref.address, title: ref.title, gist: ref.gist, circle: circle,
            changedAt: ref.changedAt)
    }
}
