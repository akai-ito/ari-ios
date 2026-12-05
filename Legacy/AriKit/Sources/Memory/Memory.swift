import Foundation
import Observation

/// What the Library's Memory and *In mind* show of what Ari knows. Read-only: Ari writes every
/// page, and you see what it wrote and what it uses. A refresh that fails keeps what was shown, and
/// what was shown last time shows at once, from the copy kept on the device.
@MainActor
@Observable
public final class Memory {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(RequestError)
    }

    /// Portrait, Now and How to help you, in full.
    public private(set) var inMind: [MemoryPage] = []
    /// The chapters of your life Kumo noticed, those still going first.
    public private(set) var chapters: [Chapter] = []
    /// What Kumo learnt about you lately, newest first.
    public private(set) var learnt: [LearntLine] = []
    public private(set) var shelves: [Shelf] = []
    /// Each shelf's pages, most recently changed first, as of the last refresh.
    public private(set) var shelfPages: [String: [PageSummary]] = [:]
    public private(set) var load = Load.loading

    @ObservationIgnored private let client: ItoClient
    /// Photos fetched while Ari runs, by name, up to a few dozen megabytes.
    private let photos: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    public init(client: ItoClient) {
        self.client = client
    }

    /// Shows the Library kept on the device last time, unless the server has answered since. Its
    /// files, one for each shelf and four more, are read away from the main thread: reading them
    /// as the app opened held up its first frames.
    public func restore() async {
        guard let kept = await Self.kept(client) else { return }
        guard load != .loaded else { return }
        inMind = kept.mind.pages
        shelves = kept.counts.shelves
        load = .loaded
        if chapters.isEmpty { chapters = kept.chapters?.chapters ?? [] }
        if learnt.isEmpty { learnt = kept.learnt?.lines ?? [] }
        for (shelf, pages) in kept.pages where shelfPages[shelf] == nil {
            shelfPages[shelf] = pages
        }
    }

    private struct Kept: Sendable {
        let mind: MemoryPages
        let counts: ShelfList
        let chapters: ChapterList?
        let learnt: LearntLines?
        let pages: [String: [PageSummary]]
    }

    @concurrent
    private static func kept(_ client: ItoClient) async -> Kept? {
        guard let copies = client.copies,
            let mind = copies.value(MemoryPages.self, ItoClient.Kept.inMind),
            let counts = copies.value(ShelfList.self, ItoClient.Kept.shelves)
        else { return nil }
        var pages: [String: [PageSummary]] = [:]
        for shelf in counts.shelves.map(\.shelf) {
            pages[shelf] = copies.value(PageList.self, ItoClient.Kept.pages(on: shelf))?.pages
        }
        return Kept(
            mind: mind, counts: counts,
            chapters: copies.value(ChapterList.self, ItoClient.Kept.chapters),
            learnt: copies.value(LearntLines.self, ItoClient.Kept.learnt), pages: pages)
    }

    /// Asks for In mind, the shelves, the chapters and what Kumo learnt together. Chapters or what
    /// Kumo learnt that fail keep what they had, and leave the rest of the Library showing.
    public func refresh() async {
        async let mind = client.inMind()
        async let counts = client.shelves()
        async let noticed = try? client.chapters()
        async let learning = try? client.learnt()
        do {
            (inMind, shelves) = try await (mind.pages, counts.shelves)
            load = .loaded
        } catch {
            if load != .loaded { load = .failed(RequestError(error)) }
            return
        }
        if let noticed = await noticed { chapters = noticed.chapters }
        if let learning = await learning { learnt = learning.lines }
        // Every shelf's pages, for a peek at what's on each. A shelf that fails keeps what it had.
        let client = client
        await withTaskGroup(of: (String, [PageSummary]?).self) { group in
            for shelf in shelves.map(\.shelf) {
                group.addTask { (shelf, try? await client.pages(on: shelf).pages) }
            }
            for await (shelf, pages) in group {
                if let pages { shelfPages[shelf] = pages }
            }
        }
    }

    public func pages(on shelf: String) async throws(RequestError) -> [PageSummary] {
        try await client.pages(on: shelf).pages
    }

    public func page(_ address: PageAddress) async throws(RequestError) -> MemoryPage {
        try await client.page(address)
    }

    /// The page as it was kept the last time it opened, to show while it's asked for.
    public func keptPage(_ address: PageAddress) async -> MemoryPage? {
        await client.kept(ItoClient.Kept.page(address))
    }

    public func change(_ change: String) async throws(RequestError) -> PageChange {
        try await client.change(change)
    }

    /// A photo's bytes, kept once fetched: a photo in memory never changes under its name.
    public func photo(_ photo: MemoryPhoto) async -> Data? {
        let key = photo.name as NSString
        if let kept = photos.object(forKey: key) { return kept as Data }
        // Kept on the device once fetched, as photos never change: no need to ask again.
        var data = await client.keptBytes(ItoClient.Kept.photo(photo.name))
        if data == nil { data = try? await client.memoryPhoto(photo.name) }
        guard let data else { return nil }
        photos.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

}
