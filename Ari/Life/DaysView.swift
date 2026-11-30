import AriKit
import MapKit
import SwiftUI

/// Days: zoomed in, today's thread of places with the walks between and a small map; pinched out,
/// the week, the month or the year on the full-screen lit map with a sheet.
struct DaysView: View {
    let session: Session

    @Environment(LifeFinder.self) private var finder
    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?

    var body: some View {
        let range = LifeCalendar.range(finder.zoom, around: finder.day)
        Group {
            switch finder.zoom {
            case .day: DayZoom(session: session, story: summaries?.days[range])
            case .week, .month: RangeOnMap(range: range, story: summaries?.days[range])
            case .year: YearOnGlobe(range: range, story: summaries?.days[range])
            }
        }
        .task(id: range) {
            await summaries?.refresh(range)
        }
    }
}

// MARK: - The day: a thread of places

private struct DayZoom: View {
    let session: Session
    let story: LifeDays?

    @Environment(LifeFinder.self) private var finder
    @Environment(LifePlaces.self) private var places: LifePlaces?

    var body: some View {
        @Bindable var finder = finder
        let thread = places?.days[finder.day]
        LifeScroll(refresh: { await places?.refresh(day: finder.day) }) {
            ZoomScale(zoom: $finder.zoom, wide: true)
        } content: {
            header(thread).gesture(swipe)
            if let thread, !thread.stops.isEmpty {
                // The map pans and pinches; a swipe anywhere else moves the day.
                MapCard(scene: scene(thread), height: 220)
                if let line = story?.line {
                    KumoSays(mood: isToday ? .proud : .calm, text: line).gesture(swipe)
                }
                journal
                TrailColumn(rows: rows(thread)).gesture(swipe)
            } else if places?.days[finder.day] == nil, places != nil {
                ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 40)
            } else {
                LifeQuiet(
                    text:
                        "Nothing kept for this day. With Places on, the day's thread of places shows here as you go."
                )
                journal
            }
            JournalLink()
        }
        .accessibilityAction(named: "Day before") { step(-1) }
        .accessibilityAction(named: "Day after") { step(1) }
        .task(id: finder.day) { await places?.refresh(day: finder.day) }
    }

    private func step(_ days: Int) {
        let next = LifeCalendar.adding(days, to: finder.day)
        guard next <= finder.today else { return }
        withAnimation(.smooth(duration: 0.3)) { finder.day = next }
    }

    private var isToday: Bool { finder.day == finder.today }

    /// A sideways swipe to the day before or after.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 40).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
            step(drag.translation.width < 0 ? 1 : -1)
        }
    }

    /// The day's name between the day before and the day after, what it held under it, and a way
    /// back to today from any other day.
    private func header(_ thread: PlaceDay?) -> some View {
        HStack(alignment: .center, spacing: 6) {
            DayArrow(symbol: "chevron.left", label: "Day before") { step(-1) }
            VStack(alignment: .leading, spacing: 3) {
                Text(dayName)
                    .font(.ariTitle).foregroundStyle(.ariText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    thread.map(LifeReading.daySubtitle) ?? LifeCalendar.format(finder.day, "d MMMM")
                )
                .font(.footnote).foregroundStyle(.ariTertiary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
            if !isToday {
                Button("Today") {
                    withAnimation(.smooth(duration: 0.3)) { finder.day = finder.today }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.ariText)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.ariField, in: Capsule())
                .buttonStyle(.plain)
            }
            DayArrow(symbol: "chevron.right", label: "Day after") { step(1) }
                .disabled(isToday)
                .opacity(isToday ? 0.3 : 1)
        }
        .padding(.horizontal, -8)
    }

    /// "Today", "Yesterday", the weekday this week, or the date.
    private var dayName: String {
        switch LifeCalendar.distance(from: finder.day, to: finder.today) {
        case 0: "Today"
        case 1: "Yesterday"
        case 2...6: LifeCalendar.format(finder.day, "EEEE")
        default: LifeCalendar.format(finder.day, "EEE d MMM")
        }
    }

    /// The day in your journal, once the dream has written it.
    @ViewBuilder
    private var journal: some View {
        if let day = story?[finder.day], day.gist != nil || day.journal != nil {
            NavigationLink(
                value: LifeRoute.page(
                    day.journal ?? PageAddress("memory:journal/\(finder.day)"))
            ) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "book.closed").font(.footnote).foregroundStyle(.ariTertiary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("In your journal").font(.caption.weight(.semibold))
                            .foregroundStyle(.ariTertiary)
                        Text(day.gist ?? "The day, in your journal")
                            .font(.system(.subheadline, design: .serif))
                            .foregroundStyle(.ariText)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.ariTertiary)
                }
                .padding(14)
                .background(
                    Color.ariSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the day's journal entry")
        }
    }

    private func scene(_ thread: PlaceDay) -> MapScene {
        let trail = (places?.trails[thread.day]?.points ?? []).map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
        let stops = thread.stops
        let here = isToday ? stops.last(where: \.here) : nil
        var seen: Set<PlaceID> = [here?.place].compactMap(\.self).reduce(into: []) { $0.insert($1) }
        let named = stops.filter { $0.placeKind != .home && seen.insert($0.place).inserted }.prefix(
            2)
        var labels = named.map { stop in
            MapScene.Label(
                text: [Self.short(stop.title), stop.arrivedAt.map(LifeCalendar.clock)].compactMap(
                    \.self
                )
                .joined(separator: " · "),
                coordinate: .init(stop))
        }
        if let home = stops.first(where: { $0.placeKind == .home }), home != here {
            labels.append(MapScene.Label(text: Self.short(home.title), coordinate: .init(home)))
        }
        let points = trail + stops.map(CLLocationCoordinate2D.init)
        return MapScene(
            region: .around(points, pad: 1.4) ?? .around([.init(stops[0])])!,
            trail: trail,
            stops: stops.filter { $0 != here }.map(CLLocationCoordinate2D.init),
            labels: labels,
            kumo: here.map(CLLocationCoordinate2D.init)
                ?? (isToday ? stops.last.map(CLLocationCoordinate2D.init) : nil),
            kumoMood: .proud, kumoSize: 40)
    }

    /// "The morning café" reads as "The café" on a small map.
    private static func short(_ name: String) -> String {
        name.replacingOccurrences(of: "The morning ", with: "The ")
    }

    private func rows(_ thread: PlaceDay) -> [TrailRow] {
        let start = LifeCalendar.date(thread.day) ?? .distantPast
        let events = (session.desk?.comingUp ?? []).filter { !$0.allDay }
        var rows: [TrailRow] = []
        for (index, item) in thread.items.enumerated() {
            switch item {
            case .stop(let stop):
                let began = stop.arrivedAt.map { $0.date < start } ?? true
                if index == 0, began, let left = stop.departedAt {
                    rows.append(
                        .start(
                            time: LifeCalendar.clock(left),
                            text: "Left \(stop.title.lowercased() == "home" ? "home" : stop.title)")
                    )
                    continue
                }
                // What happened there by the calendar: your own event before Kumo's plan, and its
                // plan before its guess.
                let note = events.filter { event in
                    guard let at = event.start.instant, let arrived = stop.arrivedAt?.date else {
                        return false
                    }
                    let left = stop.departedAt?.date ?? .distantFuture
                    return at >= arrived && at < left
                }
                .min { $0.standing < $1.standing }
                .map { event in
                    TrailNote(
                        text: [
                            event.title,
                            event.start.instant.map { LifeCalendar.format($0, "HH:mm") },
                        ]
                        .compactMap(\.self).joined(separator: " · "),
                        standing: event.standing)
                }
                rows.append(.stop(stop, now: isToday && stop.here, note: note))
            case .move(let move):
                rows.append(.move(LifeReading.move(move)))
            }
        }
        if isToday {
            let now = DeskClock.now()
            let end = start.addingTimeInterval(24 * 3600)
            for event in events {
                guard let at = event.start.instant, at > now, at < end else { continue }
                rows.append(
                    .ahead(
                        time: LifeCalendar.format(at, "HH:mm"), title: event.title,
                        place: event.location, standing: event.standing))
            }
        }
        return rows
    }
}

