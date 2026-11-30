import Foundation
import Observation

/// Your people, grouped by circle in your order, each person's page, and their Contacts photos.
/// Circles' order is yours to change; nothing else here writes. What was shown last time shows at
/// once, from the copy kept on the device.
@MainActor
@Observable
public final class LifePeople {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(RequestError)
    }

    public private(set) var people: People?
    public private(set) var pages: [PersonID: PersonPage] = [:]
    public private(set) var load = Load.loading

    @ObservationIgnored private let client: ItoClient
    private let photos: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    public init(client: ItoClient) {
        self.client = client
    }

    /// Shows the people kept on the device last time, read away from the main thread, unless the
    /// server has answered since.
    public func restore() async {
        let kept: People? = await client.kept("/v0/people")
        guard let kept, people == nil else { return }
        people = kept
        load = .loaded
    }

    public func refresh() async {
        do {
            people = try await client.people()
            load = .loaded
        } catch {
            if load != .loaded { load = .failed(error) }
        }
    }

    /// Someone in the list, by id.
    public func summary(_ id: PersonID) -> PersonSummary? {
        people?.circles.lazy.flatMap(\.people).first { $0.id == id }
    }

    @discardableResult
    public func page(_ id: PersonID) async throws(RequestError) -> PersonPage {
        if pages[id] == nil {
            let kept: PersonPage? = await client.kept("/v0/people/\(id.rawValue)")
            if pages[id] == nil { pages[id] = kept }
        }
        let page = try await client.person(id)
        pages[id] = page
        return page
    }

    /// Puts the circles in a new order, Others among them, and lists people by it at once. `false`
    /// if the box didn't take it, and the order goes back.
    public func reorder(_ names: [String], renaming: [String: String] = [:]) async -> Bool {
        guard let before = people else { return false }
        let byName = Dictionary(
            before.circles.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let reordered = names.map { name in
            byName[renaming[name] ?? name].map {
                PeopleCircle(name: name, others: $0.others, people: $0.people)
            } ?? PeopleCircle(name: name, people: [])
        }
        people = People(circles: reordered, count: before.count, linked: before.linked)
        let change = CircleOrderChange(
            circles: names.map { CircleOrderChange.Circle(name: $0, was: renaming[$0]) })
        do {
            _ = try await client.changeCircles(change)
            await refresh()
            return true
        } catch {
            people = before
            return false
        }
    }

    /// A Contacts photo's bytes, kept once fetched: a photo never changes under its name.
    public func photo(_ name: PhotoName) async -> Data? {
        let key = name.rawValue as NSString
        if let kept = photos.object(forKey: key) { return kept as Data }
        guard let data = try? await client.personPhoto(name) else { return nil }
        photos.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }
}
