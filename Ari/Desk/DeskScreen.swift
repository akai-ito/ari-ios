import AriKit
import SwiftUI

/// Where Ito opens: Kumo, big, a sixth of the way down; its line under it, in its mood; the day's
/// light behind; and today at the foot. Its cues live in the scene:
/// - the bubble, "2 for you", only while something waits on you, which opens just that list;
/// - over Kumo's shoulder, the moon from the night's dream until you've seen it, then the sun by
///   day, low and amber in the evening, dusk once Kumo winds down, nothing from midnight until the
///   dream; either opens last night and what's done today;
/// - Kumo itself, which opens what it knows about you, with a soft count while questions wait;
/// - by its cushion, Plans: the next time Kumo wakes for something.
/// At night Kumo sleeps; while it dreams, its thoughts drift up and form words.
struct DeskScreen: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var path = NavigationPath()
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case needsYou, day, problems
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack(path: $path) {
            scene
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: DeskRoute.self) { route in
                    switch route {
                    case .sky: TodayPage()
                    case .plans: PlansPage()
                    case .knowYou: KnowYouPage()
                    }
                }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .needsYou: NeedsYouSheet()
                case .day: DaySheet().presentationDetents([.large])
                case .problems: ProblemsSheet()
                }
            }
            .presentationDragIndicator(.visible)
        }
        .onChange(of: store.issues.isEmpty) { _, fixed in
            if fixed, sheet == .problems { sheet = nil }
        }
        #if DEBUG
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch ProcessInfo.processInfo.environment["ARI_OPEN"] {
                case "needs": sheet = .needsYou
                case "day": sheet = .day
                case "plans": path.append(DeskRoute.plans)
                case "today": path.append(DeskRoute.sky)
                case "know": path.append(DeskRoute.knowYou)
                default: break
                }
            }
        #endif
    }

    private var dreamState: DreamState {
        DreamState(dreams: store.dreams.values, time: store.settings?.dreamAt ?? "04:00")
    }

    private var waiting: Int { store.cards.count }
    private var asking: Int { store.questions.values.filter { $0.state == .open }.count }
    private var dreaming: Bool { dreamState.dreaming != nil }
    private var lead: String { store.settings?.leadName ?? "Kumo" }

    private var scene: some View {
        TimelineView(.everyMinute) { context in
            let now = DeskClock.now(context.date)
            let state = dreamState
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Spacer().frame(height: geometry.size.height / 6)
                    kumo(now: now, state: state)
                    words(now: now, asleep: DreamReading.asleep(now: now, state: state))
                        .padding(.top, 34)
                    Spacer(minLength: 16)
                    TodayThread(now: now) { sheet = .day }
                        .padding(.bottom, 30)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 28)
            .animation(.smooth(duration: 0.8), value: DreamReading.sky(now: now, state: state))
        }
        .background { DayLight().ignoresSafeArea() }
        .overlay(alignment: .top) {
            if case .offline(let why) = sync.link {
                Text(why)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.ariSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ariSurface, in: Capsule())
                    .padding(.top, 10)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.5), value: store.deskLine)
        .animation(.smooth(duration: 0.35), value: waiting)
        .animation(.smooth(duration: 0.35), value: store.issues.count)
        .animation(.smooth(duration: 0.6), value: dreaming)
    }

    private func mood(at now: Date) -> FaceMood {
        FaceMood(DreamReading.mood(store.deskLine?.kumoMood, now: now))
    }

    // MARK: Kumo and its cues

    private func kumo(now: Date, state: DreamState) -> some View {
        let asleep = DreamReading.asleep(now: now, state: state)
        let sky = DreamReading.sky(now: now, state: state)
        return Button {
            path.append(DeskRoute.knowYou)
        } label: {
            Group {
                if asleep {
                    SleepingKumo(size: 150, dreaming: dreaming, zs: sky == .none)
                } else {
                    KumoFace(
                        mood: mood(at: now), size: 150,
                        glance: waiting > 0 ? CGPoint(x: 3.6, y: 0.2) : nil)
                }
            }
            .transition(.opacity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("What \(lead) knows about you")
        .accessibilityHint(
            asking > 0 ? (asking == 1 ? "1 question waiting" : "\(asking) questions waiting") : ""
        )
        .overlay(alignment: .topTrailing) {
            if asking > 0, !asleep {
                QuestionsCount(count: asking)
                    .offset(x: -14, y: -4)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .overlay(alignment: .topTrailing) {
            if waiting > 0 {
                Button {
                    sheet = .needsYou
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
                    path.append(DeskRoute.sky)
                } label: {
                    SkyGlyph(sky: sky, side: 62)
                        .padding(8)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .id(sky)
                .offset(x: -80, y: -46)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                .accessibilityLabel(sky.spoken)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let next = PlanReading.next(Array(store.wakeUps.values), now: now), !asleep {
                Button {
                    path.append(DeskRoute.plans)
                } label: {
                    PlansCue(next: next, now: now)
                }
                .buttonStyle(.plain)
                .offset(x: -84, y: 18)
                .transition(.opacity)
                .accessibilityLabel("Plans")
                .accessibilityValue("Next \(PlansCue.when(next.at, now: now)): \(next.shownTitle)")
            }
        }
    }

    /// Kumo's line in its own hand and, while something on the server needs you, "Something's
    /// wrong ›". Before Kumo has a line, a quiet greeting for the hour stands in.
    private func words(now: Date, asleep: Bool) -> some View {
        VStack(spacing: 14) {
            if dreaming {
                Text("Sorting through yesterday.")
                    .font(.system(.title2, design: .serif).italic())
                    .foregroundStyle(.ariSecondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            } else if let line = store.deskLine {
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
            } else {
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
            if !store.issues.isEmpty {
                Button {
                    sheet = .problems
                } label: {
                    Text(
                        "\(store.issues.count == 1 ? (store.issues.values.first?.title ?? "") : "\(store.issues.count) things are wrong") \(Text("›").foregroundStyle(.ariTertiary))"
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

    static func isQuote(_ text: String) -> Bool {
        text.first.map { ["“", "\""].contains($0) } == true
    }
}

/// Where the Desk goes, each a full page with a back button.
enum DeskRoute: Hashable {
    case sky, plans, knowYou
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

/// Today at the foot of the Desk: what's coming up on the calendar, as a short line of times.
private struct TodayThread: View {
    let now: Date
    let open: () -> Void

    @Environment(Store.self) private var store

    var body: some View {
        let today = store.comingUp.filter {
            Calendar.current.isDate($0.start, inSameDayAs: now) && $0.end > now
        }
        .sorted { $0.start < $1.start }
        Button(action: open) {
            VStack(spacing: 8) {
                Rectangle().fill(.ariLine).frame(height: 1)
                if let next = today.first {
                    HStack(spacing: 6) {
                        Text(next.allDay ? "Today" : next.start.formatted(DeskTime.time))
                            .monospacedDigit()
                            .foregroundStyle(.ariSecondary)
                        Text(next.title).foregroundStyle(.ariText).lineLimit(1)
                        if today.count > 1 {
                            Text("+\(today.count - 1)").foregroundStyle(.ariTertiary)
                        }
                    }
                    .font(.footnote)
                } else {
                    Text("Nothing else today")
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows your day")
    }
}
