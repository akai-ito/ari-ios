import AriKit
import SwiftUI

/// Your days: a week, a month or a year, with Kumo's line for it, a line for each week of a month,
/// and each day's line from the journal and how many places it took you.
struct DaysSection: View {
    @Environment(Sync.self) private var sync
    @State private var zoom = Zoom.week
    @State private var offset = 0
    @State private var read: Wire.LifeDays?

    enum Zoom: String, CaseIterable, Identifiable {
        case week = "Week"
        case month = "Month"
        case year = "Year"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button("Earlier", systemImage: "chevron.left") { offset -= 1 }
                    .labelStyle(.iconOnly)
                Spacer()
                Picker("Zoom", selection: $zoom) {
                    ForEach(Zoom.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                Text(title).font(.headline).foregroundStyle(.ariText)
                Spacer()
                Button("Later", systemImage: "chevron.right") { offset += 1 }
                    .labelStyle(.iconOnly)
                    .disabled(offset >= 0)
            }
            .padding(.horizontal, 20)
            if let line = read?.line {
                Text(line)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(.ariText)
                    .padding(.horizontal, 20)
                    .transition(.opacity)
            }
            if let weeks = read?.weeks, !weeks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(weeks, id: \.start) { week in
                        HStack(alignment: .firstTextBaseline) {
                            Text(
                                week.start.start()?.formatted(.dateTime.day().month(.abbreviated))
                                    ?? week.start.rawValue
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.ariTertiary)
                            .frame(width: 56, alignment: .leading)
                            Text(week.line ?? "").font(.subheadline).foregroundStyle(.ariSecondary)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            if let trips = read?.trips, !trips.isEmpty {
                LifeHeading(title: "Away")
                ForEach(trips, id: \.id) { trip in
                    LifeRow(
                        title: (trip.cities + trip.countries).prefix(3).joined(separator: ", "),
                        detail: "\(trip.days) days · \(trip.kilometres) km")
                }
            }
            LifeHeading(title: "Days")
            LazyVStack(spacing: 0) {
                ForEach(read?.days ?? [], id: \.day) { day in
                    NavigationLink(value: LifeRoute.day(day.day)) {
                        LifeRow(
                            title: day.day.start()?.formatted(
                                .dateTime.weekday(.wide).day().month(.wide)) ?? day.day.rawValue,
                            detail: day.gist,
                            trailing: day.places.map { $0 == 0 ? nil : "\($0) places" } ?? nil)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: read?.line)
        .task(id: "\(zoom.rawValue)\(offset)") { await load() }
    }

    private var range: (Day, Day) {
        let calendar = Calendar.current
        let now = Date.now
        switch zoom {
        case .week:
            let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
            let first = calendar.date(byAdding: .weekOfYear, value: offset, to: start) ?? start
            return (Day(first), Day(first).adding(days: 6))
        case .month:
            let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
            let first = calendar.date(byAdding: .month, value: offset, to: start) ?? start
            let last =
                calendar.date(byAdding: DateComponents(month: 1, day: -1), to: first) ?? first
            return (Day(first), Day(last))
        case .year:
            let start = calendar.dateInterval(of: .year, for: now)?.start ?? now
            let first = calendar.date(byAdding: .year, value: offset, to: start) ?? start
            let last = calendar.date(byAdding: DateComponents(year: 1, day: -1), to: first) ?? first
            return (Day(first), Day(last))
        }
    }

    private var title: String {
        let (first, last) = range
        guard let start = first.start() else { return first.rawValue }
        switch zoom {
        case .week:
            return
                "\(start.formatted(.dateTime.day().month(.abbreviated)))–\(last.start()?.formatted(.dateTime.day().month(.abbreviated)) ?? "")"
        case .month: return start.formatted(.dateTime.month(.wide).year())
        case .year: return start.formatted(.dateTime.year())
        }
    }

    private func load() async {
        let (first, last) = range
        read = try? await sync.ito.lifeDays(start: first, end: last)
    }
}

/// One day: where you went, as a thread of places and the moves between, and its journal page.
struct DayPage: View {
    let day: Day

    @Environment(Sync.self) private var sync
    @State private var thread: Wire.DayThread?

    var body: some View {
        List {
            Section {
                NavigationLink(value: LifeRoute.page("memory:journal/\(day.rawValue)")) {
                    Label("The journal", systemImage: "book")
                }
            }
            Section("Where you went") {
                if thread?.items.isEmpty ?? true {
                    Text("No places that day").foregroundStyle(.ariTertiary)
                }
                ForEach(Array((thread?.items ?? []).enumerated()), id: \.offset) { _, item in
                    if let visit = item.visit {
                        if let place = item.place {
                            NavigationLink(value: LifeRoute.place(place.id)) {
                                VisitLine(visit: visit, place: place.shownName)
                            }
                        } else {
                            VisitLine(
                                visit: visit,
                                place: visit.candidates.isEmpty
                                    ? "Somewhere" : "One of \(visit.candidates.count) places")
                        }
                    } else if let move = item.move {
                        Text(
                            "\(move.minutes) min · \(move.kilometres, format: .number.precision(.fractionLength(1))) km"
                        )
                        .font(.caption)
                        .foregroundStyle(.ariTertiary)
                    }
                }
            }
        }
        .navigationTitle(
            day.start()?.formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? day.rawValue
        )
        .navigationBarTitleDisplayMode(.inline)
        .task { thread = try? await sync.ito.dayThread(day: day) }
    }
}

struct VisitLine: View {
    let visit: Wire.Visit
    let place: String

    var body: some View {
        HStack {
            Text(visit.arrivedAt.formatted(DeskTime.time)).font(.subheadline.monospacedDigit())
                .foregroundStyle(.ariSecondary)
            Text(place)
            Spacer()
            if let left = visit.departedAt {
                Text(
                    Duration.seconds(left.timeIntervalSince(visit.arrivedAt)).formatted(
                        .units(allowed: [.hours, .minutes], width: .narrow))
                )
                .font(.caption)
                .foregroundStyle(.ariTertiary)
            }
        }
    }
}