/// A step to the day before or after: a chevron in a quiet circle, big enough for a thumb.
private struct DayArrow: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.ariSecondary)
                .frame(width: 36, height: 36)
                .background(Color.ariField.opacity(0.7), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Your journal, every day of it, one tap from Days.
struct JournalLink: View {
    var body: some View {
        NavigationLink(value: LifeRoute.journal) {
            HStack(spacing: 4) {
                Text("Your journal")
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(.footnote)
            .foregroundStyle(.ariTertiary)
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }
}

/// One line of the day's thread.
enum TrailRow: Identifiable {
    case start(time: String, text: String)
    case stop(PlaceStop, now: Bool, note: TrailNote?)
    case move(String)
    case ahead(time: String, title: String, place: String?, standing: CalendarItem.Standing)

    var id: String {
        switch self {
        case .start(let time, _): "start \(time)"
        case .stop(let stop, _, _): "stop \(stop.place.rawValue) \(stop.arrivedAt?.rawValue ?? "")"
        case .move(let text): "move \(text)"
        case .ahead(let time, let title, _, _): "ahead \(time) \(title)"
        }
    }
}

/// What the calendar says happened at a stop, "Lunch with Mira · 13:00", and whose word it is: your
/// event, Kumo's plan, or only Kumo's guess.
struct TrailNote: Equatable {
    let text: String
    let standing: CalendarItem.Standing
}

/// An item from the calendar on the day's thread, marked as what it is: your event as a filled
/// chip, Kumo's plan outlined with "planned", and its guess in a dotted outline with "my guess",
/// as the Desk's day marks them, so a guess never reads as something that happened.
private struct TrailNoteChip: View {
    let note: TrailNote

    var body: some View {
        HStack(spacing: 6) {
            chip
            if let tag { Text(tag).font(.caption2).foregroundStyle(.ariTertiary) }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var chip: some View {
        let label = Text(note.text).font(.caption)
        switch note.standing {
        case .yours:
            HStack(spacing: 6) {
                Image(systemName: "calendar").font(.caption2)
                label
            }
            .foregroundStyle(.ariSecondary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Color.ariField, in: Capsule())
        case .plan:
            label
                .foregroundStyle(.ariTertiary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(Color.ariLine, lineWidth: 1))
        case .guess:
            label
                .foregroundStyle(.ariSecondary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .overlay(GuessOutline())
        }
    }

    private var tag: String? {
        switch note.standing {
        case .yours: nil
        case .plan: "planned"
        case .guess: GuessOutline.words
        }
    }
}

/// The day's thread, down the page: times on the left, the thread, and each stop as a quiet block
/// as tall as the time spent there.
struct TrailColumn: View {
    let rows: [TrailRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                TrailRowView(row: row)
            }
        }
    }
}

private struct TrailRowView: View {
    let row: TrailRow

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(time)
                .font(.caption.monospacedDigit())
                .foregroundStyle(isAhead ? Color.ariTertiary.opacity(0.7) : .ariTertiary)
                .frame(width: 44, alignment: .trailing)
                .padding(.top, timeTop)
            ThreadSegment(kind: segment, height: height)
                .frame(width: 26)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height, alignment: .top)
        .accessibilityElement(children: .combine)
    }

    private var isAhead: Bool { if case .ahead = row { true } else { false } }

    private var time: String {
        switch row {
        case .stop(let stop, _, _): stop.arrivedAt.map(LifeCalendar.clock) ?? ""
        case .ahead(let time, _, _, _), .start(let time, _): time
        case .move: ""
        }
    }

    private var timeTop: CGFloat { if case .stop = row { 12 } else { 2 } }

    private var segment: ThreadSegment.Kind {
        switch row {
        case .stop(_, let now, _): now ? .now : .knot
        case .move: .travelled
        case .ahead: .ahead
        case .start: .start
        }
    }

    private var height: CGFloat {
        switch row {
        case .stop(let stop, _, let note):
            max(58, min(118, 40 + CGFloat(stop.minutes) * 0.28)) + (note == nil ? 0 : 26)
        case .move: 34
        case .ahead: 50
        case .start: 26
        }
    }

    @ViewBuilder
    private var content: some View {
        switch row {
        case .stop(let stop, let now, let note):
            NavigationLink(value: LifeRoute.place(stop.place)) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(stop.title).font(.ariName).foregroundStyle(.ariText).lineLimit(1)
                        if now {
                            Text("now")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.ariBackground)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Color.ariBone, in: Capsule())
                        }
                    }
                    Text(LifeReading.stopDetail(stop)).font(.footnote).foregroundStyle(.ariTertiary)
                        .lineLimit(1)
                    if let note { TrailNoteChip(note: note).padding(.top, 4) }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    Color.ariSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .padding(.vertical, 3)
            }
            .buttonStyle(.plain)
        case .move(let text):
            Text(text)
                .font(.caption)
                .foregroundStyle(.ariTertiary)
                .padding(.leading, 4)
                .frame(maxHeight: .infinity)
        case .ahead(_, let title, let place, let standing):
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 0) {
                    if standing == .guess {
                        Text(title).font(.subheadline).foregroundStyle(.ariSecondary)
                            .background {
                                GuessOutline().padding(.horizontal, -7).padding(.vertical, -2.5)
                            }
                            .padding(.leading, 7)
                    } else {
                        Text(title).font(.subheadline)
                            .foregroundStyle(standing == .plan ? .ariTertiary : .ariSecondary)
                    }
                    switch standing {
                    case .yours: EmptyView()
                    case .plan: aheadTag("planned")
                    case .guess: aheadTag(GuessOutline.words)
                    }
                }
                .lineLimit(1)
                if let place { Text(place).font(.caption).foregroundStyle(.ariTertiary) }
            }
            .padding(.leading, 4)
        case .start(_, let text):
            Text(text).font(.caption).foregroundStyle(.ariTertiary).padding(.leading, 4)
                .padding(.top, 2)
        }
    }

    /// "  ·  my guess" beside one of Kumo's items still ahead, as the Desk's day tags it.
    private func aheadTag(_ text: String) -> some View {
        Text("  ·  \(text)").font(.footnote).foregroundStyle(.ariTertiary)
    }
}

