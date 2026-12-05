import AriKit
import SwiftUI

// The pieces Life is drawn with: the sections, the zoom, Kumo's line, threads of dots for days and
// years, and a sheet that rests over the map.

/// The amber of something lit: a trip, a glow, what's coming up soon.
let lampColor = Color(red: 0.96, green: 0.70, blue: 0.44)

/// Life's sections, under the search field.
enum LifeSection: Int, CaseIterable, Hashable {
    case days, places, people, goingOn, made

    var title: String {
        switch self {
        case .days: "Days"
        case .places: "Places"
        case .people: "People"
        case .goingOn: "Going on"
        case .made: "Made"
        }
    }
}

/// The sections as words, the one you're on lit with a dotted underline.
struct SectionsRow: View {
    @Binding var section: LifeSection

    var body: some View {
        HStack(spacing: 18) {
            ForEach(LifeSection.allCases, id: \.self) { item in
                Button {
                    withAnimation(.smooth(duration: 0.25)) { section = item }
                } label: {
                    VStack(spacing: 5) {
                        Text(item.title)
                            .font(.subheadline.weight(item == section ? .semibold : .regular))
                            .foregroundStyle(item == section ? Color.ariText : Color.ariTertiary)
                            .fixedSize()
                        DotRule(count: item == section ? 5 : 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == section ? .isSelected : [])
            }
        }
    }
}

struct DotRule: View {
    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(count, 1), id: \.self) { _ in
                Circle().fill(Color.ariBone).frame(width: 3, height: 3)
            }
        }
        .opacity(count == 0 ? 0 : 1)
        .accessibilityHidden(true)
    }
}

/// How far out you've zoomed, the current level lit: tap another to go there. `wide`, it spans
/// the column with room for a thumb, as Days keeps it at the top of every zoom.
struct ZoomScale: View {
    var levels: [LifeZoom] = LifeZoom.allCases
    @Binding var zoom: LifeZoom
    var wide = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(levels, id: \.self) { level in
                Button {
                    withAnimation(.smooth(duration: 0.3)) { zoom = level }
                } label: {
                    Text(level.title)
                        .fixedSize()
                        .font(
                            (wide ? Font.subheadline : .caption)
                                .weight(level == zoom ? .semibold : .regular)
                        )
                        .foregroundStyle(
                            level == zoom
                                ? Color.ariBackground : wide ? .ariSecondary : .ariTertiary
                        )
                        .padding(.horizontal, wide ? 6 : 9)
                        .padding(.vertical, wide ? 7 : 5)
                        .frame(maxWidth: wide ? .infinity : nil)
                        .background(level == zoom ? Color.ariBone : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(level == zoom ? .isSelected : [])
            }
        }
        .padding(3)
        .background {
            if wide {
                Capsule().fill(Color.ariField.opacity(0.6)).glassEffect(.regular, in: Capsule())
            } else {
                Capsule().fill(Color.ariField.opacity(0.85))
            }
        }
        .fixedSize(horizontal: !wide, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zoom")
    }
}

/// Kumo, small, with its line beside it.
struct KumoSays: View {
    var mood: FaceMood = .calm
    let text: String
    var size: CGFloat = 34

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            KumoFace(mood: mood, size: size, still: true)
                .accessibilityHidden(true)
            Text(text)
                .font(.ariBody)
                .foregroundStyle(.ariText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

extension FaceMood {
    /// A mood the server names, or calm.
    init(named name: String?) {
        self = FaceMood.allCases.first { $0.rawValue == name } ?? .calm
    }
}

struct SectionHead: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(.ariTertiary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A big serif title, with a quiet line under it.
struct LifeTitle<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ariTitle).foregroundStyle(.ariText)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(.ariTertiary)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension LifeTitle where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A row of dots, `fraction` of them lit: time spent, without a chart.
struct HoursDots: View {
    let fraction: Double
    var count = 10

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(Double(i) < fraction * Double(count) ? Color.ariBone : Color.ariLine)
                    .frame(width: 4, height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A word to tap, quiet: a capsule outline.
struct Chip: View {
    let text: String
    var lit = false

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(lit ? Color.ariBackground : Color.ariText)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(lit ? Color.ariBone : Color.clear, in: Capsule())
            .overlay { Capsule().stroke(Color.ariLine, lineWidth: lit ? 0 : 1) }
            .fixedSize()
            .contentShape(Capsule())
    }
}

/// A line Kumo knows, after a bone dot.
struct KnownLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Color.ariBone).frame(width: 4, height: 4).offset(y: -3)
                .accessibilityHidden(true)
            Text(text).font(.system(.subheadline, design: .serif)).foregroundStyle(.ariText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A dated line, such as a journal moment.
struct Moment: View {
    let when: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(when)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.ariTertiary)
                .frame(width: 70, alignment: .leading)
            Text(text)
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(.ariSecondary)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A title for a sheet over the map, with what it spans on the right.
struct SheetTitle: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.ariHeading).foregroundStyle(.ariText)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(detail).font(.footnote).foregroundStyle(.ariTertiary)
        }
    }
}

