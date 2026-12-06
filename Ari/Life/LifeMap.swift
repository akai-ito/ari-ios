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
        /// How far out it shows, as the map's width in degrees of longitude: a country's name on
        /// the globe, a place's once you've zoomed in. `nil` shows at every zoom.
        var within: ClosedRange<Double>?

        static func == (a: Label, b: Label) -> Bool {
            a.text == b.text && MapScene.same(a.coordinate, b.coordinate) && a.below == b.below
                && a.strong == b.strong && a.within == b.within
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

extension EnvironmentValues {
    /// Where a full-screen map's names can go, top to bottom, in global coordinates: under the
    /// controls floating at the top and above the sheet. `nil` lets them use the whole map.
    @Entry var lifeMapClear: ClosedRange<CGFloat>? = nil
}

/// Where the map is looking, for the names to follow it as it moves. Only the names read it, so
/// the rest of the map isn't drawn again for every frame of a pan.
@Observable
private final class MapLook {
    var region: MKCoordinateRegion?
}

/// A muted, dark MapKit map with Life's marks over it, yours to pan and pinch. The year turns it
/// into a globe. The names float over it, placed by `MapLabelLayout` so none covers Kumo, another
/// name or a control. Once you've moved it, a small button puts it back.
struct LifeMapView: View {
    let scene: MapScene
    var interactive = true

    @Environment(\.lifeMapClear) private var clearBand
    @State private var position: MapCameraPosition = .automatic
    @State private var lonSpan: Double = 0.1
    @State private var look = MapLook()
    /// You've moved the map away from where it was put.
    @State private var wandered = false

    var body: some View {
        GeometryReader { geometry in
            let perDegree = geometry.size.width / max(lonSpan, 0.000_01)
            let clear = clear(geometry.frame(in: .global))
            MapReader { proxy in
                map(perDegree)
                    .coordinateSpace(.named(MapNames.space))
                    .overlay {
                        MapNames(scene: scene, proxy: proxy, look: look, clear: clear)
                    }
            }
            .overlay(alignment: .topTrailing) {
                if wandered, interactive {
                    Button {
                        withAnimation(.smooth) { place(scene) }
                        wandered = false
                    } label: {
                        Image(systemName: "scope")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.ariText)
                            .frame(width: 36, height: 36)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 10)
                    .padding(.top, clear.minY + 4)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    .accessibilityLabel("Back to where it was")
                }
            }
            .animation(.smooth(duration: 0.25), value: wandered)
        }
        .background(Color(red: 0.11, green: 0.115, blue: 0.13))
    }

    /// Where names can go, in the map's own space: within the clear band when it's under
    /// controls, and a little in from its edges.
    private func clear(_ frame: CGRect) -> CGRect {
        let top = max(6, (clearBand?.lowerBound ?? frame.minY) - frame.minY)
        let bottom = min(frame.height - 6, (clearBand?.upperBound ?? frame.maxY) - frame.minY)
        return CGRect(x: 6, y: top, width: max(frame.width - 12, 0), height: max(bottom - top, 0))
    }

    private func map(_ perDegree: Double) -> some View {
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
            if context.region.span.longitudeDelta != lonSpan {
                lonSpan = context.region.span.longitudeDelta
            }
            look.region = context.region
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            if interactive {
                wandered = Self.away(context.region, from: scene.region, globe: scene.globe)
            }
        }
        .onAppear { place(scene) }
        // Only where it looks: new heat or names over the same place leave a pan where it is.
        .onChange(of: Look(scene)) { _, _ in
            wandered = false
            withAnimation(.smooth) { place(scene) }
        }
    }

    /// Where a scene looks, so the camera moves only when that changes.
    private struct Look: Equatable {
        let latitude: Double
        let longitude: Double
        let span: Double
        let globe: Bool

        init(_ scene: MapScene) {
            latitude = (scene.region.center.latitude * 10_000).rounded()
            longitude = (scene.region.center.longitude * 10_000).rounded()
            span = (scene.region.span.longitudeDelta * 10_000).rounded()
            globe = scene.globe
        }
    }

    /// Whether the camera has been moved well away from where the scene put it. MapKit fits the
    /// region asked for to the view's shape, widening one side, so the map shows at least it:
    /// less of it either way is a zoom in, a lot more both ways a zoom out.
    static func away(_ region: MKCoordinateRegion, from home: MKCoordinateRegion, globe: Bool)
        -> Bool
    {
        if globe {
            // On the globe, only a real turn or zoom counts.
            return abs(region.center.latitude - home.center.latitude) > 25
                || abs(region.center.longitude - home.center.longitude) > 25
                || region.span.longitudeDelta < 40
        }
        let (lat, lon) = (region.span.latitudeDelta, region.span.longitudeDelta)
        let zoomedIn = lat < home.span.latitudeDelta * 0.7 || lon < home.span.longitudeDelta * 0.7
        let zoomedOut = lat > home.span.latitudeDelta * 1.8 && lon > home.span.longitudeDelta * 1.8
        let moved =
            abs(region.center.latitude - home.center.latitude) > lat * 0.25
            || abs(region.center.longitude - home.center.longitude) > lon * 0.25
        return zoomedIn || zoomedOut || moved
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

/// The map's names, over it: the most important first, each beside its place where it fits, and
/// left off where it doesn't.
private struct MapNames: View {
    static let space = "lifeMap"

    let scene: MapScene
    let proxy: MapProxy
    let look: MapLook
    let clear: CGRect

    var body: some View {
        // Read so the names follow the map as it moves, and change with how far out it is.
        let span = look.region?.span.longitudeDelta ?? scene.region.span.longitudeDelta
        let space = NamedCoordinateSpace.named(Self.space)
        let points = scene.labels.map { label in
            label.within.map { $0.contains(span) } ?? true
                ? proxy.convert(label.coordinate, to: space) : nil
        }
        let shown = scene.labels.indices.filter { points[$0] != nil }
        let kumo = scene.kumo.flatMap { proxy.convert($0, to: space) }.map {
            MapLabelLayout.kumo(at: $0, size: scene.kumoSize)
        }
        let logo = CGRect(x: 0, y: clear.maxY - 24, width: 108, height: 30)
        // A name never sits over another's spot.
        let spots = shown.compactMap { points[$0] }.map {
            CGRect(x: $0.x - 5, y: $0.y - 5, width: 10, height: 10)
        }
        let centres = MapLabelLayout.place(
            shown.map { index in
                let label = scene.labels[index]
                return MapLabelLayout.Item(
                    point: points[index] ?? .zero, size: MapTag.size(label), below: label.below)
            }, clear: clear, avoiding: [kumo, logo].compactMap(\.self) + spots)
        ZStack(alignment: .topLeading) {
            ForEach(Array(zip(shown, centres)), id: \.0) { index, centre in
                if let centre { MapTag(label: scene.labels[index]).position(centre) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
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
    }

    /// The pill's size, as drawn, for placing it.
    static func size(_ label: MapScene.Label) -> CGSize {
        let font =
            label.strong
            ? UIFont.systemFont(
                ofSize: UIFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .semibold)
            : UIFont.preferredFont(forTextStyle: .caption2)
        let text = (label.text as NSString).size(withAttributes: [.font: font])
        return CGSize(width: ceil(text.width) + 12, height: ceil(font.lineHeight) + 4)
    }
}

/// A map in a rounded card, yours to pan and pinch like any other.
struct MapCard: View {
    let scene: MapScene
    var height: CGFloat = 190
    var interactive = true

    var body: some View {
        LifeMapView(scene: scene, interactive: interactive)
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

extension AwayTrip {
    /// Where it was, once the server says.
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
