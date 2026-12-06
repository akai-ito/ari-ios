import AriKit
import SwiftUI

// Life on the Mac: Journal, Places, People and Made, each a list beside a page, drawn with the
// phone's own pages. What only the phone does (Going on, ordering circles, Contacts, places
// capture) stays there.

/// A list beside a page: the Mac's middle column, then what it opens.
private struct ListBeside<List: View, Page: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var list: List
    @ViewBuilder var page: Page

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.ariHeading).foregroundStyle(.ariText)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.ariTertiary)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 10)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) { list }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 16)
                }
                .scrollIndicators(.never)
            }
            .frame(width: 290)
            .background(Color.ariBackground)
            Divider()
            NavigationStack {
                page
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.ariBackground)
                    .modifier(LifeDestinations())
            }
        }
        .environment(\.lifeShowsTop, false)
    }
}

/// A row of the middle column, lit when it's the one open.
private struct ListRow<Content: View>: View {
    let selected: Bool
    let open: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: open) {
            content
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    selected ? Color.white.opacity(0.08) : .clear, in: .rect(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Where Life's links go inside a page: a place, a person, a trip, a page of memory.
private struct LifeDestinations: ViewModifier {
    @Environment(Memory.self) private var memory: Memory?

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: LifeRoute.self) { route in
                Group {
                    switch route {
                    case .place(let id): PlacePageView(id: id)
                    case .visits(let id): VisitsView(id: id)
                    case .trip(let trip): TripPageView(trip: trip, memory: memory)
                    case .chapter(let chapter): ChapterPageView(chapter: chapter, memory: memory)
                    case .person(let id): PersonPageView(id: id)
                    case .page(let address): PageView(memory: memory, address: address)
                    case .history: HistoryView()
                    case .motions(let section): MotionSectionPage(section: section)
                    case .journal: ShelfView(memory: memory, shelf: "journal")
                    case .contacts:
                        LifeQuiet(text: "Contacts are kept on your phone.").padding(30)
                    }
                }
                .background(Color.ariBackground)
            }
            .modifier(KeptDestinations(memory: memory))
    }
}

// MARK: - Journal

/// Your journal: the days, each with its little dotted day, beside the day's entry as Kumo wrote
/// it while you slept.
struct JournalPane: View {
    let session: Session

    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?
    @Environment(Memory.self) private var memory: Memory?
    @State private var chosen: String?

    var body: some View {
        let range = Self.range
        let days = (summaries?.days[range]?.days ?? []).filter {
            $0.journal != nil || $0.gist != nil
        }
        .sorted { $0.day > $1.day }
        ListBeside(title: "Journal", subtitle: "Written each night while you sleep") {
            ForEach(Self.months(days), id: \.title) { month in
                Text(month.title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.ariTertiary)
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                ForEach(month.days, id: \.day) { day in
                    ListRow(selected: (chosen ?? days.first?.day) == day.day) {
                        chosen = day.day
                    } content: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(LifeCalendar.format(day.day, "EEE d"))
                                .font(.caption2)
                                .foregroundStyle(.ariTertiary)
                            Text(day.gist ?? "The day, in your journal")
                                .font(.system(.body, design: .serif))
                                .foregroundStyle(.ariText)
                                .lineLimit(2)
                            DayStrip(stops: day.thread.map(DayStrip.hours) ?? [])
                                .frame(height: 8)
                        }
                    }
                }
            }
            if days.isEmpty {
                LifeQuiet(
                    text: "Nothing yet. \(LeadName.current) writes the day here after it dreams."
                )
                .padding(.horizontal, 10)
            }
        } page: {
            if let day = days.first(where: { $0.day == (chosen ?? days.first?.day) }) {
                PageView(
                    memory: memory,
                    address: day.journal ?? PageAddress("memory:journal/\(day.day)")
                )
                .id(day.day)
            } else {
                Color.clear
            }
        }
        .task { await summaries?.refresh(range) }
    }

    /// The last three months, as the journal is read.
    private static var range: DayRange {
        let today = LifeCalendar.day(DeskClock.now())
        return DayRange(from: LifeCalendar.adding(-90, to: today), to: today, zoom: .month)
    }

    private static func months(_ days: [LifeDay]) -> [(title: String, days: [LifeDay])] {
        var months: [(title: String, days: [LifeDay])] = []
        for day in days {
            let title = LifeCalendar.format(day.day, "MMMM")
            if months.last?.title == title {
                months[months.count - 1].days.append(day)
            } else {
                months.append((title, [day]))
            }
        }
        return months
    }
}

