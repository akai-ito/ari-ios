import AriKit
import SwiftUI

/// Where Life goes within its tab.
enum LifeRoute: Hashable {
    case place(PlaceID)
    case visits(PlaceID)
    case trip(AwayTrip)
    case chapter(ChapterSpan)
    case person(PersonID)
    case contacts
    case page(PageAddress)
    case history
}

/// What the top of Life holds: the section you're on and what you're searching for.
@MainActor
@Observable
final class LifeFinder {
    var section = LifeSection.days
    var query = ""
    /// The field has the keyboard, or a search is showing.
    var searching = false
    var zoom = LifeZoom.day
    /// The day Days looks at, `YYYY-MM-DD`.
    var day = LifeCalendar.day(DeskClock.now())

    var today: String { LifeCalendar.day(DeskClock.now()) }
}

/// Life: a search on top, where Kumo answers first, then Days, Places, People, Going on and Made.
/// What Kumo knows about your days, places and people, read as your life rather than as shelves.
struct LifeView: View {
    let session: Session
    let memory: Memory?
    @Binding var path: [LifeRoute]

    @State private var finder = LifeFinder()
    @State private var opened: OpenedMotion?
    @State private var made: MadeID?
    @Namespace private var space

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if finder.searching {
                    LifeSearchPage()
                } else {
                    switch finder.section {
                    case .days: DaysView(session: session)
                    case .places: YourPlacesView()
                    case .people: PeopleView()
                    case .goingOn: GoingOnView()
                    case .made: MadeView { made = $0 }
                    }
                }
            }
            .background(Color.ariBackground)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LifeRoute.self) { route in
                destination(route)
            }
        }
        .environment(finder)
        .environment(
            \.motionOpener,
            MotionOpener(namespace: space) { id, source in
                opened = OpenedMotion(id: id, source: source)
            }
        )
        .motionCover($opened, in: space)
        .fullScreenCover(item: $made) { MadePageView(id: $0) }
        #if DEBUG
            .task {
                LifeStills.open(finder, path: $path)
                // As In motion and the Library opened them.
                if let id = DebugScript.motion {
                    finder.section = .goingOn
                    opened = OpenedMotion(id: MotionID(id), source: "row \(id)")
                }
                if DebugScript.motionRoute == "history" {
                    finder.section = .goingOn
                    path = [.history]
                }
                if let page = DebugScript.page { path = [.page(page)] }
            }
        #endif
    }

    @ViewBuilder
    private func destination(_ route: LifeRoute) -> some View {
        switch route {
        case .place(let id): PlacePageView(id: id)
        case .visits(let id): VisitsView(id: id)
        case .trip(let trip): TripPageView(trip: trip, memory: memory)
        case .chapter(let chapter): ChapterPageView(chapter: chapter, memory: memory)
        case .person(let id): PersonPageView(id: id)
        case .contacts: ContactsSettingsView()
        case .page(let address): PageView(memory: memory, address: address)
        case .history: HistoryView()
        }
    }
}

// MARK: - The top: search, then the sections

/// Search your life, or ask. With the keyboard up, the sections step aside for the answer.
struct LifeSearchField: View {
    @Environment(LifeFinder.self) private var finder
    @Environment(LifeSearch.self) private var search: LifeSearch?
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var finder = finder
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.ariTertiary)
                    .accessibilityHidden(true)
                TextField(
                    "", text: $finder.query,
                    prompt: Text("Search your life, or ask").foregroundStyle(Color.ariTertiary)
                )
                .focused($focused)
                .submitLabel(.search)
                .foregroundStyle(.ariText)
                .onSubmit { Task { await search?.search(finder.query) } }
                if finder.query.isEmpty {
                    Button {
                        focused = true
                    } label: {
                        Image(systemName: "mic").foregroundStyle(.ariTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ask aloud: the keyboard's microphone")
                } else {
                    Button {
                        finder.query = ""
                        search?.clear()
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.ariTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            .font(.body)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Color.ariField.opacity(0.92), in: Capsule())
            if finder.searching {
                Button("Cancel") {
                    focused = false
                    finder.query = ""
                    search?.clear()
                    withAnimation(.smooth(duration: 0.25)) { finder.searching = false }
                }
                .font(.body)
                .foregroundStyle(.ariSecondary)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onChange(of: focused) { _, focused in
            if focused { withAnimation(.smooth(duration: 0.25)) { finder.searching = true } }
        }
        .onAppear { if finder.searching, finder.query.isEmpty { focused = true } }
    }
}

/// The search field, then the sections, the one you're on lit.
struct LifeTop: View {
    @Environment(LifeFinder.self) private var finder

    var body: some View {
        @Bindable var finder = finder
        VStack(alignment: .leading, spacing: 12) {
            LifeSearchField()
            SectionsRow(section: $finder.section)
        }
    }
}

/// A section of Life that scrolls, with the search and the sections at the top.
struct LifeScroll<Content: View>: View {
    var spacing: CGFloat = 20
    var refresh: (() async -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                LifeTop()
                OfflineLine()
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .refreshable { await refresh?() }
    }
}

/// A section of Life over the full-screen lit map: the search and the sections float at the top,
/// anything else under them, and a sheet rests at the bottom.
struct LifeOverMap<Ground: View, Under: View, Sheet: View>: View {
    let sheetHeight: CGFloat
    @ViewBuilder var ground: Ground
    @ViewBuilder var under: Under
    @ViewBuilder var sheet: Sheet

    /// The bottom of the controls at the top and the top of the sheet, in global coordinates, so
    /// the map's names stay between them.
    @State private var controlsBottom: CGFloat?
    @State private var sheetTop: CGFloat?

    var body: some View {
        ZStack(alignment: .top) {
            ground
                .ignoresSafeArea()
                .environment(\.lifeMapClear, clear)
            LinearGradient(
                stops: [
                    .init(color: Color.ariBackground.opacity(0.96), location: 0),
                    .init(color: Color.ariBackground.opacity(0.8), location: 0.55),
                    .init(color: Color.ariBackground.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            .frame(height: 250)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            VStack(spacing: 12) {
                LifeTop()
                under
            }
            .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .global).maxY
            } action: {
                controlsBottom = $0
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            RestingSheet(height: sheetHeight, onTop: { sheetTop = $0 }) { sheet }
        }
        .background(Color.ariBackground)
    }

    /// Between the controls and the sheet, with a little room each side.
    private var clear: ClosedRange<CGFloat>? {
        guard let top = controlsBottom, let bottom = sheetTop else { return nil }
        let (lower, upper) = (top + 6, bottom - 6)
        return lower < upper ? lower...upper : nil
    }
}

/// Something Life can't show yet, said plainly.
struct LifeQuiet: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.ariBody)
            .foregroundStyle(.ariTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
    }
}
