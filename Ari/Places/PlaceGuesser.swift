import AriKit
import CoreLocation
import MapKit

/// The phone's guesses at the names of places you haven't named: for each place that matters (not
/// home, an hour or more there in all, or two or more visits), the nearest point of interest in
/// Apple's map data, looked up in the background about once a second and sent to your server,
/// which keeps it as a guess for you to confirm. The box can't ask MapKit; the phone can.
@MainActor
final class PlaceGuesser {
    static let shared = PlaceGuesser()

    private var running: Task<Void, Never>?
    /// The server has no guesses: an older one. Nothing more to send while this runs.
    private var unsupported = false
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Looks up the places that want a guess among those loaded, unless a run is going already.
    /// Looks up the phone's map for unnamed places that matter, about one a second, and sends each
    /// guess for you to confirm: not home, with an hour or more there or two visits.
    func guess(_ all: [Wire.Place], with ito: Ito) {
        guard running == nil, !unsupported else { return }
        let tried = tried
        let wanted = all.filter {
            $0.name == nil && $0.guess == nil && !$0.home && ($0.hours >= 1 || $0.visits >= 2)
                && !tried.contains($0.id)
        }
        guard !wanted.isEmpty else { return }
        running = Task { [weak self] in
            for place in wanted.prefix(60) {
                guard !Task.isCancelled, let self, !self.unsupported else { break }
                if let guess = await Self.nearest(to: place) {
                    do throws(ItoProblem) {
                        _ = try await ito.guessPlace(guess, place: place.id)
                    } catch {
                        if error.status == 404, error.problem == nil {
                            // No route for it at all: a server from before guesses.
                            self.unsupported = true
                            break
                        }
                        if error.isTemporary {
                            // Offline or the box is away: try this one again another time.
                            try? await Task.sleep(for: .seconds(1))
                            continue
                        }
                    }
                }
                self.remember(place.id)
                // About one a second, as Apple asks of MapKit's searches.
                try? await Task.sleep(for: .seconds(1))
            }
            self?.running = nil
        }
    }

    /// The point of interest nearest a place's centre, within its spread.
    static func nearest(to place: Wire.Place) async -> Wire.PlaceGuess? {
        let centre = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        let radius = min(max(Double(place.radius), 40), 150)
        let request = MKLocalPointsOfInterestRequest(center: centre, radius: radius)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }
        let here = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let nearest = response.mapItems
            .compactMap { item -> (name: String, item: MKMapItem, metres: Double)? in
                guard let name = item.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty
                else { return nil }
                return (name, item, item.location.distance(from: here))
            }
            .min { $0.metres < $1.metres }
        guard let nearest, nearest.metres <= 5000 else { return nil }
        let category = nearest.item.pointOfInterestCategory?.rawValue
            .replacingOccurrences(of: "MKPOICategory", with: "")
        return Wire.PlaceGuess(
            name: String(nearest.name.prefix(120)),
            category: category.map { String($0.prefix(64)) },
            metres: Int(nearest.metres.rounded()))
    }

    /// The places already looked up, so each is asked once.
    private var tried: Set<String> {
        Set(defaults.stringArray(forKey: Keys.tried) ?? [])
    }

    private func remember(_ id: String) {
        var list = defaults.stringArray(forKey: Keys.tried) ?? []
        list.append(id)
        // A few hundred is plenty; the oldest go first.
        defaults.set(Array(list.suffix(800)), forKey: Keys.tried)
    }

    private enum Keys {
        static let tried = "placeGuessesTried"
    }
}
