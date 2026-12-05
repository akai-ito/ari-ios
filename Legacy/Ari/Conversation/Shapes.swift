import AriKit
import MapKit
import SwiftUI

/// What a reply's shapes can do: send a choice. The conversation gives it to each of Ari's replies;
/// elsewhere, as on a page of memory, a shape only shows. Equal while it's for the same message
/// and choosing is still open: the conversation makes new ones each time an event redraws it, and
/// were each one new, every shape reading it would redraw with it.
struct ReplyActions: Equatable {
    /// Sends a choice as your message; `nil` once the conversation has moved on.
    var choose: ((String) -> Void)?
    /// The message the shapes are in, for what you choose on its proposed changes.
    var message: MessageID?

    static func == (a: ReplyActions, b: ReplyActions) -> Bool {
        a.message == b.message && (a.choose == nil) == (b.choose == nil)
    }
}

extension EnvironmentValues {
    @Entry var replyActions = ReplyActions()
}

/// A block of a reply, drawn as what it is.
struct ShapeView: View {
    let shape: ReplyShape

    @Environment(\.replyActions.message) private var message

    var body: some View {
        switch shape {
        case .place(let place): PlaceActionCard(place: place)
        case .choices(let choices): ChoicesView(choices: choices)
        case .images(let images): ImagesView(images: images)
        case .motion(let line): CompactMotionLine(line: line)
        case .picks(let picks): PickListView(picks: picks)
        case .table(let table): PhoneTableView(table: table)
        case .number(let number): KeyNumberView(number: number)
        case .event(let event): EventActionCard(event: event)
        case .desk(let item): DeskItemCard(item: item)
        case .person(let person): PersonActionCard(person: person)
        case .made(let card): MadeCardView(card: card)
        case .file(let card): FileCardView(card: card)
        case .proposals(let proposals): ProposalsView(proposals: proposals, message: message)
        }
    }
}

/// Where a block will be, while Ari is still writing it: a quiet card, never its raw text.
struct ShapePlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.ariSurface)
            .frame(height: 56)
            .accessibilityHidden(true)
    }
}

// MARK: - A place

/// Where one of Kumo's places is, for its map and the way there.
enum PlaceLookup {
    /// Where the place is: where Kumo put it, or, without coordinates, where Maps finds it.
    static func coordinate(of place: ReplyShape.Place) async -> CLLocationCoordinate2D? {
        if let lat = place.lat, let lon = place.lon {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return await find(place)?.location.coordinate
    }

    /// The place in Maps, for the way there: its listing, found by name and address near where Kumo
    /// put it, or a pin there when Maps has none.
    static func find(_ place: ReplyShape.Place) async -> MKMapItem? {
        let near = place.lat.flatMap { lat in
            place.lon.map { CLLocationCoordinate2D(latitude: lat, longitude: $0) }
        }
        if let listing = await MapsListing.find(
            name: place.name, address: place.address, near: near)
        {
            return listing
        }
        return near.map { .at(lat: $0.latitude, lon: $0.longitude, name: place.name) }
    }
}

/// A place's spot on Apple's map, small, for a place card without a picture.
struct PlaceMapThumbnail: View {
    let place: ReplyShape.Place

    @State private var coordinate: CLLocationCoordinate2D?

    var body: some View {
        // A pin in Kumo's dots until the map is drawn over it, or for good when Maps can't find it.
        ZStack {
            Rectangle().fill(.ariSurface)
            DotGlyph(symbol: "mappin.and.ellipse", side: 40)
            MapPicture(coordinate: coordinate, fill: .clear)
        }
        .task(id: place.name) { coordinate = await PlaceLookup.coordinate(of: place) }
    }
}

/// A still picture of somewhere on Apple's map, dark like Ari, with a pin in Ari's bone. Made once
/// for each place and size, and kept while there's memory for it (`NSCache` lets them go under
/// memory pressure), so a row scrolling back into view shows it at once.
struct MapPicture: View {
    let coordinate: CLLocationCoordinate2D?
    /// What shows until the picture is made.
    var fill = Color.ariSurface

