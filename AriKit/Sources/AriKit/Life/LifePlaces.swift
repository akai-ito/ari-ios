import Foundation
import Observation

/// What Life shows of your places: the places and heat for a range, a day's thread and trail, the
/// trips away and each place's page. Read-only but for naming a place or saying it isn't one. A
/// refresh that fails keeps what was shown; offline, a range shows the places the store kept that
/// were visited in it until the server answers.
@MainActor
@Observable
public final class LifePlaces {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(ItoProblem)
    }

    public private(set) var places: [DayRange: [Place]] = [:]
    public private(set) var heats: [DayRange: Heat] = [:]
    public private(set) var days: [String: PlaceDay] = [:]
    public private(set) var trails: [String: DayTrail] = [:]
    public private(set) var trips: [AwayTrip] = []
    public private(set) var pages: [PlaceID: PlacePage] = [:]
    /// How each range's places last loaded, so a screen can say why it's empty.
    public private(set) var loads: [DayRange: Load] = [:]
    /// Places you said aren't places, while this runs.
    public private(set) var dropped: Set<PlaceID> = []
    /// Every place the server sent while this runs, as it sent it, for the phone to guess the
    /// names of those that matter.
    @ObservationIgnored public private(set) var sent: [String: Wire.Place] = [:]

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
    }

    /// The places for a range, ranked by hours, and their heat.
    public func refresh(_ range: DayRange) async {
        if places[range] == nil { places[range] = kept(in: range) }
        // The server scales the glow by the range's length: a week, a month, a year.
        async let heat = try? ito.readHeat(
            start: Day(rawValue: range.from), end: Day(rawValue: range.to),
            precision: range.zoom.precision)
        do throws(ItoProblem) {
            let read = try await ito.listPlaces(
                start: Wire.DayText(rawValue: range.from), end: Wire.DayText(rawValue: range.to))
            places[range] = shown(read.places)
            for place in read.places { sent[place.id] = place }
            loads[range] = .loaded
        } catch {
            if loads[range] != .loaded { loads[range] = .failed(error) }
        }
        if let heat = await heat { heats[range] = Heat(heat) }
    }

    /// A day's thread of places and its trail.
    public func refresh(day: String) async {
        let ito = ito
        async let trail = try? ito.readTrail(day: Day(rawValue: day))
        if let thread = try? await ito.dayThread(day: Day(rawValue: day)) {
            days[day] = PlaceDay(thread)
        } else if days[day] == nil, store.hasRead(.visit) || !store.visits.isEmpty {
            // Offline: the day's visits the store kept, as a thread without its moves.
            days[day] = keptDay(day)
        }
        if let trail = await trail { trails[day] = DayTrail(trail) }
    }

    /// Several days' threads at once, for the week's sheet.
    public func refresh(days list: [String]) async {
        let ito = ito
        await withTaskGroup(of: (String, Wire.DayThread?).self) { group in
            for day in list {
                group.addTask { (day, try? await ito.dayThread(day: Day(rawValue: day))) }
            }
            for await (day, thread) in group {
                if let thread { days[day] = PlaceDay(thread) }
            }
        }
    }

    /// The trips that touch a range, newest first.
    public func refreshTrips(from: String? = nil, to: String? = nil) async {
        let today = LifeCalendar.day(.now)
        let start = Day(rawValue: from ?? LifeCalendar.adding(-3650, to: today))
        let end = Day(rawValue: to ?? today)
        if let read = try? await ito.listTrips(start: start, end: end) {
            trips = read.trips.map(AwayTrip.init).sorted { $0.from > $1.from }
        }
    }

    /// A place's page, with every visit.
    @discardableResult
    public func page(_ id: PlaceID) async throws(ItoProblem) -> PlacePage {
        let page = PlacePage(try await ito.placePage(place: id.rawValue))
        pages[id] = page
        return page
    }

    /// Names a place, at once on screen; `false` if the server didn't take it.
    public func rename(_ id: PlaceID, to name: String) async -> Bool {
        (try? await edit(id, Wire.PlaceEdit(name: name, notAPlace: false))) != nil
    }

    /// Changes a place's name, its kind or whether it's your home, shown once the server takes it.
    /// Your one home moves when another place becomes it, so every range is asked again.
    public func edit(_ id: PlaceID, _ edit: Wire.PlaceEdit) async throws(ItoProblem) {
        let place = try await ito.editPlace(edit, place: id.rawValue)
        sent[place.id] = place
        take(Place(place, here: here(id)))
        if edit.home != nil {
            for range in places.keys { await refresh(range) }
        }
    }

    /// Splits off the visits that were really at another place, with its name if you gave one.
    /// Both places show as the server now has them, and the page is asked again.
    public func split(_ id: PlaceID, visits: [String], name: String?) async throws(ItoProblem) {
        let split = try await ito.splitPlace(
            Wire.PlaceSplit(visits: visits, name: name), place: id.rawValue)
        for place in [split.place, split.split] { sent[place.id] = place }
        take(Place(split.place, here: here(id)))
        let other = Place(split.split, here: here(PlaceID(split.split.id)))
        for (range, list) in places where list.contains(where: { $0.id == id }) {
            places[range] = (list + [other]).sorted { $0.hours > $1.hours }
        }
        _ = try? await page(id)
    }

    /// Moves a visit to the place it was really at, or with `nil` to a new place at its own spot,
    /// then asks for the page it left again.
    public func move(visit: String, from id: PlaceID, to place: PlaceID?) async throws(ItoProblem) {
        _ = try await ito.moveVisit(Wire.VisitEdit(place: place?.rawValue), visit: visit)
        _ = try? await page(id)
        if let place, pages[place] != nil { _ = try? await page(place) }
    }

    /// "Not a place": it leaves your places, and later visits there stay unnamed and unasked.
    public func notAPlace(_ id: PlaceID) async -> Bool {
        let edit = Wire.PlaceEdit(notAPlace: true)
        guard (try? await ito.editPlace(edit, place: id.rawValue)) != nil else { return false }
        dropped.insert(id)
        for (range, list) in places { places[range] = list.filter { $0.id != id } }
        return true
    }

    /// Every place loaded, once each, ranked by hours.
    public var all: [Place] {
        var seen: Set<PlaceID> = []
        return places.values.flatMap(\.self).sorted { $0.hours > $1.hours }
            .filter { seen.insert($0.id).inserted && !dropped.contains($0.id) }
    }

    /// Where home is: the place of kind home with the most hours in anything loaded.
    public var home: Place? {
        places.values.flatMap(\.self).filter { $0.kind == .home }.max { $0.hours < $1.hours }
    }

    // MARK: - Reading what the server sent

    private func shown(_ list: [Wire.Place]) -> [Place] {
        let open = Set(store.visits.values.filter { $0.departedAt == nil }.compactMap(\.place))
        return list.map { Place($0, here: open.contains($0.id)) }
            .filter { !dropped.contains($0.id) }
            .sorted { $0.hours > $1.hours }
    }

    private func here(_ id: PlaceID) -> Bool {
        store.visits.values.contains { $0.place == id.rawValue && $0.departedAt == nil }
    }

    /// The places the store kept that were visited in a range, until the server answers.
    private func kept(in range: DayRange) -> [Place]? {
        guard !store.places.isEmpty, let start = LifeCalendar.date(range.from),
            let last = LifeCalendar.date(range.to)
        else { return nil }
        let end = last.addingTimeInterval(24 * 3600)
        return shown(
            store.places.values.filter { place in
                (place.firstVisit ?? .distantPast) < end
                    && (place.lastVisit ?? .distantFuture) >= start
            })
    }

    /// A day's visits as the store kept them, in order.
    private func keptDay(_ day: String) -> PlaceDay? {
        guard let start = LifeCalendar.date(day) else { return nil }
        let end = start.addingTimeInterval(24 * 3600)
        let visits = store.visits.values
            .filter { $0.arrivedAt < end && ($0.departedAt ?? .distantFuture) > start }
            .sorted { $0.arrivedAt < $1.arrivedAt }
        guard !visits.isEmpty else { return nil }
        return PlaceDay(
            day: day,
            items: visits.map { visit in
                .stop(PlaceStop(visit: visit, place: visit.place.flatMap { store.places[$0] }))
            })
    }

    private func take(_ place: Place) {
        for (range, list) in places {
            places[range] = list.map { $0.id == place.id ? place : $0 }
        }
        if let page = pages[place.id] {
            pages[place.id] = page.with(place)
        }
    }
}
