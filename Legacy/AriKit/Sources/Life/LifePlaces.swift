import Foundation
import Observation

/// What Life shows of your places: the places and heat for a range, a day's thread and trail, the
/// trips away and each place's page. Read-only but for naming a place or saying it isn't one.
/// Each answer is kept on the device and shows at once next time; a refresh that fails keeps what
/// was shown.
@MainActor
@Observable
public final class LifePlaces {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(RequestError)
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

    @ObservationIgnored private let client: ItoClient

    public init(client: ItoClient) {
        self.client = client
    }

    /// The places for a range, ranked by true hours, and their heat.
    public func refresh(_ range: DayRange) async {
        if places[range] == nil {
            // Read away from the main thread: a year of places is a big file.
            let kept = await client.keptPlaces(from: range.from, to: range.to)?.places
            if places[range] == nil { places[range] = kept }
            if heats[range] == nil { heats[range] = await client.keptHeat(range) }
        }
        // The server scales the glow by the range's length: a week, a month, a year.
        async let heat = try? client.heat(
            from: range.from, to: range.to, precision: range.zoom.precision)
        do {
            places[range] = try await client.places(from: range.from, to: range.to).places
            loads[range] = .loaded
        } catch {
            if loads[range] != .loaded { loads[range] = .failed(error) }
        }
        if let heat = await heat { heats[range] = heat }
    }

    /// A day's thread of places and its trail.
    public func refresh(day: String) async {
        if days[day] == nil {
            let kept: PlaceDay? = await client.kept("/v0/location/days/\(day)")
            if days[day] == nil { days[day] = kept }
        }
        async let trail = try? client.dayTrail(day)
        if let thread = try? await client.placeDay(day) { days[day] = thread }
        if let trail = await trail { trails[day] = trail }
    }

    /// Several days' threads at once, for the week's sheet.
    public func refresh(days list: [String]) async {
        let client = client
        await withTaskGroup(of: (String, PlaceDay?).self) { group in
            for day in list {
                group.addTask { (day, try? await client.placeDay(day)) }
            }
            for await (day, thread) in group {
                if let thread { days[day] = thread }
            }
        }
    }

    /// The trips that touch a range, newest first.
    public func refreshTrips(from: String? = nil, to: String? = nil) async {
        if let answer = try? await client.trips(from: from, to: to) { trips = answer.trips }
    }

    /// A place's page, with every visit.
    @discardableResult
    public func page(_ id: PlaceID) async throws(RequestError) -> PlacePage {
        let page = try await client.place(id)
        pages[id] = page
        return page
    }

    /// Names a place, at once on screen; `false` if the box didn't take it.
    public func rename(_ id: PlaceID, to name: String) async -> Bool {
        guard let place = try? await client.changePlace(id, PlaceChange(name: name)) else {
            return false
        }
        take(place)
        return true
    }

    /// "Not a place": it leaves your places, and later visits there stay unnamed and unasked.
    public func notAPlace(_ id: PlaceID) async -> Bool {
        guard (try? await client.changePlace(id, PlaceChange(notAPlace: true))) != nil else {
            return false
        }
        dropped.insert(id)
        for (range, list) in places { places[range] = list.filter { $0.id != id } }
        return true
    }

    /// Every place loaded, once each, ranked by true hours.
    public var all: [Place] {
        var seen: Set<PlaceID> = []
        return places.values.flatMap(\.self).sorted { $0.hours > $1.hours }
            .filter { seen.insert($0.id).inserted && !dropped.contains($0.id) }
    }

    /// Gives the phone's guess at a place's name; the place comes back with it, or as it is if it
    /// was named meanwhile.
    public func guess(_ id: PlaceID, _ guess: PlaceGuess) async throws(RequestError) {
        take(try await client.guessPlace(id, guess))
    }

    /// Where home is: the place of kind home with the most hours in anything loaded.
    public var home: Place? {
        places.values.flatMap(\.self).filter { $0.kind == .home }.max { $0.hours < $1.hours }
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
