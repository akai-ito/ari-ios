import AriKit
import MapKit
import SwiftUI

/// What a Life map shows: where to look, the heat, a day's trail, its stops, names, the place you
/// opened and Kumo where you are.
struct MapScene: Equatable {
    struct Label: Identifiable, Equatable {
        var id: String { "\(text)@\(coordinate.latitude),\(coordinate.longitude)" }
        let text: String
        let coordinate: CLLocationCoordinate2D
        var below = true
        var strong = false

        static func == (a: Label, b: Label) -> Bool {
            a.text == b.text && MapScene.same(a.coordinate, b.coordinate) && a.below == b.below
                && a.strong == b.strong
        }
    }

    struct Glow: Identifiable, Equatable {
        let id: String
        let coordinate: CLLocationCoordinate2D
        /// From 0 to 1.
        let weight: Double
        /// Its size in degrees of longitude, so it grows as you zoom in; `nil` for a fixed size.
        var width: Double?

        static func == (a: Glow, b: Glow) -> Bool {
            a.id == b.id && MapScene.same(a.coordinate, b.coordinate) && a.weight == b.weight
                && a.width == b.width
        }
    }

    var region: MKCoordinateRegion
    /// The year: the world as a globe.
    var globe = false
    var glows: [Glow] = []
    var trail: [CLLocationCoordinate2D] = []
    /// Ways drawn faint: the routes to a place, or the flights out from home.
    var faint: [[CLLocationCoordinate2D]] = []
    var stops: [CLLocationCoordinate2D] = []
    var labels: [Label] = []
    var selected: CLLocationCoordinate2D?
    var kumo: CLLocationCoordinate2D?
    var kumoMood: FaceMood = .calm
    var kumoSize: CGFloat = 40

    static func == (a: MapScene, b: MapScene) -> Bool {
        same(a.region.center, b.region.center)
            && a.region.span.latitudeDelta == b.region.span.latitudeDelta
            && a.region.span.longitudeDelta == b.region.span.longitudeDelta && a.globe == b.globe
            && a.glows == b.glows && same(a.trail, b.trail) && a.labels == b.labels
            && same(a.kumo, b.kumo) && same(a.selected, b.selected) && same(a.stops, b.stops)
            && a.faint.count == b.faint.count && zip(a.faint, b.faint).allSatisfy { same($0, $1) }
    }

    static func same(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Bool {
        a.latitude == b.latitude && a.longitude == b.longitude
    }

    static func same(_ a: CLLocationCoordinate2D?, _ b: CLLocationCoordinate2D?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): same(a, b)
        default: false
        }
    }

    static func same(_ a: [CLLocationCoordinate2D], _ b: [CLLocationCoordinate2D]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { same($0, $1) }
    }
}

extension MapScene.Glow {
    /// A heat cell as a glow, as wide as its cell and a little more, so neighbours run together.
    init(_ cell: HeatCell) {
        self.init(
            id: cell.cell, coordinate: .init(latitude: cell.latitude, longitude: cell.longitude),
            weight: cell.glow, width: (cell.east - cell.west) * 1.1)
    }
}

extension MKCoordinateRegion {
    /// A region around points, padded, never smaller than a few streets.
    static func around(_ points: [CLLocationCoordinate2D], pad: Double = 1.5, least: Double = 0.012)
        -> MKCoordinateRegion?
    {
        guard let first = points.first else { return nil }
        var (south, north, west, east) = (
            first.latitude, first.latitude, first.longitude, first.longitude
        )
        for p in points {
            south = min(south, p.latitude)
            north = max(north, p.latitude)
            west = min(west, p.longitude)
            east = max(east, p.longitude)
        }
        return MKCoordinateRegion(
            center: .init(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: .init(
                latitudeDelta: max((north - south) * pad, least),
                longitudeDelta: max((east - west) * pad, least * 1.6)))
    }
}

/// A muted, dark MapKit map with Life's marks over it. The year turns it into a globe.
struct LifeMapView: View {
    let scene: MapScene
    var interactive = true

    @State private var position: MapCameraPosition = .automatic
    @State private var lonSpan: Double = 0.1