/// A sheet resting over the map at a height, Maps-like but in Ito's surface. It scrolls inside.
/// Its surface runs to the foot of the screen, under the tab bar, but what's in it stops above the
/// bar, so the last row never rests under the bar, at rest or scrolled to the end.
struct RestingSheet<Content: View>: View {
    let height: CGFloat
    /// Hears where the sheet's top is, in global coordinates, such as for the map's names.
    var onTop: ((CGFloat) -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        // Read where the safe area ends, the tab bar and the home indicator below it, before the
        // sheet reaches past it to the foot of the screen.
        GeometryReader { proxy in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 0) {
                    Capsule()
                        .fill(Color.ariLine)
                        .frame(width: 38, height: 5)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                        .accessibilityHidden(true)
                    ScrollView {
                        content
                            .padding(.horizontal, 20)
                            .padding(.bottom, 32)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .padding(.bottom, proxy.safeAreaInsets.bottom + 8)
                }
                .frame(height: height, alignment: .top)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).minY
                } action: {
                    onTop?($0)
                }
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous
                    )
                    .fill(Color.ariSurface)
                    .shadow(color: .black.opacity(0.4), radius: 20, y: -4)
                )
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: - A day's thread, down the page

/// One stretch of the day's thread: a stop's knots, the dots of a move, now ringed, or what's still
/// to come, faint.
struct ThreadSegment: View {
    enum Kind { case knot, now, travelled, ahead, start }
    let kind: Kind
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            let x = size.width / 2
            switch kind {
            case .travelled, .start:
                var path = Path()
                var y: CGFloat = kind == .start ? 9 : 1
                while y < size.height {
                    path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                    y += 4
                }
                context.fill(path, with: .color(.ariSecondary.opacity(0.7)))
                if kind == .start {
                    let ring = CGRect(x: x - 4, y: 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: ring), with: .color(.ariSecondary))
                }
            case .knot, .now:
                var path = Path()
                var y: CGFloat = 8
                while y < size.height - 6 {
                    path.addEllipse(in: CGRect(x: x - 2.4, y: y - 2.4, width: 4.8, height: 4.8))
                    y += 4.6
                }
                context.fill(path, with: .color(kind == .now ? .ariText : .ariSecondary))
                if kind == .now {
                    Rings.now(at: CGPoint(x: x, y: 20), radius: 6, in: &context)
                }
            case .ahead:
                var path = Path()
                var y: CGFloat = 0
                while y < size.height {
                    path.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                    y += 7
                }
                context.fill(path, with: .color(.ariTertiary.opacity(0.55)))
                let knot = CGRect(x: x - 3.5, y: 4, width: 7, height: 7)
                context.stroke(Path(ellipseIn: knot), with: .color(.ariTertiary), lineWidth: 1.2)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

enum Rings {
    /// Now, ringed: a dark disc, a bone ring and a bone dot.
    static func now(
        at p: CGPoint, radius r: CGFloat, in context: inout GraphicsContext,
        color: Color = .ariText
    ) {
        let ring = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        context.fill(Path(ellipseIn: ring), with: .color(.ariBackground))
        context.stroke(
            Path(ellipseIn: ring.insetBy(dx: 1, dy: 1)), with: .color(color), lineWidth: 1.3)
        context.fill(
            Path(ellipseIn: ring.insetBy(dx: r * 0.62, dy: r * 0.62)), with: .color(color))
    }

    /// Dots along a line, `every` points apart.
    static func dotted(from a: CGFloat, to b: CGFloat, y: CGFloat, every: CGFloat, radius: CGFloat)
        -> Path
    {
        var path = Path()
        var at = a
        while at <= b {
            path.addEllipse(
                in: CGRect(x: at - radius, y: y - radius, width: radius * 2, height: radius * 2))
            at += every
        }
        return path
    }
}

// MARK: - A day as a short horizontal thread (for the week, search and a trip)

struct DayStrip: View {
    /// Stops in hours since midnight.
    let stops: [ClosedRange<Double>]
    var now: Double?

