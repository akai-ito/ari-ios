import AriKit
import MapKit
import SwiftUI

// MARK: - Your places

/// Your places for a week, a month or a year: the muted map lit by where the time went, home in,
/// the year's trips as cards, then where the time went, ranked by true hours.
struct YourPlacesView: View {
    @Environment(LifeFinder.self) private var finder
    @Environment(LifePlaces.self) private var places: LifePlaces?
    @State private var zoom = LifeZoom.month
    @State private var showsAll = false

    var body: some View {
        let range = LifeCalendar.range(zoom, around: finder.today)
        let list = places?.places[range] ?? []
        let year = LifeCalendar.range(.year, around: finder.today)
        let trips = (places?.trips ?? []).filter { $0.from >= year.from }
        LifeScroll(spacing: 18, refresh: { await load(range, year) }) {
            LifeTitle(title: "Your places", subtitle: subtitle(range, list)) {
                ZoomScale(levels: [.week, .month, .year], zoom: $zoom)
            }
            .padding(.top, 4)
            if list.isEmpty {
                quiet(range)
            } else {
                MapCard(
                    scene: LitMap.scene(range, places: places, kumo: false, fullScreen: false),
                    height: 196)
                if !trips.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHead(text: "Trips this year · \(trips.count)")
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(trips) { trip in
                                    NavigationLink(value: LifeRoute.trip(trip)) {
                                        TripCard(trip: trip)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .padding(.horizontal, -20)
                        .contentMargins(.horizontal, 20)
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    SectionHead(
                        text:
                            "Where the \(zoom == .week ? "week" : zoom == .month ? "month" : "year") went"
                    )
                    let most = list.first?.hours ?? 1
                    ForEach(showsAll ? list : Array(list.prefix(8))) { place in
                        NavigationLink(value: LifeRoute.place(place.id)) {
                            PlaceRow(place: place, most: most)
                        }
                        .buttonStyle(.plain)
                    }
                    if list.count > 8, !showsAll {
                        Button("All \(list.count) places") { withAnimation { showsAll = true } }
                            .font(.footnote)
                            .foregroundStyle(.ariSecondary)
                    }
                }
            }
        }
        .task(id: range) { await load(range, year) }
    }

    private func load(_ range: DayRange, _ year: DayRange) async {
        async let trips: Void = places?.refreshTrips(from: year.from, to: year.to) ?? ()
        await places?.refresh(range)
        await trips
    }

    private func subtitle(_ range: DayRange, _ list: [Place]) -> String {
        let name =
            switch zoom {
            case .week: "This week"
            case .year: LifeCalendar.format(range.from, "yyyy")
            default: LifeCalendar.format(range.from, "MMMM")
            }
        let new = list.filter { $0.firstVisit.map(LifeCalendar.day) ?? "" >= range.from }.count
        let parts: [String?] = [
            name, list.isEmpty ? nil : "\(list.count) places", new > 0 ? "\(new) new" : nil,
        ]
        return
            parts
            .compactMap(\.self).joined(separator: " · ")
    }

    @ViewBuilder
    private func quiet(_ range: DayRange) -> some View {
        if case .failed(let error) = places?.loads[range] {
            LifeQuiet(text: "Couldn't reach your server: \(error.title)")
        } else if places?.loads[range] == nil {
            ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
        } else {
            LifeQuiet(
                text:
                    "No places yet. Turn on Places in Settings, and where your time goes gathers here."
            )
        }
    }
}

/// A place in the ranked list: its glyph, its name and street, and its hours as dots.
struct PlaceRow: View {
    let place: Place
    let most: Double