    var body: some View {
        GeometryReader { geometry in
            let perDegree = geometry.size.width / max(lonSpan, 0.000_01)
            Map(position: $position, interactionModes: interactive ? .all : []) {
                ForEach(scene.glows) { glow in
                    Annotation("", coordinate: glow.coordinate, anchor: .center) {
                        GlowSpot(weight: glow.weight, side: side(glow, perDegree))
                    }
                    .annotationTitles(.hidden)
                }
                ForEach(Array(scene.faint.enumerated()), id: \.offset) { _, way in
                    MapPolyline(coordinates: way, contourStyle: scene.globe ? .geodesic : .straight)
                        .stroke(
                            Color.ariBone.opacity(scene.globe ? 0.7 : 0.4),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
                }
                if scene.trail.count > 1 {
                    MapPolyline(coordinates: scene.trail)
                        .stroke(
                            Color.ariBone.opacity(0.85),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 5.5]))
                }
                ForEach(Array(scene.stops.enumerated()), id: \.offset) { _, stop in
                    Annotation("", coordinate: stop, anchor: .center) { StopRing() }
                        .annotationTitles(.hidden)
                }
                if let selected = scene.selected {
                    Annotation("", coordinate: selected, anchor: .center) { SelectedRing() }
                        .annotationTitles(.hidden)
                }
                ForEach(scene.labels) { label in
                    Annotation("", coordinate: label.coordinate, anchor: .center) {
                        MapTag(label: label)
                    }
                    .annotationTitles(.hidden)
                }
                if let kumo = scene.kumo {
                    Annotation("", coordinate: kumo, anchor: .bottom) {
                        KumoOnMap(size: scene.kumoSize, mood: scene.kumoMood)
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(
                .standard(
                    elevation: scene.globe ? .realistic : .flat, emphasis: .muted,
                    pointsOfInterest: .excludingAll, showsTraffic: false)
            )
            .mapControlVisibility(.hidden)
            .overlay {
                // The globe's land comes in colour at that height: dimmed to sit with the rest.
                if scene.globe { Color.black.opacity(0.42).allowsHitTesting(false) }
            }
            .environment(\.colorScheme, .dark)
            .onMapCameraChange(frequency: .continuous) { context in
                lonSpan = context.region.span.longitudeDelta
            }
            .onAppear { place(scene) }
            .onChange(of: scene) { _, scene in withAnimation(.smooth) { place(scene) } }
        }
        .background(Color(red: 0.11, green: 0.115, blue: 0.13))
    }

    private func place(_ scene: MapScene) {
        lonSpan = scene.region.span.longitudeDelta
        if scene.globe {
            // Far enough out that MapKit draws the world as a globe.
            position = .camera(
                MapCamera(centerCoordinate: scene.region.center, distance: 22_000_000))
        } else {
            position = .region(scene.region)
        }
    }

    private func side(_ glow: MapScene.Glow, _ perDegree: Double) -> CGFloat {
        guard let width = glow.width, !scene.globe else {
            return 30 * (0.8 + 1.1 * glow.weight)
        }
        return min(max(CGFloat(width * perDegree), 14), 120)
    }
}

/// One warm glow: brightest in the middle, fading out.
struct GlowSpot: View {
    let weight: Double
    let side: CGFloat

    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        lampColor.opacity(0.25 + 0.6 * weight),
                        lampColor.opacity(0.08 + 0.2 * weight),
                        lampColor.opacity(0),
                    ], center: .center, startRadius: 0, endRadius: side / 2)
            )
            .frame(width: side, height: side)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }
}

/// A stop on the trail: a dark dot ringed in bone.
struct StopRing: View {
    var body: some View {
        ZStack {
            Circle().fill(Color.ariBackground).frame(width: 10, height: 10)
            Circle().stroke(Color.ariBone, lineWidth: 1.4).frame(width: 9, height: 9)
            Circle().fill(Color.ariBone).frame(width: 3.4, height: 3.4)
        }
    }
}

/// The place you opened, ringed twice.
struct SelectedRing: View {
    var body: some View {
        ZStack {
            Circle().stroke(Color.ariBone.opacity(0.35), lineWidth: 1).frame(width: 46, height: 46)
            Circle().stroke(Color.ariBone, lineWidth: 1.6).frame(width: 22, height: 22)
            Circle().fill(Color.ariBone).frame(width: 8, height: 8)
        }
    }
}

/// A name on the map, small, on a dark pill.
struct MapTag: View {
    let label: MapScene.Label

    var body: some View {
        Text(label.text)
            .font(label.strong ? .caption.weight(.semibold) : .caption2)
            .foregroundStyle(label.strong ? Color.ariText : Color.ariSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.ariBackground.opacity(0.72), in: Capsule())
            .fixedSize()
            .offset(y: label.below ? 15 : -15)
    }
}

/// A map in a rounded card.
struct MapCard: View {
    let scene: MapScene
    var height: CGFloat = 190

    var body: some View {
        LifeMapView(scene: scene, interactive: false)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.ariLine.opacity(0.6), lineWidth: 0.5)
            }
    }
}

extension CLLocationCoordinate2D {
    init(_ place: Place) { self.init(latitude: place.latitude, longitude: place.longitude) }
    init(_ stop: PlaceStop) { self.init(latitude: stop.latitude, longitude: stop.longitude) }
}