// MARK: - The week and the month, on the lit map

private struct RangeOnMap: View {
    let range: DayRange
    let story: LifeDays?

    @Environment(LifeFinder.self) private var finder
    @Environment(LifePlaces.self) private var places: LifePlaces?

    var body: some View {
        @Bindable var finder = finder
        LifeOverMap(sheetHeight: range.zoom == .week ? 372 : 396) {
            LifeMapView(scene: LitMap.scene(range, places: places, kumo: range.zoom == .week))
        } under: {
            ZoomScale(zoom: $finder.zoom, wide: true)
        } sheet: {
            if range.zoom == .week { week } else { month }
        }
        .task(id: range) {
            await places?.refresh(range)
        }
    }

    /// The range's days up to today, newest first.
    private var shownDays: [String] {
        LifeCalendar.days(in: range).filter { $0 <= finder.today }.reversed()
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetTitle(
                title: range.to >= finder.today ? "Your week" : "That week",
                detail: Self.span(range))
            if let line = story?.line {
                KumoSays(mood: .calm, text: line, size: 30)
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(shownDays, id: \.self) { day in
                    Button {
                        withAnimation(.smooth(duration: 0.3)) {
                            finder.day = day
                            finder.zoom = .day
                        }
                    } label: {
                        WeekDayRow(
                            day: day, thread: story?[day]?.thread ?? places?.days[day],
                            gist: story?[day]?.gist,
                            today: day == finder.today)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var month: some View {
        let list = places?.places[range] ?? []
        let new = list.filter { LifeCalendar.day($0.firstVisit.date) >= range.from }.count
        let chapter = story?.spans.last { $0.touches(range, today: finder.today) }
        let now = LifeCalendar.month(of: finder.today)
        return VStack(alignment: .leading, spacing: 16) {
            SheetTitle(
                title: LifeCalendar.format(range.from, "MMMM"),
                detail: list.isEmpty ? "" : "\(list.count) places\(new > 0 ? " · \(new) new" : "")")
            if let chapter {
                NavigationLink(value: LifeRoute.chapter(chapter)) {
                    ChapterRow(
                        name: chapter.title,
                        detail: ChapterWords.since(chapter, today: finder.today),
                        from: ChapterWords.from(chapter, year: range.from),
                        to: ChapterWords.to(chapter, year: range.from, today: finder.today),
                        now: now, current: chapter.ended == nil, letters: true)
                }
                .buttonStyle(.plain)
            }
            if let line = story?.line {
                KumoSays(mood: .calm, text: line, size: 30)
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(weeks, id: \.self) { monday in
                    if let gist = story?.weeks.first(where: { $0.from == monday })?.line {
                        Button {
                            withAnimation(.smooth(duration: 0.3)) {
                                finder.day = min(LifeCalendar.adding(6, to: monday), finder.today)
                                finder.zoom = .week
                            }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(Self.weekSpan(monday))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.ariTertiary)
                                    .frame(width: 52, alignment: .leading)
                                Text(gist)
                                    .font(.system(.subheadline, design: .serif))
                                    .foregroundStyle(
                                        monday == weeks.first ? Color.ariText : .ariSecondary
                                    )
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            NavigationPlacesLink(range: range)
        }
    }

    /// The Mondays of the month's weeks up to today, newest first.
    private var weeks: [String] {
        var mondays: [String] = []
        var day = LifeCalendar.range(.week, around: range.from).from
        while day <= min(range.to, finder.today) {
            mondays.append(day)
            day = LifeCalendar.adding(7, to: day)
        }
        return mondays.reversed()
    }

    static func span(_ range: DayRange) -> String {
        let sameMonth = range.from.prefix(7) == range.to.prefix(7)
        return sameMonth
            ? "\(LifeCalendar.format(range.from, "d")) – \(LifeCalendar.format(range.to, "d MMMM"))"
            : "\(LifeCalendar.format(range.from, "d MMM")) – \(LifeCalendar.format(range.to, "d MMM"))"
    }

    static func weekSpan(_ monday: String) -> String {
        "\(LifeCalendar.format(monday, "d")) – \(LifeCalendar.format(LifeCalendar.adding(6, to: monday), "d"))"
    }
}

/// "Where the month went": the places ranked, one tap from the month's sheet.
private struct NavigationPlacesLink: View {
    let range: DayRange
    @Environment(LifeFinder.self) private var finder

    var body: some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) { finder.section = .places }
        } label: {
            HStack(spacing: 4) {
                Text("Where the time went")
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(.footnote)
            .foregroundStyle(.ariTertiary)
        }
        .buttonStyle(.plain)
    }
}

/// A day of the week: its name, its places as a short thread, and its journal line.
private struct WeekDayRow: View {
    let day: String
    let thread: PlaceDay?
    let gist: String?
    let today: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text(LifeCalendar.format(day, "EEE")).font(.caption.weight(.semibold))
                Text(LifeCalendar.format(day, "d")).font(.caption2.monospacedDigit())
            }
            .foregroundStyle(today ? Color.ariText : .ariTertiary)
            .frame(width: 30)
            VStack(alignment: .leading, spacing: 5) {
                DayStrip(stops: thread.map(DayStrip.hours) ?? [], now: today ? Self.nowHours : nil)
                Text(gist ?? (thread.map(LifeReading.daySubtitle) ?? " "))
                    .font(gist == nil ? .footnote : .system(.subheadline, design: .serif))
                    .foregroundStyle(today ? Color.ariText : .ariSecondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private static var nowHours: Double {
        let now = DeskClock.now()
        let parts = LifeCalendar.calendar.dateComponents([.hour, .minute], from: now)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }
}

/// The lit map for a range: the city, lit by where the time went, home included, its main places
/// named, and Kumo where you are for the week.
enum LitMap {
    @MainActor
    static func scene(_ range: DayRange, places: LifePlaces?, kumo: Bool, fullScreen: Bool = true)
        -> MapScene
    {
        let cells = places?.heats[range]?.cells ?? []
        let list = places?.places[range] ?? []
        let home = list.first { $0.kind == .home } ?? places?.home
        // Trips away would stretch the city to a continent: only what's near home frames it.
        let near = list.filter { place in
            guard let home else { return true }
            return abs(place.latitude - home.latitude) < 0.4
                && abs(place.longitude - home.longitude) < 0.7
        }
        let named = near.filter { $0.name != nil }.prefix(7)
        let here = near.first(where: \.here)
        let labels = named.map { place in
            MapScene.Label(
                text: place
                    == named.first(where: { $0.kind != .home && $0.kind != .work && $0.hours < 4 })
                    ? "\(place.title) · \(LifeReading.hours(place.hours))" : place.title,
                // Kumo stands over where you are, so its name goes under, as everywhere.
                coordinate: .init(place))
        }
        let points = near.prefix(12).map(CLLocationCoordinate2D.init)
        let region =
            MKCoordinateRegion.around(points, pad: 1.25, least: 0.03)
            ?? MKCoordinateRegion.around(
                cells.prefix(20).map { .init(latitude: $0.latitude, longitude: $0.longitude) },
                pad: 1.3)
            ?? MKCoordinateRegion(
                center: .init(latitude: 51.5, longitude: -0.12),
                span: .init(latitudeDelta: 0.2, longitudeDelta: 0.3))
        // The map fills the screen and the sheet covers its lower half: look a little lower.
        let lifted =
            !fullScreen
            ? region
            : MKCoordinateRegion(
                center: .init(
                    latitude: region.center.latitude - region.span.latitudeDelta * 0.45,
                    longitude: region.center.longitude),
                span: .init(
                    latitudeDelta: region.span.latitudeDelta * 2.4,
                    longitudeDelta: region.span.longitudeDelta * 1.2))
        return MapScene(
            region: lifted, glows: cells.prefix(160).map(MapScene.Glow.init), labels: Array(labels),
            kumo: kumo ? here.map(CLLocationCoordinate2D.init) : nil, kumoSize: 34)
    }
}

/// How a chapter sits on its year's thread.
enum ChapterWords {
    static func since(_ chapter: ChapterSpan, today: String) -> String {
        let began = LifeCalendar.format(chapter.began, "MMMM")
        guard let ended = chapter.ended else { return "Since \(began) · you're in it" }
        return "\(began) – \(LifeCalendar.format(ended, "MMMM"))"
    }

    /// Months from the January of `year`'s year, clamped to it.
    static func from(_ chapter: ChapterSpan, year: String) -> Double {
        chapter.began.prefix(4) < year.prefix(4) ? 0 : LifeCalendar.month(of: chapter.began)
    }

    static func to(_ chapter: ChapterSpan, year: String, today: String) -> Double {
        let end = chapter.ended ?? today
        return end.prefix(4) > year.prefix(4) ? 12 : LifeCalendar.month(of: end)
    }
}

// MARK: - The year, on a globe

private struct YearOnGlobe: View {
    let range: DayRange
    let story: LifeDays?

    @Environment(LifeFinder.self) private var finder
    @Environment(LifePlaces.self) private var places: LifePlaces?

    var body: some View {
        @Bindable var finder = finder
        let trips =
            story?.trips
            ?? (places?.trips ?? []).filter { $0.to >= range.from && $0.from <= range.to }
        LifeOverMap(sheetHeight: 400) {
            LifeMapView(scene: scene(trips))
        } under: {
            ZoomScale(zoom: $finder.zoom, wide: true)
        } sheet: {
            sheet(trips)
        }
        .task(id: range) {
            await places?.refresh(range)
            await places?.refreshTrips(from: range.from, to: range.to)
        }
    }

    private func scene(_ trips: [AwayTrip]) -> MapScene {
        let home = places?.home
        let homePoint = home.map(CLLocationCoordinate2D.init)
        let tripPoints = trips.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        }
        let all = (homePoint.map { [$0] } ?? []) + tripPoints
        let centre =
            MKCoordinateRegion.around(all, pad: 1)?.center ?? .init(latitude: 30, longitude: 20)
        var labels: [MapScene.Label] = []
        if let homePoint {
            labels.append(
                MapScene.Label(text: "Home", coordinate: homePoint, below: false, strong: true))
        }
        labels += GlobeNames.labels(
            trips: trips, places: places?.places[range] ?? [], home: home)
        return MapScene(
            region: MKCoordinateRegion(
                center: centre, span: .init(latitudeDelta: 90, longitudeDelta: 120)),
            globe: true,
            glows: (places?.heats[range]?.cells ?? []).prefix(60).map(MapScene.Glow.init),
            faint: homePoint.map { home in tripPoints.map { [home, $0] } } ?? [],
            labels: labels)
    }

    private func sheet(_ trips: [AwayTrip]) -> some View {
        let chapters = story?.spans ?? []
        let now = range.to >= finder.today ? LifeCalendar.month(of: finder.today) : 12
        return VStack(alignment: .leading, spacing: 15) {
            SheetTitle(
                title: LifeCalendar.format(range.from, "yyyy"),
                detail: [
                    chapters.isEmpty
                        ? nil : "\(chapters.count) chapter\(chapters.count == 1 ? "" : "s")",
                    "\(trips.count) trip\(trips.count == 1 ? "" : "s")",
                ].compactMap(\.self).joined(separator: " · "))
            if let line = story?.line {
                KumoSays(mood: .calm, text: line, size: 30)
            }
            if !chapters.isEmpty {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 12) {
                        Color.clear.frame(width: 158, height: 1)
                        MonthLetters(now: now)
                    }
                    ForEach(chapters) { chapter in
                        let inside = trips.filter {
                            $0.from >= chapter.began && $0.from <= (chapter.ended ?? finder.today)
                        }
                        NavigationLink(value: LifeRoute.chapter(chapter)) {
                            ChapterRow(
                                name: chapter.title,
                                detail: inside.isEmpty
                                    ? "At home"
                                    : Array(Set(inside.map(\.title))).sorted().joined(
                                        separator: " · "),
                                from: ChapterWords.from(chapter, year: range.from),
                                to: ChapterWords.to(chapter, year: range.from, today: finder.today),
                                trips: inside.map { LifeCalendar.month(of: $0.from) },
                                now: now, current: chapter.ended == nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                ForEach(trips) { trip in
                    NavigationLink(value: LifeRoute.trip(trip)) { TripLine(trip: trip) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// The year globe's names, by how far out you are: a country each at the globe's height, one name
/// however many trips went there; the trips' towns once you're over a region; your named places
/// once you're over a town. So as places get named, the globe never crowds.
enum GlobeNames {
    /// The globe and a continent: countries.
    static let countries = 22.0...1_000
    /// A region: the trips' towns.
    static let towns = 1.2...22.0
    /// A town and closer: places.
    static let places = 0.0...1.2

    static func labels(trips: [AwayTrip], places: [Place], home: Place?) -> [MapScene.Label] {
        var labels: [MapScene.Label] = []
        // Most days first, so the biggest trips win the room.
        let byCountry = Dictionary(grouping: trips) { $0.title }
        for (country, list) in byCountry.sorted(by: {
            $0.value.map(\.days).reduce(0, +) > $1.value.map(\.days).reduce(0, +)
        }) {
            guard let main = list.max(by: { $0.days < $1.days }) else { continue }
            let days = list.map(\.days).reduce(0, +)
            labels.append(
                MapScene.Label(
                    text: list.count == 1
                        ? "\(country) · \(days) days" : "\(country) · \(list.count) trips",
                    coordinate: .init(latitude: main.latitude, longitude: main.longitude),
                    within: countries))
        }
        for trip in trips.sorted(by: { $0.days > $1.days }) {
            labels.append(
                MapScene.Label(
                    text: "\(trip.cities.first ?? trip.title) · \(trip.days) days",
                    coordinate: .init(latitude: trip.latitude, longitude: trip.longitude),
                    within: towns))
        }
        for place in places.prefix(60) where place.kind != .home && place.name != nil {
            labels.append(
                MapScene.Label(text: place.title, coordinate: .init(place), within: Self.places))
        }
        return labels
    }
}

/// A trip as a line: where, and when.
struct TripLine: View {
    let trip: AwayTrip

    var body: some View {
        HStack {
            Circle().fill(lampColor).frame(width: 7, height: 7)
            Text(trip.title).font(.ariName).foregroundStyle(.ariText)
            Text(trip.cities.prefix(2).joined(separator: " & ")).font(.caption).foregroundStyle(
                .ariSecondary)
            Spacer()
            Text(LifeReading.tripWhen(trip)).font(.caption).foregroundStyle(.ariTertiary)
        }
        .contentShape(Rectangle())
    }
}