    var body: some View {
        Canvas { context, size in
            let first = 7.0
            let last = 24.0
            func x(_ h: Double) -> CGFloat {
                CGFloat((min(max(h, first), last) - first) / (last - first)) * (size.width - 8) + 4
            }
            let y = size.height / 2
            let nowX = now.map(x) ?? size.width
            context.fill(
                Rings.dotted(from: 0, to: nowX, y: y, every: 4, radius: 0.9),
                with: .color(.ariSecondary.opacity(0.6)))
            if nowX < size.width {
                context.fill(
                    Rings.dotted(from: nowX + 7, to: size.width, y: y, every: 7, radius: 0.7),
                    with: .color(.ariTertiary.opacity(0.5)))
            }
            for stop in stops {
                let a = x(stop.lowerBound)
                let past = now.map { stop.upperBound < $0 } ?? true
                context.fill(
                    Rings.dotted(
                        from: a, to: max(a + 1, x(stop.upperBound)), y: y, every: 4.4, radius: 2.2),
                    with: .color(past ? .ariSecondary : .ariTertiary.opacity(0.7)))
            }
            if let now { Rings.now(at: CGPoint(x: x(now), y: y), radius: 5, in: &context) }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    /// A day's stops as hours since midnight, the parts within the day.
    static func hours(_ day: PlaceDay) -> [ClosedRange<Double>] {
        guard let start = LifeCalendar.date(day.day) else { return [] }
        return day.stops.compactMap { stop in
            let from = stop.arrivedAt.map { $0.date.timeIntervalSince(start) / 3600 } ?? 0
            let to =
                stop.departedAt.map { $0.date.timeIntervalSince(start) / 3600 }
                ?? from + Double(stop.minutes) / 60
            let a = max(0, from)
            let b = min(24, max(a, to))
            // Home overnight would fill the strip: only the stops in the waking day show.
            return stop.placeKind == .home && (a <= 7 || b >= 23) ? nil : a...b
        }
    }
}

// MARK: - Chapters as spans on the year

/// The months of the year as letters, those still to come faint.
struct MonthLetters: View {
    var now: Double

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array("JFMAMJJASOND".enumerated()), id: \.offset) { i, letter in
                Text(String(letter))
                    .font(.system(size: 9))
                    .foregroundStyle(
                        Double(i) > now ? Color.ariTertiary.opacity(0.5) : .ariTertiary
                    )
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A span on the year's thread, in months from January (0 to 12), with trips as amber knots and
/// now ringed when it's still going.
struct YearSpan: View {
    let from: Double
    let to: Double
    var trips: [Double] = []
    var now: Double
    var current = false

    var body: some View {
        Canvas { context, size in
            func x(_ month: Double) -> CGFloat { CGFloat(min(max(month, 0), 12) / 12) * size.width }
            let y = size.height / 2
            context.fill(
                Rings.dotted(from: 1, to: size.width, y: y, every: 5, radius: 0.7),
                with: .color(.ariTertiary.opacity(0.5)))
            context.fill(
                Rings.dotted(from: x(from) + 2, to: x(to) - 1, y: y, every: 4.2, radius: 2),
                with: .color(current ? .ariText : .ariSecondary))
            for trip in trips {
                let p = x(trip)
                context.fill(
                    Path(ellipseIn: CGRect(x: p - 4.2, y: y - 4.2, width: 8.4, height: 8.4)),
                    with: .color(lampColor))
            }
            if current {
                Rings.now(at: CGPoint(x: x(now), y: y), radius: 5.5, in: &context)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A chapter: its name, and its months lit on the year's thread.
struct ChapterRow: View {
    let name: String
    var detail: String?
    let from: Double
    let to: Double
    var trips: [Double] = []
    var now: Double
    var current = false
    var letters = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(.footnote, design: .serif).weight(.semibold))
                    .foregroundStyle(current ? Color.ariText : .ariSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let detail {
                    Text(detail).font(.caption2).foregroundStyle(.ariTertiary).lineLimit(1)
                }
            }
            .frame(width: 158, alignment: .leading)
            VStack(spacing: 3) {
                YearSpan(from: from, to: to, trips: trips, now: now, current: current)
                    .frame(height: 12)
                if letters { MonthLetters(now: now) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Kumo's speech, for Kumo on the map

/// Kumo's line, in a bone bubble with a tail down toward it.
struct SpeechLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.body, design: .serif).weight(.medium))
            .foregroundStyle(.ariBackground)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.ariBone, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .bottom) {
                Triangle().fill(Color.ariBone).frame(width: 16, height: 10).offset(y: 9)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

struct Triangle: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

/// Kumo standing on the map at a spot, with its little shadow.
struct KumoOnMap: View {
    var size: CGFloat = 46
    var mood: FaceMood = .calm

    var body: some View {
        VStack(spacing: -size * 0.12) {
            KumoFace(mood: mood, size: size, still: true)
            Ellipse()
                .fill(Color.black.opacity(0.45))
                .frame(width: size * 0.62, height: size * 0.14)
                .blur(radius: 2)
        }
        .accessibilityLabel("\(LeadName.current), where you are")
    }
}

/// A symbol for a kind of place.
enum PlaceSymbol {
    static func name(for kind: PlaceKind) -> String {
        switch kind.shown {
        case .home: "house.fill"
        case .work: "building.2.fill"
        case .gym: "dumbbell.fill"
        case .friend: "person.2.fill"
        case .family: "figure.2.and.child.holdinghands"
        case .cafe: "cup.and.saucer.fill"
        case .restaurant: "fork.knife"
        case .bar: "wineglass.fill"
        case .shop: "bag.fill"
        case .school: "graduationcap.fill"
        case .health: "cross.case.fill"
        case .outdoors: "tree.fill"
        case .travel: "airplane"
        case .unknown: "questionmark"
        default: "mappin"
        }
    }
}
