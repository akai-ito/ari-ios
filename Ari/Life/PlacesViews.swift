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
        let new = list.filter { LifeCalendar.day($0.firstVisit.date) >= range.from }.count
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
            LifeQuiet(text: "Couldn't reach your server: \(error.plainWords)")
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

// MARK: - A place's page, over the map

struct PlacePageView: View {
    let id: PlaceID

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeFinder.self) private var finder
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var name = ""
    @State private var dropping = false
    @State private var problem: String?

    var body: some View {
        let page = places?.pages[id]
        LifeOverMap(sheetHeight: 506) {
            if let page {
                LifeMapView(scene: scene(page.place))
            } else {
                Color.ariBackground
            }
        } under: {
            EmptyView()
        } sheet: {
            if let page {
                sheet(page)
            } else if let problem {
                LifeQuiet(text: problem)
            } else {
                ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            do {
                try await places?.page(id)
            } catch {
                problem =
                    "Couldn't open this place: \((error as? RequestError)?.plainWords ?? "your server didn't answer.")"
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
    }

    private func scene(_ place: Place) -> MapScene {
        let point = CLLocationCoordinate2D(place)
        return MapScene(
            region: MKCoordinateRegion(
                center: .init(latitude: place.latitude - 0.009, longitude: place.longitude),
                span: .init(latitudeDelta: 0.03, longitudeDelta: 0.035)),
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
                    if let naming = LifeReading.naming(place) {
                        Text(naming).font(.caption).foregroundStyle(.ariTertiary)
                    } else if let street = place.street {
                        Text(street).font(.caption).foregroundStyle(.ariTertiary)
                    }
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.ariSecondary)
                        .frame(width: 30, height: 30)
                        .background(Color.ariField, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            Text(LifeReading.visits(page)).font(.subheadline).foregroundStyle(.ariSecondary)
            VisitThread(visits: page.visits, first: place.firstVisit.date, today: finder.today)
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
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(.ariSecondary)
            }
            HStack(spacing: 8) {
                Button {
                    name = place.name ?? ""
                    renaming = true
                } label: {
                    Chip(text: "Rename")
                }
                NavigationLink(value: LifeRoute.visits(id)) { Chip(text: "Every visit") }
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
            $0.arrivedAt.map { (at(LifeCalendar.day($0.date)), false) }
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
                            }
                        }
                    }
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
    }

    private func months(_ visits: [PlaceVisit]) -> [(String, [PlaceVisit])] {
        var groups: [(String, [PlaceVisit])] = []
        for visit in visits {
            let month =
                visit.arrivedAt.map { LifeCalendar.format($0.date, "MMMM yyyy") } ?? "Earlier"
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
                Text(visit.arrivedAt.map { LifeCalendar.format($0.date, "EEE d MMM") } ?? "A visit")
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
        let list = (places?.places[range] ?? []).filter { $0.kind != .home }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LifeTitle(title: trip.title, subtitle: subtitle)
                MapCard(scene: scene(list), height: 210)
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

    private func scene(_ list: [Place]) -> MapScene {
        let centre = CLLocationCoordinate2D(latitude: trip.latitude, longitude: trip.longitude)
        let points = [centre] + list.prefix(10).map(CLLocationCoordinate2D.init)
        return MapScene(
            region: .around(points, pad: 1.6, least: 0.08)
                ?? MKCoordinateRegion(
                    center: centre, span: .init(latitudeDelta: 1, longitudeDelta: 1.4)),
            glows: (places?.heats[range]?.cells ?? []).prefix(80).map(MapScene.Glow.init),
            labels: list.filter { $0.name != nil }.prefix(4).map {
                MapScene.Label(text: $0.title, coordinate: .init($0))
            })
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
