import Foundation
import Observation

/// What the Library and *In mind* show of what Kumo knows. Read-only: Kumo writes every page, and
/// you see what it wrote and what it uses. A refresh that fails keeps what was shown. The pages'
/// lists are the store's, so they read offline; In mind, the chapters and what Kumo learnt are read
/// as the Library opens.
@MainActor
@Observable
public final class Memory {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(ItoProblem)
    }

    /// Portrait, Now and How to help you, in full.
    public private(set) var inMind: [MemoryPage] = []
    /// The chapters of your life Kumo noticed, those still going first.
    public private(set) var chapters: [Chapter] = []
    /// What Kumo learnt about you lately, newest first.
    public private(set) var learnt: [LearntLine] = []
    /// Each shelf, and how many pages it holds.
    public private(set) var shelves: [Shelf] = []
    public private(set) var load = Load.loading

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store
    /// Photos fetched while Ari runs, by name, up to a few dozen megabytes.
    @ObservationIgnored private let photos: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()
    /// Pages read while Ari runs, to show at once when one opens again.
    @ObservationIgnored private var kept: [PageAddress: MemoryPage] = [:]
    /// Each shelf's pages as last worked out, with what they came from: the Library reads them on
    /// every redraw, and grouping and sorting every page each time cost the whole list.
    @ObservationIgnored private var grouped: (key: PagesKey, shelves: [String: [PageSummary]])?

    private struct PagesKey: Equatable {
        let count: Int
        let newest: Date?
    }

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
    }

    /// Each shelf's pages, most recently changed first, from the store's list of pages.
    public var shelfPages: [String: [PageSummary]] {
        let pages = store.pages
        let key = PagesKey(count: pages.count, newest: pages.values.compactMap(\.changedAt).max())
        if let grouped, grouped.key == key { return grouped.shelves }
        let shelves = Dictionary(grouping: pages.values, by: { $0.shelf.rawValue })
            .mapValues { refs in
                refs.sorted {
                    ($0.changedAt ?? .distantPast, $0.address)
                        > ($1.changedAt ?? .distantPast, $1.address)
                }
                .map { PageSummary($0) }
            }
        grouped = (key, shelves)
        return shelves
    }

    /// Asks for In mind, the shelves, the chapters and what Kumo learnt together, then every
    /// shelf's pages, for a peek at what's on each and the device's search. Chapters or what Kumo
    /// learnt that fail keep what they had, and leave the rest of the Library showing.
    public func refresh() async {
        let ito = ito
        async let mind = ito.readInMind()
        async let counts = ito.listShelves()
        async let noticed = try? ito.listChapters()
        async let learning = try? ito.listLearnt()
        do {
            let read = try await (mind.pages, counts.shelves)
            inMind = read.0.map(page)
            shelves = read.1.map { Shelf(shelf: $0.shelf.rawValue, count: $0.pages) }
            load = .loaded
        } catch {
            if load != .loaded { load = .failed(ItoProblem(error)) }
            return
        }
        if let noticed = await noticed {
            // Those still going first, then the latest to end.
            chapters = noticed.chapters.compactMap(Chapter.init).sorted {
                ($0.ended?.rawValue ?? "~", $0.began.rawValue)
                    > ($1.ended?.rawValue ?? "~", $1.began.rawValue)
            }
        }
        if let learning = await learning {
            learnt = learning.learnt.map(LearntLine.init).sorted { $0.at > $1.at }
        }
        // A shelf that fails keeps what it had.
        let named = shelves.filter { $0.count > 0 }.map(\.shelf)
        await withTaskGroup(of: Wire.PagesRead?.self) { group in
            for shelf in named {
                group.addTask { try? await ito.listPages(shelf: Wire.Shelf(rawValue: shelf)) }
            }
            for await read in group {
                if let read { store.take(read) }
            }
        }
    }

    /// The pages on a shelf, asked for again.
    public func pages(on shelf: String) async throws(ItoProblem) -> [PageSummary] {
        let read = try await ito.listPages(shelf: Wire.Shelf(rawValue: shelf))
        store.take(read)
        return read.pages.map { PageSummary($0) }
    }

    public func page(_ address: PageAddress) async throws(ItoProblem) -> MemoryPage {
        let read = page(try await ito.readPage(address: address.rawValue))
        kept[address] = read
        return read
    }

    /// The page as it was the last time it opened while Ari runs, to show while it's asked for.
    public func keptPage(_ address: PageAddress) -> MemoryPage? {
        kept[address]
    }

    public func change(_ change: String) async throws(ItoProblem) -> PageChange {
        PageChange(try await ito.readChange(change: change), change: change)
    }

    /// A photo's bytes, kept once fetched: a photo in memory never changes under its name.
    public func photo(_ photo: MemoryPhoto) async -> Data? {
        let key = photo.name as NSString
        if let kept = photos.object(forKey: key) { return kept as Data }
        guard let data = try? await ito.readPhoto(name: photo.name) else { return nil }
        photos.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

    /// A page as the server sends it, its links named and its photos with it.
    private func page(_ wire: Wire.MemoryPage) -> MemoryPage {
        MemoryPage(wire)
    }
}
