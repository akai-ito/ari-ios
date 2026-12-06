import Foundation
import Observation

/// Your people, grouped by circle in your order, each person's page, and their Contacts photos.
/// Circles' order is yours to change; nothing else here writes. A refresh that fails keeps what
/// was shown.
@MainActor
@Observable
public final class LifePeople {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(ItoProblem)
    }

    public private(set) var people: People?
    public private(set) var pages: [PersonID: PersonPage] = [:]
    public private(set) var load = Load.loading

    @ObservationIgnored private let ito: Ito
    private let photos: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    public init(ito: Ito) {
        self.ito = ito
    }

    public func refresh() async {
        do throws(ItoProblem) {
            people = People(try await ito.listPeople())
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
    public func page(_ id: PersonID) async throws(ItoProblem) -> PersonPage {
        let page = PersonPage(try await ito.readPerson(person: id.rawValue))
        pages[id] = page
        return page
    }

    /// Puts the circles in a new order, Others among them, and lists people by it at once. `false`
    /// if the server didn't take it, and the order goes back.
    public func reorder(_ names: [String]) async -> Bool {
        guard let before = people else { return false }
        let byName = Dictionary(
            before.circles.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        let reordered = names.map { name in
            byName[name] ?? PeopleCircle(name: name, people: [])
        }
        people = People(circles: reordered, count: before.count, linked: before.linked)
        do throws(ItoProblem) {
            _ = try await ito.orderCircles(Wire.CircleOrderEdit(circles: names))
            await refresh()
            return true
        } catch {
            people = before
            return false
        }
    }

    /// A Contacts photo's bytes, kept once fetched: a photo never changes under its card.
    public func photo(_ name: PhotoName) async -> Data? {
        let key = name.rawValue as NSString
        if let kept = photos.object(forKey: key) { return kept as Data }
        guard let data = try? await ito.contactPhoto(contact: name.rawValue) else { return nil }
        photos.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }
}