    var body: some View {
        HStack(spacing: 12) {
            DotGlyph(symbol: PlaceSymbol.name(for: place.kind), side: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(place.title).font(.ariName).foregroundStyle(.ariText).lineLimit(1)
                Text(LifeReading.placeDetail(place)).font(.caption).foregroundStyle(.ariTertiary)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                Text(LifeReading.hours(place.hours))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.ariSecondary)
                HoursDots(fraction: place.hours / max(most, 0.1))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A trip as a card: the country, the cities, when and how long.
struct TripCard: View {
    let trip: AwayTrip

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(trip.title).font(.ariName).foregroundStyle(.ariText).lineLimit(1)
                Spacer()
                Circle().fill(lampColor).frame(width: 7, height: 7)
            }
            Text(trip.cities.prefix(2).joined(separator: " & ")).font(.caption).foregroundStyle(
                .ariSecondary
            )
            .lineLimit(1)
            Text(LifeReading.tripWhen(trip)).font(.caption2).foregroundStyle(.ariTertiary)
        }
        .padding(12)
        .frame(width: 142, alignment: .leading)
        .background(Color.ariSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - A place's page

/// A place, as a page of its own: its map, yours to move, then what it is, every visit as knots,
/// who you went with, Kumo's line and a moment from the journal. Back goes where you came from.
struct PlacePageView: View {
    let id: PlaceID

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeFinder.self) private var finder
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var name = ""
    @State private var dropping = false
    @State private var problem: String?
    @State private var kinding = false
    @State private var splitting = false

    var body: some View {
        let page = places?.pages[id]
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let page {
                    MapCard(scene: scene(page.place), height: 260)
                    sheet(page)
                } else if let problem {
                    LifeQuiet(text: problem)
                } else {
                    ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            do {
                try await places?.page(id)
            } catch {
                problem =
                    "Couldn't open this place: \((error as? ItoProblem)?.title ?? "your server didn't answer.")"
            }
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("Its name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                Task {
                    if await places?.rename(id, to: name) == false {
                        problem = "Your server didn't take the new name."
                    }
                }
            }
        } message: {
            Text("What should \(LeadName.current) call it?")
        }
        .confirmationDialog("Not a place?", isPresented: $dropping, titleVisibility: .visible) {
            Button("Not a place", role: .destructive) {
                Task {
                    if await places?.notAPlace(id) == true {
                        dismiss()
                    } else {
                        problem = "Your server didn't take it."
                    }
                }
            }
        } message: {
            Text("It leaves your places, and later visits there stay unnamed and unasked.")
        }
        .sheet(isPresented: $kinding) {
            if let place = page?.place {
                PlaceKindSheet(place: place)
                    .presentationDetents([.medium])
                    .presentationBackground(.ariSurface)
            }
        }
        .sheet(isPresented: $splitting) {
            PlaceSplitSheet(id: id, visits: page?.visits ?? [])
                .presentationDetents([.large])
                .presentationBackground(.ariSurface)
        }
    }

    private func scene(_ place: Place) -> MapScene {
        let point = CLLocationCoordinate2D(place)
        return MapScene(
            region: MKCoordinateRegion(
                center: point, span: .init(latitudeDelta: 0.012, longitudeDelta: 0.016)),
            glows: [MapScene.Glow(id: place.id.rawValue, coordinate: point, weight: 0.75)],
            labels: [
                MapScene.Label(text: place.title, coordinate: point, below: false, strong: true)
            ],
            selected: point)
    }

    private func sheet(_ page: PlacePage) -> some View {
        let place = page.place
        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                DotGlyph(symbol: PlaceSymbol.name(for: place.kind), side: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.title).font(.ariHeading).foregroundStyle(.ariText)
                        .accessibilityAddTraits(.isHeader)
                    if let naming = LifeReading.naming(place, kumo: LeadName.current) {
                        Text(naming).font(.caption).foregroundStyle(.ariTertiary)
                    } else if let street = place.street {
                        Text(street).font(.caption).foregroundStyle(.ariTertiary)
                    }
                }
                Spacer()
            }
            Text(LifeReading.visits(page)).font(.subheadline).foregroundStyle(.ariSecondary)
            if let first = place.firstVisit ?? page.visits.compactMap(\.arrivedAt).min() {
                VisitThread(visits: page.visits, first: first, today: finder.today)
            }
            if let together = LifeReading.companions(page, today: finder.today) {
                HStack(spacing: 10) {
                    PhotoStack(companions: Array(page.companions.prefix(3)), side: 26)
                    Text(together)
                        .font(.footnote)
                        .foregroundStyle(.ariSecondary)
                        .lineLimit(2)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("With \(together)")
            }
            if let line = page.line {
                Text(line)
                    .font(.ariBody)
                    .foregroundStyle(.ariText)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let moment = page.moment {
                NavigationLink(value: LifeRoute.page(moment.journal)) {
                    Moment(
                        when: LifeCalendar.format(moment.day, "EEE d MMM"),
                        text: "\u{201C}\(moment.text)\u{201D}")
                }
                .buttonStyle(.plain)
            }
            if place.name == nil, let guess = place.guess {
                GuessLine(guess: guess) {
                    Task {
                        if await places?.rename(id, to: guess.name) == false {
                            problem = "Your server didn't take the name."
                        }
                    }
                }
            }
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(.ariSecondary)
            }
            WrappingStack(spacing: 8) {
                Button {
                    name = place.name ?? place.guess?.name ?? ""
                    renaming = true
                } label: {
                    Chip(text: "Rename")
                }
                Button {
                    kinding = true
                } label: {
                    Chip(text: place.kind == .home ? "Home" : "What it is")
                }
                NavigationLink(value: LifeRoute.visits(id)) { Chip(text: "Every visit") }
                // A place that was really two: only with visits to share between them.
                if page.visits.filter({ $0.id != nil }).count > 1 {
                    Button {
                        splitting = true
                    } label: {
                        Chip(text: "Split in two")
                    }
                }
                Button {
                    dropping = true
                } label: {
                    Chip(text: "Not a place")
                }
            }
            .buttonStyle(.plain)
            if let directions = ReachLinks.directions(
                latitude: place.latitude, longitude: place.longitude)
            {
                Link(destination: directions) {
                    Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond")
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                }
            }
        }
    }
}