// MARK: - Places

/// Places: the phone's Days, from today's thread of places out to the year on the globe, with
/// its own zoom at the top.
struct PlacesPane: View {
    let session: Session

    @Environment(LifeFinder.self) private var finder

    var body: some View {
        NavigationStack {
            DaysView(session: session)
                .background(Color.ariBackground)
                .modifier(LifeDestinations())
        }
        .environment(\.lifeShowsTop, false)
        .navigationTitle("Places")
        .onAppear { if finder.zoom == .day { finder.zoom = .year } }
    }
}

// MARK: - People

/// Your people in your circles, beside the one you're looking at.
struct PeoplePane: View {
    @Environment(LifePeople.self) private var people: LifePeople?
    @Environment(LifeFinder.self) private var finder
    @State private var chosen: PersonID?

    var body: some View {
        let circles = people?.people?.circles ?? []
        let first = circles.first?.people.first?.id
        ListBeside(title: "People", subtitle: subtitle) {
            ForEach(circles) { circle in
                Text(circle.name.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.ariTertiary)
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                ForEach(circle.people) { person in
                    ListRow(selected: (chosen ?? first) == person.id) {
                        chosen = person.id
                    } content: {
                        PersonRow(person: person, today: finder.today)
                    }
                }
            }
            if case .failed(let error) = people?.load {
                LifeQuiet(text: "Couldn't reach your box: \(error.plainWords)")
                    .padding(.horizontal, 10)
            }
        } page: {
            if let id = chosen ?? first {
                PersonPageView(id: id).id(id)
            } else {
                Color.clear
            }
        }
        .task { await people?.refresh() }
    }

    private var subtitle: String? {
        guard let all = people?.people else { return nil }
        return "\(all.count) \(all.count == 1 ? "person" : "people"), in your circles"
    }
}

// MARK: - Made

/// What Kumo made for you, beside the page it made.
struct MadePane: View {
    let model: KumoModel

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var chosen: String?

    var body: some View {
        let all = store.made.values.sorted { ($0.changedAt, $0.id) > ($1.changedAt, $1.id) }
        ListBeside(
            title: "Made for you",
            subtitle: all.isEmpty ? nil : "Guides, comparisons, menus · \(all.count) so far"
        ) {
            ForEach(all) { page in
                ListRow(selected: (chosen ?? all.first?.id) == page.id) {
                    chosen = page.id
                } content: {
                    HStack(spacing: 12) {
                        MadeCover(page: page, longest: 200)
                            .frame(width: 54, height: 40)
                            .clipShape(.rect(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(page.title)
                                .font(.system(.callout, design: .serif).weight(.semibold))
                                .foregroundStyle(.ariText)
                                .lineLimit(2)
                            Text(LifeCalendar.format(page.changedAt, "d MMM"))
                                .font(.caption)
                                .foregroundStyle(.ariTertiary)
                        }
                    }
                }
            }
            if all.isEmpty {
                LifeQuiet(
                    text:
                        "Nothing yet. When \(LeadName.current) makes you a page, such as a guide for a visit, it's kept here."
                )
                .padding(.horizontal, 10)
            }
        } page: {
            if let id = chosen ?? all.first?.id {
                MadePageView(id: id).id(id)
            } else {
                Color.clear
            }
        }
        .task {
            let store = store
            await sync.refresh { ito async throws(ItoProblem) in
                let made = try await ito.listMade()
                await MainActor.run { store.take(made) }
            }
        }
    }
}
