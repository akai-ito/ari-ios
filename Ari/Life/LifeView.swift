import AriKit
import SwiftUI

/// Where Life goes: each a full page with a back button.
enum LifeRoute: Hashable {
    case day(Day)
    case place(String)
    case person(String)
    case page(String)
    case shelf(Wire.Shelf)
    case motion(String)
    case made(String)
    case aboutYou
    case recent
}

/// Life: your days, places, people, what's going on and what Kumo keeps, with a search over all of
/// it that Kumo answers first.
struct LifeView: View {
    var opening: Binding<String?> = .constant(nil)

    @Environment(Store.self) private var store
    @State private var path = NavigationPath()
    @State private var section = Section.days
    @State private var query = ""
    @State private var searching = false

    enum Section: String, CaseIterable, Identifiable {
        case days = "Days"
        case places = "Places"
        case people = "People"
        case goingOn = "Going on"
        case library = "Library"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Section", selection: $section) {
                        ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    Group {
                        switch section {
                        case .days: DaysSection()
                        case .places: PlacesSection()
                        case .people: PeopleSection()
                        case .goingOn: GoingOnSection()
                        case .library: LibrarySection()
                        }
                    }
                    .transition(.opacity)
                }
                .padding(.vertical, 12)
                .animation(.snappy(duration: 0.25), value: section)
            }
            .background(.ariBackground)
            .navigationTitle("Life")
            .searchable(text: $query, isPresented: $searching, prompt: "Search your life")
            .onSubmit(of: .search) { if !query.isEmpty { searching = true } }
            .overlay {
                if searching, !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    LifeSearchResults(query: query)
                        .background(.ariBackground)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: LifeRoute.aboutYou) {
                        Image(systemName: "person.crop.circle")
                    }
                    .accessibilityLabel("What Kumo knows about you")
                }
            }
            .onChange(of: opening.wrappedValue, initial: true) { _, address in
                guard let address else { return }
                path.append(LifeRoute.page(address))
                opening.wrappedValue = nil
            }
            .navigationDestination(for: LifeRoute.self) { route in
                switch route {
                case .day(let day): DayPage(day: day)
                case .place(let id): PlacePageView(id: id)
                case .person(let address): PersonPageView(address: address)
                case .page(let address): MemoryPageView(address: address)
                case .shelf(let shelf): ShelfPage(shelf: shelf)
                case .motion(let id): MotionPage(id: id)
                case .made(let id): MadePage(id: id)
                case .aboutYou: AboutYouPage()
                case .recent: RecentChangesPage()
                }
            }
        }
    }
}

/// A search over your life, with Kumo's answer above what it found.
private struct LifeSearchResults: View {
    let query: String

    @Environment(Sync.self) private var sync
    @State private var found: Wire.LifeSearch?
    @State private var problem: String?

    var body: some View {
        List {
            if let found {
                if let answer = found.answer {
                    Text(answer).font(.system(.title3, design: .serif)).listRowSeparator(.hidden)
                }
                if !found.places.isEmpty {
                    Section("Places") {
                        ForEach(found.places, id: \.id) { place in
                            NavigationLink(value: LifeRoute.place(place.id)) {
                                Text(place.shownName)
                            }
                        }
                    }
                }
                if !found.people.isEmpty {
                    Section("People") {
                        ForEach(found.people, id: \.address) { person in
                            NavigationLink(value: LifeRoute.person(person.address)) {
                                Text(person.name)
                            }
                        }
                    }
                }
                if !found.goingOn.isEmpty {
                    Section("Going on") {
                        ForEach(found.goingOn, id: \.id) { motion in
                            NavigationLink(value: LifeRoute.motion(motion.id)) {
                                Text(motion.title)
                            }
                        }
                    }
                }
                if !found.found.isEmpty {
                    Section("In memory and past chats") {
                        Text(found.found).font(.footnote).foregroundStyle(.ariSecondary)
                    }
                }
            } else if let problem {
                Text(problem).foregroundStyle(.ariSecondary)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(350))
            do {
                found = try await sync.ito.searchLife(query: query)
                problem = nil
            } catch {
                problem = (error as? ItoProblem)?.title ?? "Couldn't search."
            }
        }
    }
}

extension Wire.Place {
    /// What to call it: its name, Apple's for it, or where it is.
    var shownName: String {
        name ?? appleName ?? locality.map { "A spot in \($0)" } ?? "Somewhere"
    }
}

/// A heading over part of Life, quiet, with room around it.
struct LifeHeading: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.ariTertiary)
            .padding(.horizontal, 20)
            .padding(.top, 6)
    }
}

/// A row in a Life list: a title, a line under it, and a chevron.
struct LifeRow: View {
    let title: String
    var detail: String?
    var trailing: String?

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(.ariText)
                if let detail, !detail.isEmpty {
                    Text(detail).font(.footnote).foregroundStyle(.ariSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.footnote.monospacedDigit()).foregroundStyle(.ariTertiary)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(
                .ariTertiary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}