/// The phone's guess at an unnamed place, from the nearest point of interest: yours to confirm.
private struct GuessLine: View {
    let guess: PlaceGuess
    let confirm: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "mappin.and.ellipse").font(.footnote).foregroundStyle(.ariTertiary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Could it be \(guess.name)?")
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(.ariText)
                Text(detail).font(.caption).foregroundStyle(.ariTertiary)
            }
            Spacer(minLength: 8)
            Button(action: confirm) { Chip(text: "That's it", lit: true) }
                .buttonStyle(.plain)
                .accessibilityLabel("Name it \(guess.name)")
        }
        .padding(12)
        .background(Color.ariSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// "The nearest place on Apple's map · 18 m away".
    private var detail: String {
        let away = guess.metres.map { " · \(LifeReading.distance(metres: $0)) away" } ?? ""
        return "The nearest place on Apple's map\(away)"
    }
}

/// Visits as knots on the months since the first, with one still going ringed.
struct VisitThread: View {
    let visits: [PlaceVisit]
    let first: Date
    let today: String

    var body: some View {
        let start = LifeCalendar.range(.month, around: LifeCalendar.day(first)).from
        let months = max(3, min(12, LifeCalendar.distance(from: start, to: today) / 30 + 2))
        let end = LifeCalendar.adding(months * 31, to: start)
        let span = Double(max(LifeCalendar.distance(from: start, to: end), 1))
        func at(_ day: String) -> Double {
            Double(LifeCalendar.distance(from: start, to: day)) / span
        }
        let knots = visits.compactMap {
            $0.arrivedAt.map { (at(LifeCalendar.day($0)), false) }
        }
        let open = visits.first { $0.departedAt == nil && $0.arrivedAt != nil }
        let nowAt = at(today)
        return VStack(spacing: 4) {
            Canvas { context, size in
                let y = size.height / 2
                let nowX = CGFloat(nowAt) * size.width
                context.fill(
                    Rings.dotted(from: 1, to: nowX, y: y, every: 4, radius: 1),
                    with: .color(.ariSecondary.opacity(0.7)))
                context.fill(
                    Rings.dotted(from: nowX + 7, to: size.width, y: y, every: 7, radius: 0.7),
                    with: .color(.ariTertiary.opacity(0.55)))
                for (x, _) in knots {
                    let p = CGFloat(x) * size.width
                    context.fill(
                        Path(ellipseIn: CGRect(x: p - 4, y: y - 4, width: 8, height: 8)),
                        with: .color(.ariBone))
                }
                if open != nil {
                    context.stroke(
                        Path(ellipseIn: CGRect(x: nowX - 5, y: y - 5, width: 10, height: 10)),
                        with: .color(.ariText), lineWidth: 1.3)
                }
            }
            .frame(height: 12)
            HStack(spacing: 0) {
                ForEach(0..<min(months, 4), id: \.self) { i in
                    Text(
                        LifeCalendar.format(
                            LifeCalendar.adding(i * months / min(months, 4) * 31, to: start), "MMM")
                    )
                    .font(.caption2).foregroundStyle(.ariTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Every visit

/// Every visit to a place, newest first, by month, each with when you came and how long you
/// stayed.
struct VisitsView: View {
    let id: PlaceID

    @Environment(LifePlaces.self) private var places: LifePlaces?
    /// A visit that was somewhere else, to move.
    @State private var wrong: PlaceVisit?

    var body: some View {
        let page = places?.pages[id]
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let page {
                    LifeTitle(
                        title: page.place.title,
                        subtitle: "Every visit · \(LifeReading.visits(page))")
                    ForEach(months(page.visits), id: \.0) { month, visits in
                        VStack(alignment: .leading, spacing: 0) {
                            SectionHead(text: month).padding(.bottom, 10)
                            ForEach(Array(visits.enumerated()), id: \.offset) { index, visit in
                                VisitRow(visit: visit, last: index == visits.count - 1)
                                    .contextMenu {
                                        if visit.id != nil {
                                            Button("Wrong place?", systemImage: "mappin.slash") {
                                                wrong = visit
                                            }
                                        }
                                    }
                                    .accessibilityAction(named: "Wrong place?") {
                                        if visit.id != nil { wrong = visit }
                                    }
                            }
                        }
                    }
                    Text("Was a visit somewhere else? Hold it to move it.")
                        .font(.footnote).foregroundStyle(.ariTertiary)
                } else {
                    ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .task { _ = try? await places?.page(id) }
        .sheet(item: $wrong) { visit in
            WrongPlaceSheet(visit: visit, from: id)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ariSurface)
        }
    }

    private func months(_ visits: [PlaceVisit]) -> [(String, [PlaceVisit])] {
        var groups: [(String, [PlaceVisit])] = []
        for visit in visits {
            let month =
                visit.arrivedAt.map { LifeCalendar.format($0, "MMMM yyyy") } ?? "Earlier"
            if groups.last?.0 == month {
                groups[groups.count - 1].1.append(visit)
            } else {
                groups.append((month, [visit]))
            }
        }
        return groups
    }
}

private struct VisitRow: View {
    let visit: PlaceVisit
    let last: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Canvas { context, size in
                let x = size.width / 2
                context.fill(
                    Path(ellipseIn: CGRect(x: x - 4, y: 6, width: 8, height: 8)),
                    with: .color(visit.departedAt == nil ? .ariText : .ariBone))
                if !last {
                    var path = Path()
                    var y: CGFloat = 18
                    while y < size.height {
                        path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        y += 4
                    }
                    context.fill(path, with: .color(.ariSecondary.opacity(0.6)))
                }
            }
            .frame(width: 14, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(visit.arrivedAt.map { LifeCalendar.format($0, "EEE d MMM") } ?? "A visit")
                    .font(.ariName).foregroundStyle(.ariText)
                Text(times).font(.footnote).foregroundStyle(.ariTertiary)
            }
            Spacer()
            Text(
                visit.departedAt == nil && !visit.fromPhotos
                    ? "now" : LifeReading.duration(minutes: visit.minutes)
            )
            .font(.subheadline.monospacedDigit()).foregroundStyle(.ariSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var times: String {
        if visit.fromPhotos { return "Seen in your photos" }
        let arrived = visit.arrivedAt.map(LifeCalendar.clock)
        let left = visit.departedAt.map(LifeCalendar.clock)
        switch (arrived, left) {
        case (let a?, let b?): return "\(a) – \(b)"
        case (let a?, nil): return "Since \(a)"
        default: return ""
        }
    }
}

// MARK: - A trip

/// A trip away: where and when, the map of it, the places you stayed and the days in your
/// journal.
struct TripPageView: View {
    let trip: AwayTrip
    let memory: Memory?

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?
    @Environment(LifeFinder.self) private var finder

    private var range: DayRange { DayRange(from: trip.from, to: trip.to, zoom: .month) }

    var body: some View {
        let list = TripFrame.away(places?.places[range] ?? [], home: places?.home)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LifeTitle(title: trip.title, subtitle: subtitle)
                // Until the trip or its places are placed, there's no map to show.
                if let scene = scene(list) { MapCard(scene: scene, height: 240) }
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHead(text: "Where you stayed")
                        let most = list.first?.hours ?? 1
                        ForEach(list.prefix(8)) { place in
                            NavigationLink(value: LifeRoute.place(place.id)) {
                                PlaceRow(place: place, most: most)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                let days = (summaries?.days[range]?.days ?? []).filter { $0.gist != nil }.reversed()
                if !days.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHead(text: "In your journal")
                        ForEach(Array(days), id: \.day) { day in
                            NavigationLink(
                                value: LifeRoute.page(
                                    day.journal ?? PageAddress("memory:journal/\(day.day)"))
                            ) {
                                Moment(
                                    when: LifeCalendar.format(day.day, "EEE d MMM"),
                                    text: day.gist ?? "")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if trip.fromPhotos {
                    Text("Known from where your photos were taken.").font(.footnote)
                        .foregroundStyle(.ariTertiary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await places?.refresh(range)
            await summaries?.refresh(range)
        }
    }

    private var subtitle: String {
        let when =
            "\(LifeCalendar.format(trip.from, "d MMM")) – \(LifeCalendar.format(trip.to, "d MMM yyyy"))"
        let parts: [String?] = [
            trip.cities.prefix(3).joined(separator: ", "), when,
            "\(trip.days) days",
            trip.kilometres > 0 ? "\(trip.kilometres.formatted()) km from home" : nil,
        ]
        return parts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The map of where you went: the server's bounds for the trip when it sends them, else the
    /// places away from home, never the way there and back.
    private func scene(_ list: [Place]) -> MapScene? {
        let home = places?.home
        let cells = (places?.heats[range]?.cells ?? []).filter {
            !TripFrame.nearHome(latitude: $0.latitude, longitude: $0.longitude, home: home)
        }
        guard let region = TripFrame.region(trip, places: list) else { return nil }
        return MapScene(
            region: region,
            glows: cells.prefix(80).map(MapScene.Glow.init),
            labels: list.prefix(4).map {
                MapScene.Label(text: $0.title, coordinate: .init($0))
            })
    }
}

/// Where a trip's map looks.
enum TripFrame {
    /// Within this of home is the way there and back, not the trip.
    static let homeMetres = 50_000.0

    static func nearHome(latitude: Double, longitude: Double, home: Place?) -> Bool {
        guard let home else { return false }
        let here = CLLocation(latitude: latitude, longitude: longitude)
        return here.distance(from: CLLocation(latitude: home.latitude, longitude: home.longitude))
            < homeMetres
    }

    /// The trip's places, leaving out home and anywhere near it.
    static func away(_ places: [Place], home: Place?) -> [Place] {
        places.filter {
            $0.kind != .home
                && !nearHome(latitude: $0.latitude, longitude: $0.longitude, home: home)
        }
    }

    static func region(_ trip: AwayTrip, places: [Place]) -> MKCoordinateRegion? {
        let centre = trip.coordinate
        if let bounds = trip.bounds {
            return .around(
                [
                    .init(latitude: bounds.south, longitude: bounds.west),
                    .init(latitude: bounds.north, longitude: bounds.east),
                ], pad: 1.3, least: 0.05)
                ?? centre.map {
                    MKCoordinateRegion(
                        center: $0, span: .init(latitudeDelta: 1, longitudeDelta: 1.4))
                }
        }
        // The places that hold the time, so a day trip far out doesn't shrink the rest.
        let points =
            [centre].compactMap(\.self) + places.prefix(12).map(CLLocationCoordinate2D.init)
        return .around(points, pad: 1.5, least: 0.06)
            ?? centre.map {
                MKCoordinateRegion(center: $0, span: .init(latitudeDelta: 1, longitudeDelta: 1.4))
            }
    }
}

// MARK: - A chapter

/// A chapter of your life: its span on the year, Kumo's line about it, the trips in it, where its
/// time went, and the chapter itself.
struct ChapterPageView: View {
    let chapter: ChapterSpan
    let memory: Memory?

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeFinder.self) private var finder

    private var range: DayRange {
        DayRange(from: chapter.began, to: chapter.ended ?? finder.today, zoom: .year)
    }

    var body: some View {
        let list = places?.places[range] ?? []
        let trips = (places?.trips ?? []).filter { $0.from >= range.from && $0.from <= range.to }
        let now = LifeCalendar.month(of: finder.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LifeTitle(
                    title: chapter.title, subtitle: ChapterWords.since(chapter, today: finder.today)
                )
                VStack(spacing: 3) {
                    YearSpan(
                        from: ChapterWords.from(chapter, year: range.to),
                        to: ChapterWords.to(chapter, year: range.to, today: finder.today),
                        trips: trips.map { LifeCalendar.month(of: $0.from) },
                        now: now, current: chapter.ended == nil
                    )
                    .frame(height: 12)
                    MonthLetters(now: range.to.prefix(4) == finder.today.prefix(4) ? now : 12)
                }
                if let gist = chapter.gist {
                    Text(gist).font(.ariBody).foregroundStyle(.ariText).lineSpacing(3)
                }
                NavigationLink(value: LifeRoute.page(chapter.page)) {
                    HStack(spacing: 4) {
                        Text("Read the chapter")
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.ariSecondary)
                }
                .buttonStyle(.plain)
                if !trips.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHead(text: "Trips")
                        ForEach(trips) { trip in
                            NavigationLink(value: LifeRoute.trip(trip)) { TripLine(trip: trip) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        SectionHead(text: "Where the time went")
                        let most = list.first?.hours ?? 1
                        ForEach(list.prefix(6)) { place in
                            NavigationLink(value: LifeRoute.place(place.id)) {
                                PlaceRow(place: place, most: most)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            async let trips: Void = places?.refreshTrips(from: range.from, to: range.to) ?? ()
            await places?.refresh(range)
            await trips
        }
    }
}
