import AriKit
import SwiftUI

/// The sidebar: Kumo's main chat pinned at the top, then every side thread by the day it last moved,
/// open ones with a ring and done ones with a tick, and Life's four rows at the foot. The search at
/// the top asks the box, as the phone's Threads does.
struct Sidebar: View {
    let model: KumoModel
    let session: Session

    @State private var query = ""
    @State private var found: [Wire.Thread]?
    @State private var loaded = false

    var body: some View {
        @Bindable var model = model
        List(selection: selection) {
            KumoRow(session: session)
                .tag(Pane.chat)
            ForEach(SidebarDays.group(threads, now: .now), id: \.title) { day in
                Section(day.title) {
                    ForEach(day.threads) { thread in
                        SidebarThreadRow(thread: thread)
                            .tag(Pane.thread(thread.id))
                    }
                }
            }
            if threads.isEmpty, loaded {
                Text(
                    query.isEmpty
                        ? "Threads appear as you talk: \(LeadName.current) starts one for a new subject."
                        : "No thread holds “\(query)”."
                )
                .font(.caption)
                .foregroundStyle(.ariTertiary)
                .padding(.top, 6)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .searchable(text: $query, placement: .sidebar, prompt: "Search threads")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LifeRows(pane: $model.pane)
        }
        .toolbar {
            ToolbarItem {
                Button("New thread", systemImage: "square.and.pencil") {
                    model.pane = .thread(session.startThread(replyingTo: nil))
                }
                .help("New thread (⌘N)")
            }
        }
        .task(id: query) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    /// The pane as the list selects it: Life's rows sit outside the list, so they clear it.
    private var selection: Binding<Pane?> {
        Binding(
            get: {
                switch model.pane {
                case .chat: .chat
                case .thread(let id): .thread(session.resolved(id) ?? id)
                default: nil
                }
            },
            set: { pane in
                if let pane { model.pane = pane }
            })
    }

    /// The box's answer to a search; otherwise every thread the main chat knows, which the stream
    /// keeps current.
    private var threads: [Wire.Thread] {
        if !query.isEmpty { return found ?? [] }
        return session.store.threads.values.filter { $0.id != "main" }
    }

    private func load() async {
        guard let listed = try? await session.threads(matching: query) else {
            loaded = true
            return
        }
        found = query.isEmpty ? nil : listed.open + listed.threads
        loaded = true
    }
}

/// Threads by the day they last moved: Today, Yesterday, a weekday this week, Last week, then by
/// month.
enum SidebarDays {
    static func group(_ threads: [Wire.Thread], now: Date, calendar: Calendar = .current)
        -> [(title: String, threads: [Wire.Thread])]
    {
        let sorted = threads.sorted {
            ($0.lastAt, $0.id) > ($1.lastAt, $1.id)
        }
        var days: [(title: String, threads: [Wire.Thread])] = []
        for thread in sorted {
            let title = Self.title(for: thread.lastAt, now: now, calendar: calendar)
            if days.last?.title == title {
                days[days.count - 1].threads.append(thread)
            } else {
                days.append((title, [thread]))
            }
        }
        return days
    }

    static func title(for date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
            ).day ?? 0
        switch days {
        case ..<1: return "Today"
        case 1: return "Yesterday"
        case 2...6: return date.formatted(.dateTime.weekday(.wide))
        case 7...13: return "Last week"
        default:
            let sameYear =
                calendar.component(.year, from: date) == calendar.component(.year, from: now)
            return date.formatted(sameYear ? .dateTime.month(.wide) : .dateTime.month(.wide).year())
        }
    }
}

/// Kumo's main chat, pinned: the pebble, its name, and the latest it said.
private struct KumoRow: View {
    let session: Session

    var body: some View {
        let latest = session.conversation(in: nil).entries.last { $0.isShown }
        HStack(spacing: 10) {
            KumoFace(
                mood: FaceMood(session.desk?.line.map { KumoMood(rawValue: $0.mood) }), size: 28
            )
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(LeadName.current).font(.body.weight(.semibold)).foregroundStyle(.ariText)
                    Spacer(minLength: 4)
                    if let at = latest?.at {
                        Text(SidebarThreadRow.time(at)).font(.caption).foregroundStyle(.ariTertiary)
                    }
                }
                Text(latest?.line ?? "Your main chat")
                    .font(.callout)
                    .foregroundStyle(.ariSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}

/// A side thread: a ring while it's open, a tick once done; its name, a page mark, a dot for news;
/// its latest line under it.
struct SidebarThreadRow: View {
    let thread: Wire.Thread

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                if thread.isOpen {
                    Circle().strokeBorder(.ariSecondary, lineWidth: 1.2).frame(width: 9, height: 9)
                } else {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.ariTertiary)
                }
            }
            .frame(width: 12)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(thread.shownTitle)
                        .font(.body.weight(.medium))
                        .foregroundStyle(thread.isOpen ? .ariText : .ariTertiary)
                        .lineLimit(1)
                    if thread.page == true {
                        Image(systemName: "doc.text").font(.caption2).foregroundStyle(.ariTertiary)
                            .accessibilityLabel("Has a page")
                    }
                    if thread.news != nil {
                        Circle().fill(.ariText).frame(width: 5, height: 5)
                            .accessibilityLabel("New")
                    }
                    Spacer(minLength: 4)
                    Text(Self.time(thread.lastAt))
                        .font(.caption)
                        .foregroundStyle(.ariTertiary)
                }
                if let line = thread.news?.text ?? thread.result {
                    Text(line).font(.callout).foregroundStyle(.ariTertiary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }

    /// A time today, a weekday this week, or a date.
    static func time(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return date.formatted(DeskTime.time) }
        if let week = calendar.date(byAdding: .day, value: -6, to: .now), date > week {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// Life, at the foot of the sidebar: Journal, Places, People and Made.
private struct LifeRows: View {
    @Binding var pane: Pane

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Life")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.ariTertiary)
                .padding(.leading, 10)
                .padding(.bottom, 4)
            row("Journal", symbol: "book.closed", pane: .journal)
            row("Places", symbol: "globe.europe.africa", pane: .places)
            row("People", symbol: "person.2", pane: .people)
            row("Made", symbol: "square.stack", pane: .made)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func row(_ title: String, symbol: String, pane: Pane) -> some View {
        Button {
            self.pane = pane
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(.ariBone)
                    .frame(width: 20)
                Text(title).foregroundStyle(.ariText)
                Spacer()
            }
            .font(.body.weight(.medium))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(
                self.pane == pane ? Color.white.opacity(0.08) : .clear,
                in: .rect(cornerRadius: 8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
