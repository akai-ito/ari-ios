import AriKit
import SwiftUI

/// What waits on you, oldest first: each card with what it asks and how to answer it.
struct NeedsYouSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let cards = store.cards.values.sorted { $0.at < $1.at }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(cards, id: \.id) { card in
                        DeskCardView(card: card)
                            .transition(
                                .asymmetric(
                                    insertion: .opacity,
                                    removal: .move(edge: .leading).combined(with: .opacity)))
                    }
                }
                .padding(16)
                .animation(.snappy(duration: 0.3), value: cards.map(\.id))
            }
            .background(.ariBackground)
            .navigationTitle(cards.count == 1 ? "1 for you" : "\(cards.count) for you")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: cards.isEmpty) { _, empty in if empty { dismiss() } }
        }
    }
}

/// One card waiting on you. A question or an offer has its options and, when it takes words, a
/// field; times are checked against your calendar; a draft shows what would go and to whom.
struct DeskCardView: View {
    let card: DeskCard

    @Environment(Sync.self) private var sync
    @State private var sending = DeskSending()
    @State private var text = ""
    @State private var picked: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(CardLook.name(card.kind), systemImage: CardLook.symbol(card.kind))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.ariTertiary)
            Text(card.title)
                .font(.system(.title3, design: .serif))
                .foregroundStyle(.ariText)
            if let words = card.text, !words.isEmpty {
                Text(words).font(.subheadline).foregroundStyle(.ariSecondary)
            }
            if card.kind == .draft, let detail = card.detail {
                DraftDetail(detail: detail)
            }
            if card.kind == .times {
                if let purpose = card.purpose {
                    Text(purpose).font(.subheadline).foregroundStyle(.ariSecondary)
                }
                ForEach(Array(card.slots.enumerated()), id: \.offset) { index, slot in
                    Button {
                        if picked.contains(index) {
                            picked.remove(index)
                        } else {
                            picked.insert(index)
                        }
                    } label: {
                        HStack {
                            Image(
                                systemName: picked.contains(index)
                                    ? "checkmark.circle.fill" : "circle")
                            Text(
                                "\(slot.start.formatted(DeskTime.weekdayDay)), \(slot.start.formatted(DeskTime.time))–\(slot.end.formatted(DeskTime.time))"
                            )
                            if let note = slot.note { Text(note).foregroundStyle(.ariTertiary) }
                            Spacer()
                        }
                        .font(.subheadline)
                        .foregroundStyle(.ariText)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                DeskPill(
                    title: picked.isEmpty ? "None work" : "These work", acts: true,
                    busy: sending.key == "times"
                ) {
                    answer("times", Wire.CardAnswer(slots: picked.sorted()))
                }
            }
            if card.state == .working {
                DeskWorkingLine()
            } else if let answered = card.answer, let said = answered.option ?? answered.text {
                DeskAnswerLine(text: said)
            } else {
                if !card.options.isEmpty {
                    FlowLayout(spacing: 8) {
                        ForEach(card.options, id: \.label) { option in
                            DeskPill(
                                title: option.label, acts: option.acts,
                                busy: sending.key == option.label
                            ) {
                                answer(option.label, Wire.CardAnswer(option: option.label))
                            }
                            .disabled(sending.isSending)
                        }
                    }
                }
                if card.allowsText {
                    InlineField(
                        prompt: card.kind == .draft
                            ? "Ask for a change" : "Or say it in your words",
                        text: $text
                    ) {
                        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !words.isEmpty else { return }
                        answer("text", Wire.CardAnswer(text: words))
                        text = ""
                    }
                }
            }
            if let problem = sending.problem {
                Text(problem).font(.caption).foregroundStyle(.ariSecondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
        .sensoryFeedback(.success, trigger: card.answer?.option)
    }

    private func answer(_ key: String, _ given: Wire.CardAnswer) {
        let ito = sync.ito
        let id = card.id
        Task {
            await sending.send(key) { _ = try await ito.answerCard(given, card: id) }
        }
    }
}

/// What a draft would send: who to, its subject and its words.
private struct DraftDetail: View {
    let detail: [String: JSONValue]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let to = detail["to"]?.text {
                Text("To \(to)").font(.footnote).foregroundStyle(.ariSecondary)
            }
            if let subject = detail["subject"]?.text {
                Text(subject).font(.subheadline.weight(.semibold)).foregroundStyle(.ariText)
            }
            if let body = detail["body"]?.text {
                Text(body)
                    .font(.subheadline)
                    .foregroundStyle(.ariSecondary)
                    .lineLimit(8)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(
                            .ariLine))
            }
            let files = detail["attachments"]?.items.compactMap(\.text) ?? []
            if !files.isEmpty {
                Label(files.joined(separator: ", "), systemImage: "paperclip")
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
            }
        }
    }
}

/// What's wrong on the server, each with how to fix it.
struct ProblemsSheet: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            List(store.issues.values.sorted { $0.since > $1.since }, id: \.id) { issue in
                VStack(alignment: .leading, spacing: 6) {
                    Text(issue.title).font(.headline)
                    Text(issue.detail).font(.subheadline).foregroundStyle(.ariSecondary)
                    Text(issue.fix).font(.subheadline).foregroundStyle(.ariText)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("What's wrong")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Your day: what's on the calendar today and tomorrow, and what Kumo will wake up for.
struct DaySheet: View {
    @Environment(Store.self) private var store

    var body: some View {
        let now = Date.now
        let events = store.comingUp.sorted { $0.start < $1.start }
        let plans = store.wakeUps.values.filter {
            Calendar.current.isDateInToday($0.at) && $0.at > now
        }
        .sorted { $0.at < $1.at }
        NavigationStack {
            List {
                Section("Coming up") {
                    if events.isEmpty {
                        Text("Nothing on your calendars").foregroundStyle(.ariTertiary)
                    }
                    ForEach(events, id: \.uid) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(item.allDay ? "All day" : item.start.formatted(DeskTime.time))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.ariSecondary)
                                .frame(width: 56, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                if item.standing == .guess {
                                    Text(GuessOutline.words).font(.caption).foregroundStyle(
                                        .ariTertiary)
                                }
                                if let location = item.location {
                                    Text(location).font(.caption).foregroundStyle(.ariTertiary)
                                }
                            }
                        }
                    }
                }
                if !plans.isEmpty {
                    Section("Kumo wakes for") {
                        ForEach(plans, id: \.id) { plan in
                            LabeledContent(plan.shownTitle, value: plan.at.formatted(DeskTime.time))
                        }
                    }
                }
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
