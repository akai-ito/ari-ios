import AriKit
import SwiftUI

/// Where Ito opens: Kumo, big, a sixth of the way down, on its cushion; its line under it, in its
/// mood; the day's light behind; and today as a thread at the foot. Three cues live in the scene:
/// - the bubble, "2 for you", only while something waits on you, which opens just that list and is
///   the only thing Kumo glances at;
/// - over Kumo's shoulder, the moon from the night's dream until you've seen it, then the sun by
///   day, low and amber in the evening, dusk once Kumo winds down from 22:00, and nothing from
///   midnight until the dream; either opens one page, last night above today's plans and what's
///   done;
/// - Kumo itself, which opens what it knows about you, or, with a soft count on it while questions
///   wait, goes straight to them;
/// - under Kumo, Plans: what Kumo will wake up for, with the next one's time.
/// From 22:00 Kumo winds down, drowsy. At night Kumo sleeps; while it dreams, its thoughts drift up and form words, and a tap watches
/// the dream as a weave. The thread opens your day. Pages push as full pages with a back button;
/// only quick actions, such as what waits on you, come up as sheets.
struct DeskScreen: View {
    let session: Session
    #if os(iOS)
        let model: AppModel
    #endif

    @Environment(Dreams.self) private var dreams: Dreams?
    @Environment(UnderstandingYou.self) private var understanding: UnderstandingYou?
    @Environment(Memory.self) private var memory: Memory?
    @State private var opened: Opened?
    /// Where the Desk is. Any value pushes, so the pages what Kumo keeps links to open too.
    @State private var path = NavigationPath()
    /// What's wrong on the server, opened from "Something's wrong ›" to see how to fix it.
    @State private var showsProblems = false
    @Environment(\.offline) private var offline
    @State private var watching = false
    /// The words that drift up while Kumo dreams: the day's subjects.
    @State private var dreamWords: [String] = []

    /// What comes up over the Desk as a sheet: quick things only.
    enum Opened: Identifiable, Equatable {
        case needsYou
        case day

        var id: String {
            switch self {
            case .needsYou: "needs"
            case .day: "day"
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            scene
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: DeskRoute.self) { route in
                    destination(route)
                }
                .modifier(KeptDestinations(memory: memory))
        }
        // For the soft count on Kumo: the questions waiting, as soon as the Desk is up.
        .task(id: understanding == nil) { await understanding?.refresh() }
    }

    private var opensQuestion: Bool {
        #if DEBUG
            DebugScript.desk == "question"
        #else
            false
        #endif
    }

