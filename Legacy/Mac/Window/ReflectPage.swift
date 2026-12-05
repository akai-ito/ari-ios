import AriKit
import SwiftUI

/// Reflect: a side thread read and written as one calm page. No bubbles: your turns in SF Pro,
/// Kumo's in the serif, a dotted thread down the margin with Kumo's pebble at its turns, and the
/// draft written in place at the foot. Kumo stays dim and listening at the top while you write.
/// ⌘↩ sends; esc goes back to the chat, showing the thread as a thread.
struct ReflectPage: View {
    let session: Session
    /// The thread: one started for this reflection (named by the box once it has your first
    /// words), or a thread opened as a page.
    let place: ThreadID
    /// Back to the window, with the thread to show, if it has anything in it yet.
    let close: (ThreadID?) -> Void

    @AppStorage(MacSettings.reflectAppearanceKey) private var appearance = ReflectAppearance.dark
    @Environment(\.colorScheme) private var systemScheme
    @State private var draft = ""
    @FocusState private var writing: Bool

    var body: some View {
        let ink = ReflectInk(light: isLight)
        let conversation = session.conversation(in: place)
        let turns = conversation.entries.filter(\.isShown)
        let working = conversation.turn != nil
        VStack(spacing: 0) {
            top(ink: ink, title: conversation.thread?.title, working: working)
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        ForEach(Array(turns.enumerated()), id: \.element.id) { index, entry in
                            ReflectTurn(
                                entry: entry,
                                waited: index > 0 ? waited(entry, after: turns[index - 1]) : nil,
                                faded: entry.role == .user && index < turns.count - 3, ink: ink)
                        }
                        draftTurn(ink: ink)
                            .id("draft")
                    }
                    .padding(.leading, 34)
                    .background(alignment: .leading) { margin(ink: ink) }
                    .frame(maxWidth: 600, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
                }
                .scrollIndicators(.never)
                .defaultScrollAnchor(.bottom)
                .onChange(of: turns.count) { scroller.scrollTo("draft", anchor: .bottom) }
            }
            foot(ink: ink, turns: turns)
        }
        .background(ink.paper)
        .environment(\.colorScheme, isLight ? .light : .dark)
        .onExitCommand { close(turns.isEmpty ? nil : session.resolved(place)) }
        .task { await session.openThread(place) }
        .onAppear { writing = true }
        #if DEBUG
            .task {
                // `ARI_SAY` sends its words as the reflection's first, and `ARI_DRAFT` writes on.
                await DebugScript.run(
                    in: session, send: { session.send($0, in: place) }, stop: {})
                if let draft = DebugScript.draft { self.draft = draft }
            }
        #endif
    }

    private var isLight: Bool {
        switch appearance {
        case .dark: false
        case .light: true
        case .system: systemScheme == .light
        }
    }

    private func top(ink: ReflectInk, title: String?, working: Bool) -> some View {
        ZStack(alignment: .top) {
            HStack {
                HStack(spacing: 6) {
                    Text(LeadName.current)
                    Image(systemName: "chevron.right").font(.caption2)
                    Text(title ?? "A reflection")
                }
                .font(.callout)
                .foregroundStyle(ink.tertiary)
                Spacer()
                Button {
                    close(
                        session.conversation(in: place).entries.isEmpty
                            ? nil : session.resolved(place))
                } label: {
                    HStack(spacing: 6) {
                        KeyCap(text: "esc")
                        Text("Back to the chat")
                    }
                    .font(.callout)
                    .foregroundStyle(ink.tertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            VStack(spacing: 4) {
                KumoFace(mood: working ? .focused : .calm, size: 34, still: !working)
                    .inked(isLight)
                    .opacity(writing && !working ? 0.55 : 0.9)
                    .animation(.easeInOut(duration: 0.6), value: writing)
                Text(working ? "Thinking it over" : Self.dayPart(.now))
                    .font(.system(.callout, design: .serif))
                    .foregroundStyle(ink.secondary)
                    .contentTransition(.opacity)
            }
            .padding(.top, 12)
        }
        .frame(height: 92, alignment: .top)
    }

    private func draftTurn(ink: ReflectInk) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Writing")
                .font(.caption.weight(.medium))
                .foregroundStyle(ink.tertiary)
            Text(draft.isEmpty ? " " : draft + " ")
                .font(.system(size: 15))
                .lineSpacing(6)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .hidden()
                .overlay(alignment: .topLeading) {
                    TextEditor(text: $draft)
                        .font(.system(size: 15))
                        .lineSpacing(6)
                        .foregroundStyle(ink.text)
                        .scrollContentBackground(.hidden)
                        .scrollDisabled(true)
                        .focused($writing)
                        .padding(.leading, -5)
                }
                .overlay(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Write as much as you like. \(LeadName.current) reads it all.")
                            .font(.system(size: 15))
                            .foregroundStyle(ink.tertiary)
                            .allowsHitTesting(false)
                    }
                }
        }
        .background(alignment: .topLeading) {
            Circle().fill(ink.text).frame(width: 7, height: 7).offset(x: -37.5, y: 4)
        }
    }

    private func margin(ink: ReflectInk) -> some View {
        Canvas { context, size in
            var dots = Path()
            var y: CGFloat = 4
            while y < size.height {
                dots.addEllipse(in: CGRect(x: 3.25, y: y, width: 1.5, height: 1.5))
                y += 6
            }
            context.fill(dots, with: .color(ink.tertiary.opacity(0.6)))
        }
        .frame(width: 8)
    }

    private func foot(ink: ReflectInk, turns: [Conversation.Entry]) -> some View {
        HStack(spacing: 10) {
            Text("Still your chat with \(LeadName.current), in a side thread")
            Spacer()
            Text(Self.words(turns: turns, draft: draft))
            Text("·")
            Button(action: send) {
                HStack(spacing: 6) {
                    KeyCap(text: "⌘↩")
                    Text("Send to \(LeadName.current)")
                }
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .font(.callout)
        .foregroundStyle(ink.tertiary)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private func send() {
        guard session.send(draft, in: place) != nil else { return }
        draft = ""
    }

    /// How long Kumo took to begin its answer, for "took its time".
    private func waited(_ entry: Conversation.Entry, after previous: Conversation.Entry)
        -> TimeInterval?
    {
        guard entry.role == .agent, previous.role == .user, let start = previous.at?.date,
            let began = entry.at?.date
        else { return nil }
        return began.timeIntervalSince(start)
    }

    /// "1,214 words tonight": what you've written in it today, the draft included.
    static func words(turns: [Conversation.Entry], draft: String, now: Date = .now) -> String {
        let today = turns.filter {
            $0.role == .user && Calendar.current.isDate($0.at?.date ?? now, inSameDayAs: now)
        }
        let count = (today.map(\.text) + [draft]).reduce(0) {
            $0 + $1.split(whereSeparator: \.isWhitespace).count
        }
        let when = Calendar.current.component(.hour, from: now) >= 18 ? "tonight" : "today"
        return "\(count.formatted()) \(count == 1 ? "word" : "words") \(when)"
    }

    /// "Sunday evening".
    static func dayPart(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let part =
            switch hour {
            case 5..<12: "morning"
            case 12..<18: "afternoon"
            case 18..<23: "evening"
            default: "night"
            }
        return "\(date.formatted(.dateTime.weekday(.wide))) \(part)"
    }
}

/// One turn on the page: yours in SF Pro, Kumo's in the serif with its pebble in the margin.
private struct ReflectTurn: View {
    let entry: Conversation.Entry
    let waited: TimeInterval?
    let faded: Bool
    let ink: ReflectInk

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if entry.role == .agent {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ink.tertiary)
            }
            Text(Self.attributed(entry.text))
                .font(entry.role == .agent ? .system(size: 17, design: .serif) : .system(size: 15))
                .lineSpacing(entry.role == .agent ? 7 : 6)
                .foregroundStyle(
                    entry.role == .agent ? ink.text : faded ? ink.tertiary : ink.secondary
                )
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .background(alignment: .topLeading) {
            if entry.role == .agent {
                KumoFace(mood: .calm, size: 16, still: true)
                    .inked(ink.isLight)
                    .frame(width: 18, height: 18)
                    .offset(x: -42, y: -2)
            }
        }
    }

    private var label: String {
        let time = entry.at.map { $0.date.formatted(DeskTime.time) }
        let slow = (waited ?? 0) > 45 ? "took its time" : nil
        return [LeadName.current, time, slow].compactMap(\.self).joined(separator: " · ")
    }

    static func attributed(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// Reflect's page in dark or light: light is warm paper, with Kumo in ink.
struct ReflectInk {
    let isLight: Bool
    let paper: Color
    let text: Color
    let secondary: Color
    let tertiary: Color

    init(light: Bool) {
        isLight = light
        if light {
            paper = Color(red: 0.969, green: 0.953, blue: 0.925)
            text = Color(red: 0.141, green: 0.133, blue: 0.122)
            secondary = Color(red: 0.373, green: 0.357, blue: 0.333)
            tertiary = Color(red: 0.549, green: 0.529, blue: 0.494)
        } else {
            paper = .ariBackground
            text = .ariText
            secondary = .ariSecondary
            tertiary = .ariTertiary
        }
    }
}

extension View {
    /// Kumo in ink on Reflect's light paper: its bone dots, turned dark.
    @ViewBuilder
    fileprivate func inked(_ light: Bool) -> some View {
        if light { colorInvert() } else { self }
    }
}

enum ReflectAppearance: String, CaseIterable {
    case dark, light, system
}