    @Environment(\.displayScale) private var scale
    @State private var size: CGSize = .zero
    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(fill)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                }
            }
            .clipped()
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .task(id: Key(coordinate: coordinate, size: size)) {
                guard let coordinate, size.width > 0 else { return }
                let made = await Self.picture(at: coordinate, size: size, scale: scale)
                withAnimation(.easeOut(duration: 0.2)) { image = made }
            }
            .accessibilityHidden(true)
    }

    private struct Key: Equatable {
        let coordinate: CLLocationCoordinate2D?
        let size: CGSize

        static func == (a: Key, b: Key) -> Bool {
            a.size == b.size && a.coordinate?.latitude == b.coordinate?.latitude
                && a.coordinate?.longitude == b.coordinate?.longitude
        }
    }

    private static let pictures = NSCache<NSString, UIImage>()

    static func picture(at coordinate: CLLocationCoordinate2D, size: CGSize, scale: CGFloat)
        async -> UIImage?
    {
        let key =
            "\(coordinate.latitude),\(coordinate.longitude) \(Int(size.width))x\(Int(size.height))@\(scale)"
            as NSString
        if let kept = pictures.object(forKey: key) { return kept }
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(
            center: coordinate, latitudinalMeters: 700, longitudinalMeters: 700)
        options.size = size
        #if os(iOS)
            options.scale = scale
            options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        #else
            options.appearance = NSAppearance(named: .darkAqua)
        #endif
        options.pointOfInterestFilter = MKPointOfInterestFilter(
            including: [.restaurant, .museum, .publicTransport])
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else {
            return nil
        }
        let point = snapshot.point(for: coordinate)
        // The pin: a bone dot with a dark ring, as on a trip's map.
        let ring = CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)
        let dot = CGRect(x: point.x - 6.5, y: point.y - 6.5, width: 13, height: 13)
        #if os(iOS)
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                snapshot.image.draw(at: .zero)
                UIColor(Color.ariBackground).setFill()
                UIBezierPath(ovalIn: ring).fill()
                UIColor(Color.ariBone).setFill()
                UIBezierPath(ovalIn: dot).fill()
            }
        #else
            let image = NSImage(size: size, flipped: false) { bounds in
                snapshot.image.draw(in: bounds)
                NSColor(Color.ariBackground).setFill()
                NSBezierPath(ovalIn: ring).fill()
                NSColor(Color.ariBone).setFill()
                NSBezierPath(ovalIn: dot).fill()
                return true
            }
        #endif
        pictures.setObject(image, forKey: key)
        return image
    }
}

/// The map itself, live: Apple's, dark like Ari, with the place's pin. Only in the sheet.
private struct PlaceMap: View {
    let item: MKMapItem?
    let interactive: Bool

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ZStack {
            Rectangle().fill(.ariSurface)
            if let item {
                Map(position: $camera, interactionModes: interactive ? .all : []) {
                    Marker(item: item)
                }
                .mapStyle(
                    .standard(
                        pointsOfInterest: .including([.restaurant, .museum, .publicTransport]))
                )
                .onAppear {
                    camera = .region(
                        MKCoordinateRegion(
                            center: item.location.coordinate, latitudinalMeters: 700,
                            longitudinalMeters: 700))
                }
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// A place, full screen: the map to move around, and the way there in Maps.
struct PlaceSheet: View {
    let place: ReplyShape.Place

    @Environment(\.dismiss) private var dismiss
    /// The place in Maps, looked up as the sheet opens, not as the card scrolls by.
    @State private var item: MKMapItem?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PlaceMap(item: item, interactive: true)
                VStack(alignment: .leading, spacing: 12) {
                    Text(place.name).font(.headline).foregroundStyle(.ariText)
                    if let address = place.address {
                        Text(address).font(.subheadline).foregroundStyle(.ariSecondary)
                    }
                    DirectionsButtons(item: item)
                    if let url = place.url {
                        Link("Website", destination: url).font(.footnote).foregroundStyle(
                            .ariSecondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ariBackground)
            }
            .ignoresSafeArea(edges: .top)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { item = await PlaceLookup.find(place) }
    }
}

// MARK: - Choices

/// Short answers you might give next. A tap sends one as your message; once the conversation has
/// moved on, they stay as a record.
private struct ChoicesView: View {
    let choices: ReplyShape.Choices

    @Environment(\.replyActions) private var actions

    var body: some View {
        WrappingStack(spacing: 8) {
            ForEach(choices.options, id: \.self) { option in
                Button {
                    actions.choose?(option)
                } label: {
                    Text(option)
                        .font(.subheadline)
                        .foregroundStyle(actions.choose == nil ? Color.ariTertiary : .ariText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().strokeBorder(.ariLine, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(actions.choose == nil)
            }
        }
    }
}

// MARK: - Pictures

/// Pictures Ari found, a page at a time. A tap shows who took one.
private struct ImagesView: View {
    let images: ReplyShape.Images

    /// Pictures that couldn't be loaded: they leave the reply rather than stay as empty boxes.
    @State private var failed: Set<AttachmentID> = []

    var body: some View {
        let shown = images.images.filter { !failed.contains($0.attachment) }
        if !shown.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(shown, id: \.attachment) { photo in
                        FoundPhoto(photo: photo, longest: 900) {
                            withAnimation(.smooth(duration: 0.3)) {
                                _ = failed.insert(photo.attachment)
                            }
                        }
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 16, style: .continuous))
                        .containerRelativeFrame(.horizontal) { width, _ in
                            shown.count > 1 ? width * 0.86 : width
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}