    private var scene: some View {
        TimelineView(.everyMinute) { context in
            let now = DeskClock.now(context.date)
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Spacer().frame(height: geometry.size.height / 6)
                    kumo(now: now, width: geometry.size.width, top: geometry.size.height / 6)
                    words(now: now, asleep: DreamReading.asleep(now: now, state: dreams?.state))
                        .padding(.top, 34)
                    Spacer(minLength: 16)
                    thread(now: now).padding(.bottom, 30)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 28)
            .animation(
                .smooth(duration: 0.8), value: DreamReading.sky(now: now, state: dreams?.state))
        }
        .background { DayLight().ignoresSafeArea() }
        .overlay(alignment: .top) {
            topLine
                .padding(.top, 10)
                .padding(.horizontal, 24)
                .transition(.opacity)
        }
        .sheet(item: $opened) { opened in
            sheet(opened)
        }
        .sheet(isPresented: $showsProblems) { ProblemsSheet(problems: session.problems) }
        .fullScreenCover(isPresented: $watching) {
            WeaveScreen(session: session).environment(dreams)
        }
        // Once the server has nothing wrong, there's nothing left to fix.
        .onChange(of: session.problems.isEmpty) { _, fixed in
            if fixed { showsProblems = false }
        }
        .task(id: isDreaming) {
            guard isDreaming else { return }
            let day = WeaveSource.day(of: nil, now: DeskClock.now())
            let material = await WeaveSource.material(for: day, session: session)
            let words = DreamReading.words(from: material.threads)
            dreamWords = words.isEmpty ? [WeaveSource.weekday(day)] : words
        }
        .animation(.smooth(duration: 0.5), value: session.desk?.line)
        .animation(.smooth(duration: 0.35), value: session.problems)
        .animation(.smooth(duration: 0.35), value: waiting)
        .animation(.smooth(duration: 0.35), value: offline)
        .animation(.smooth(duration: 0.6), value: isDreaming)
        #if DEBUG
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch DebugScript.desk {
                case "needs", "upto": opened = .needsYou
                case "sky", "line", "done", "today", "wrong", "lower":
                    path = NavigationPath(
                        [.sky(DreamReading.sky(now: DeskClock.now(), state: dreams?.state))]
                            as [DeskRoute])
                case "plans", "plan": path = NavigationPath([.plans] as [DeskRoute])
                case "know", "tracks": path = NavigationPath([.know] as [DeskRoute])
                case "knowyou", "question": path = NavigationPath([.know, .knowYou] as [DeskRoute])
                case "everything": path = NavigationPath([.know, .everything] as [DeskRoute])
                case "day": opened = .day
                case "problems": showsProblems = true
                case "weave": watching = true
                default: break
                }
            }
        #endif
    }

    /// Kumo's mood: its line's, drowsy once it winds down for the night.
    private func mood(at now: Date) -> FaceMood {
        FaceMood(
            DreamReading.mood(session.desk?.line.map { KumoMood(rawValue: $0.mood) }, now: now))
    }

    private var mood: FaceMood { mood(at: DeskClock.now()) }

    private var waiting: Int { session.desk?.waiting.count ?? 0 }

    /// The questions Kumo would like you to explain, waiting.
    private var asking: Int { understanding?.waiting ?? 0 }

    private var isDreaming: Bool { dreams?.dreaming != nil }

    /// The top of the scene: the weather, or the offer to show it. Offline, the note that this is
    /// the copy Ari kept ("Offline · updated 14:02") takes the weather's place.
    @ViewBuilder
    private var topLine: some View {
        if offline.isOffline {
            OfflineLine(capsule: true)
        } else if let ambient = session.desk?.ambient {
            AmbientLine(ambient: ambient)
        } else {
            #if os(iOS)
                if offersWeather {
                    WeatherOffer(allow: model.whereabouts.ask, decline: model.declineWeather)
                }
            #endif
        }
    }

    /// Where the weather would sit, the first time it could: once the Desk is up, until you've
    /// answered, and never again after you closed it. Places' ask covers location first, and the
    /// weather follows its fixes, so this only offers on its own once you said Not now to places.
    #if os(iOS)
        private var offersWeather: Bool {
            DeskReading.offersWeather(
                deskUp: session.desk != nil, placesAsk: model.placesAsk,
                locationAsked: model.whereabouts.permission != .notAsked,
                declined: model.declinedWeather)
        }
    #endif

    // MARK: Kumo and its cues

    /// Kumo, which opens Getting to know you (or, while it dreams, the dream); beside it the bubble
    /// when something waits; over its shoulder the moon or the sun.
    private func kumo(now: Date, width: CGFloat, top: CGFloat) -> some View {
        let asleep = DreamReading.asleep(now: now, state: dreams?.state)
        let sky = DreamReading.sky(now: now, state: dreams?.state)
        return Button {
            if isDreaming {
                watching = true
            } else {
                // Questions waiting: straight to them, with what Kumo knows one step back.
                path = NavigationPath(asking > 0 ? [DeskRoute.know, .knowYou] : [.know])
            }
        } label: {
            Group {
                if asleep {
                    // Its z's until the dream; after it, the moon says it's done.
                    SleepingKumo(size: 150, dreaming: isDreaming, zs: sky == .none)
                } else {
                    KumoFace(
                        mood: mood(at: now), size: 150,
                        glance: waiting > 0 ? CGPoint(x: 3.6, y: 0.2) : nil)
                }
            }
            .transition(.opacity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isDreaming ? "\(LeadName.current), dreaming" : "What I know about you")
        .accessibilityValue(
            asleep
                ? "\(LeadName.current) is asleep"
                : "\(LeadName.current) looks \(mood(at: now).spoken)"
        )
        .accessibilityHint(
            isDreaming
                ? "Watch the dream"
                : asking > 0
                    ? (asking == 1 ? "1 question waiting" : "\(asking) questions waiting") : ""
        )
        .overlay(alignment: .topTrailing) {
            if asking > 0, !asleep {
                QuestionsCount(count: asking)
                    // On Kumo's crown, clear of the bubble at its eyes.
                    .offset(x: -14, y: -4)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .overlay(alignment: .bottom) {
            if isDreaming {
                // Thoughts drift up off Kumo into the space above it, and form words there: from
                // the top of the Desk down to Kumo's foot, the full width of the screen.
                let height = top + 150 * 0.92
                let head = height - 150 * 0.92 / 2 - 58
                DreamDrift(
                    words: dreamWords,
                    kumoTop: CGPoint(x: (width + 56) / 2, y: head),
                    wordCentre: CGPoint(x: (width + 56) / 2, y: max(44, head - 72)),
                    fontSize: 64
                )
                .frame(width: width + 56, height: height)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .topTrailing) {
            if waiting > 0 {
                Button {
                    opened = .needsYou
                } label: {
                    Text("\(waiting) for you")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.ariBone)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.ariBone.opacity(0.17)))
                        .overlay(
                            Capsule().strokeBorder(Color.ariBone.opacity(0.45), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .fixedSize()
                // Level with Kumo's eyes, clear of what floats above it, such as its z's.
                .offset(x: 98, y: 30)
                .accessibilityLabel(
                    waiting == 1 ? "1 thing needs you" : "\(waiting) things need you"
                )
                .transition(.opacity)
            }
        }
        .overlay(alignment: .topLeading) {
            if sky != .none {
                Button {
                    path = NavigationPath([.sky(sky)] as [DeskRoute])
                } label: {
                    SkyGlyph(sky: sky, side: 62)
                        .padding(8)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .id(sky)
                // Over Kumo's left shoulder, clear of its twinkle and z's on the right.
                .offset(x: -80, y: -46)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                .accessibilityLabel(sky.spoken)
                .accessibilityHint(
                    sky == .moon ? "What \(LeadName.current) did overnight" : "What's done today"
                )
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let next = PlanReading.next(session.desk?.plans ?? [], now: now), !asleep {
                Button {
                    path = NavigationPath([.plans] as [DeskRoute])
                } label: {
                    PlansCue(next: next, now: now)
                }
                .buttonStyle(.plain)
                // By Kumo's cushion, on the side away from the bubble.
                .offset(x: -84, y: 18)
                .transition(.opacity)
                .accessibilityLabel("Plans")
                .accessibilityValue(
                    "Next \(PlansCue.when(next.at, now: now)): \(next.shownTitle)")
            }
        }
    }

    /// Kumo's line, in its own hand, and under it, only while something on the server needs you,
    /// "Something's wrong ›". While Kumo dreams, it says so, with a way to watch. Before Kumo has a
    /// line of its own, as on a fresh install or before its first dream, a quiet greeting for the
    /// hour and its mood stands in, so the Desk never looks empty.
    private func words(now: Date, asleep: Bool) -> some View {
        VStack(spacing: 14) {
            if isDreaming {
                VStack(spacing: 10) {
                    Text("Sorting through yesterday.")
                        .font(.system(.title2, design: .serif).italic())
                        .foregroundStyle(.ariSecondary)
                        .multilineTextAlignment(.center)
                    Button("Dreaming · tap to watch") { watching = true }
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                        .buttonStyle(.plain)
                }
                .transition(.opacity)
            } else if let line = session.desk?.line {
                Text(line.text)
                    .font(
                        Self.isQuote(line.text)
                            ? .system(.title2, design: .serif).italic()
                            : .system(.title2, design: .serif)
                    )
                    .foregroundStyle(asleep ? Color.ariSecondary : .ariText)
                    .lineSpacing(5)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(line.at)
                    .transition(.opacity)
            } else if session.desk != nil {
                Text(
                    DeskReading.greeting(
                        now: now, mood: DreamReading.mood(nil, now: now), asleep: asleep)
                )
                .font(.system(.title2, design: .serif))
                .foregroundStyle(.ariSecondary)
                .lineSpacing(5)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            }
            if !session.problems.isEmpty {
                Button {
                    showsProblems = true
                } label: {
                    Text(
                        "\(ProblemLook.line(session.problems)) \(Text("›").foregroundStyle(.ariTertiary))"
                    )
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ariBone)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows what's wrong, and how to fix it")
                .transition(.opacity)
            }
        }
        .frame(maxWidth: 320)
    }

    /// Kumo's line as a quote, such as “Rest is not idleness.”, sets in italics.
    static func isQuote(_ text: String) -> Bool {
        let quotes: Set<Character> = ["“", "\""]
        return text.first.map(quotes.contains) == true
    }

    /// Today as a thread, which opens your day.
    private func thread(now: Date) -> some View {
        let today = DayReading.group(on: now, desk: session.desk, now: now)
        let next = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        let tomorrow = DayReading.group(on: next, desk: session.desk, now: now)
        return Button {
            opened = .day
        } label: {
            DayThread(
                events: DayReading.knots(today), tomorrow: DayReading.knots(tomorrow).first,
                now: now
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows your day")
    }

    // MARK: What it opens

    @ViewBuilder
    private func sheet(_ opened: Opened) -> some View {
        Group {
            switch opened {
            case .needsYou:
                // A short list: the sheet fits it, and grows to open a card.
                NeedsYouSheet(session: session, mood: mood)
            case .day:
                day.presentationDetents([.large])
            }
        }
        .presentationDragIndicator(.visible)
        .environment(dreams)
    }

    /// A page the Desk pushes.
    @ViewBuilder
    private func destination(_ route: DeskRoute) -> some View {
        switch route {
        case .sky(let sky):
            #if DEBUG
                SkyPage(session: session, sky: sky, opensAtFirst: DebugScript.desk)
            #else
                SkyPage(session: session, sky: sky)
            #endif
        case .plans:
            PlansPage(session: session)
        case .know:
            KnowsAboutYouPage(session: session, mood: mood)
        case .knowYou:
            KnowYouPage(session: session, mood: mood, opensQuestion: opensQuestion)
        case .track(let id):
            if let track = understanding?.tracks.first(where: { $0.id == id }) {
                TrackView(track: track)
            }
        case .everything:
            if let memory {
                LibraryHome(memory: memory)
                    .background(.ariBackground)
                    .navigationTitle("Everything I keep")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
    }

    private var day: some View {
        #if DEBUG
            DayView(
                session: session,
                shownGuess: DebugScript.guess.flatMap {
                    ["open": DayView.GuessShown.open, "correct": .correct][$0]
                })
        #else
            DayView(session: session)
        #endif
    }
}

/// Where the Desk goes, each a full page with a back button.
enum DeskRoute: Hashable {
    /// The moon's or the sun's page: last night and what's done.
    case sky(Sky)
    case plans
    /// What Kumo knows about you.
    case know
    /// Getting to know you.
    case knowYou
    case track(String)
    /// Everything Kumo keeps: its shelves, chapters and journal.
    case everything
}

/// Where what Kumo keeps goes, wherever it's shown: a page, a shelf, the chapters, and what Kumo
/// made.
struct KeptDestinations: ViewModifier {
    let memory: Memory?

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: PageAddress.self) { PageView(memory: memory, address: $0) }
            .navigationDestination(for: ShelfRoute.self) { route in
                ShelfView(memory: memory, shelf: route.shelf)
            }
            .navigationDestination(for: ChaptersRoute.self) { _ in ChapterListView(memory: memory) }
            .navigationDestination(for: MadeShelfRoute.self) { _ in MadeShelfView() }
    }
}

/// The questions waiting, as a soft count on Kumo: a small quiet number, never a red badge.
struct QuestionsCount: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.ariBone.opacity(0.85))
            .frame(minWidth: 22, minHeight: 22)
            .padding(.horizontal, count > 9 ? 4 : 0)
            .background(Circle().fill(Color.ariBone.opacity(0.13)))
            .overlay(Circle().strokeBorder(Color.ariBone.opacity(0.3), lineWidth: 0.6))
            .accessibilityHidden(true)
    }
}

/// Plans, by Kumo's cushion: a clock in Kumo's bone dots, its hands at the next plan's time, and
/// that time under it.
struct PlansCue: View {
    let next: WakeUp
    let now: Date

    var body: some View {
        VStack(spacing: 3) {
            PlansClock(at: next.at).frame(width: 40, height: 40)
            Text(Self.when(next.at, now: now))
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(.ariSecondary)
                .fixedSize()
        }
        .padding(6)
        .contentShape(Rectangle())
    }

    /// "18:00" today, "Tue 09:00" within the week, "3 Dec" beyond.
    static func when(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(DeskTime.time)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
            ).day ?? 0
        if days < 7 { return "\(date.formatted(.dateTime.weekday(.abbreviated))) \(time)" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// A clock face of dots: twelve marks round a ring, and two hands of dots.
private struct PlansClock: View {
    let at: Date

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 2
            var marks = Path()
            for i in 0..<12 {
                let a = Double(i) / 12 * 2 * .pi - .pi / 2
                let s: CGFloat = i % 3 == 0 ? 1.6 : 1.05
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                marks.addEllipse(in: CGRect(x: p.x - s, y: p.y - s, width: s * 2, height: s * 2))
            }
            context.fill(marks, with: .color(.ariBone.opacity(0.75)))
            let parts = Calendar.current.dateComponents([.hour, .minute], from: at)
            let minute = Double(parts.minute ?? 0)
            let hour = Double((parts.hour ?? 0) % 12) + minute / 60
            var hands = Path()
            for (turn, length) in [(hour / 12, r * 0.5), (minute / 60, r * 0.74)] {
                let a = turn * 2 * .pi - .pi / 2
                for step in stride(from: 0.0, through: Double(length), by: 3.4) {
                    let p = CGPoint(x: c.x + cos(a) * step, y: c.y + sin(a) * step)
                    hands.addEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3))
                }
            }
            context.fill(hands, with: .color(.ariBone))
        }
        .accessibilityHidden(true)
    }
}
