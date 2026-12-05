import AriKit
import SwiftUI

/// The moon's or the sun's page: last night's dream, then what Kumo did today. Each thing done can
/// be undone where it can, or marked wrong, with your words, so Kumo learns.
struct TodayPage: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var wrong: DoneEntry?

    var body: some View {
        let state = DreamState(
            dreams: store.dreams.values, time: store.settings?.dreamAt ?? "04:00")
        let today = store.done.values.filter { Calendar.current.isDateInToday($0.at) && !$0.quiet }
            .sorted { $0.at > $1.at }
        List {
            if let dream = state.latest {
                Section("Last night") {
                    if let headline = dream.headline {
                        Text(headline).font(.system(.title3, design: .serif))
                    }
                    ForEach(Array(dream.lines.enumerated()), id: \.offset) { _, line in
                        Text(line.text).font(.subheadline).foregroundStyle(.ariSecondary)
                    }
                }
                .task(id: dream.id) {
                    if dream.isNew { _ = try? await sync.ito.seeDream(dream: dream.id) }
                }
            }
            Section(today.isEmpty ? "Nothing done yet today" : "Done today") {
                ForEach(today, id: \.id) { entry in
                    DoneRow(entry: entry)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if entry.undo, entry.undoneAt == nil {
                                Button("Undo") { undo(entry) }.tint(.ariSurface)
                            }
                            if entry.wrongAt == nil {
                                Button("Wrong") { wrong = entry }.tint(.ariLine)
                            }
                        }
                }
            }
        }
        .navigationTitle("Today")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await sync.refresh { ito async throws(ItoProblem) in _ = try await ito.readDone() }
        }
        .sheet(item: $wrong) { entry in
            ThatWasWrong(entry: entry)
                .presentationDetents([.medium])
        }
    }

    private func undo(_ entry: DoneEntry) {
        let ito = sync.ito
        Task { _ = try? await ito.undoDone(entry: entry.id) }
    }
}

extension Wire.DoneEntry: Identifiable {}

private struct DoneRow: View {
    let entry: DoneEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.text)
                .strikethrough(entry.undoneAt != nil)
                .foregroundStyle(entry.undoneAt != nil ? .ariTertiary : .ariText)
            HStack(spacing: 8) {
                Text(entry.at.formatted(DeskTime.time)).monospacedDigit()
                if let reason = entry.reason { Text(reason).lineLimit(1) }
                if entry.wrongAt != nil { Text("Marked wrong") }
            }
            .font(.caption)
            .foregroundStyle(.ariTertiary)
        }
        .padding(.vertical, 2)
    }
}

/// "That was wrong": what Kumo should have done, in your words. It undoes what it can, keeps the
/// lesson, and steps its track back.
private struct ThatWasWrong: View {
    let entry: DoneEntry

    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sending = DeskSending()

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(entry.text).foregroundStyle(.ariSecondary) }
                Section("What should it have done?") {
                    TextField("In your words, or leave it empty", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                }
                if let problem = sending.problem { Text(problem).foregroundStyle(.ariSecondary) }
            }
            .navigationTitle("That was wrong")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tell Kumo") {
                        let ito = sync.ito
                        let id = entry.id
                        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task {
                            if await sending.send(
                                "wrong",
                                {
                                    _ = try await ito.markWrong(
                                        Wire.Wrong(text: words.isEmpty ? nil : words), entry: id)
                                })
                            {
                                dismiss()
                            }
                        }
                    }
                    .disabled(sending.isSending)
                }
            }
        }
    }
}

/// What Kumo will wake up for, grouped by when; swipe to skip a repeating one's next time or to
/// cancel it.
struct PlansPage: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        let groups = PlanReading.group(Array(store.wakeUps.values), now: .now)
        List {
            section("Today", groups.today)
            section("Tomorrow", groups.tomorrow)
            section("Later this week", groups.laterThisWeek)
            section("Later", groups.later)
            section("Repeating", groups.repeating)
        }
        .overlay {
            if store.wakeUps.isEmpty {
                ContentUnavailableView(
                    "No plans", systemImage: "alarm",
                    description: Text("Kumo sets wake-ups as it goes, and you can ask it for one."))
            }
        }
        .navigationTitle("Plans")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await sync.refresh { ito async throws(ItoProblem) in _ = try await ito.listWakeUps() }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ plans: [WakeUp]) -> some View {
        if !plans.isEmpty {
            Section(title) {
                ForEach(plans, id: \.id) { plan in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(plan.shownTitle).foregroundStyle(.ariText)
                            Spacer()
                            Text(PlansCue.when(plan.at, now: .now))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.ariSecondary)
                        }
                        Text(plan.why).font(.caption).foregroundStyle(.ariTertiary).lineLimit(2)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Cancel", role: .destructive) { cancel(plan) }
                        if plan.repeat != nil {
                            Button("Skip") { skip(plan) }.tint(.ariLine)
                        }
                    }
                }
            }
        }
    }

    private func cancel(_ plan: WakeUp) {
        let ito = sync.ito
        Task { try? await ito.cancelWakeUp(wakeUp: plan.id) }
    }

    private func skip(_ plan: WakeUp) {
        let ito = sync.ito
        Task { _ = try? await ito.skipWakeUp(wakeUp: plan.id) }
    }
}

/// What Kumo knows about you, and its questions: each to answer with its options or your words,
/// or put off with Not now. Under them, how far it's got learning each part of your life.
struct KnowYouPage: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        let open = store.questions.values.filter { $0.state == .open }.sorted {
            $0.askedAt < $1.askedAt
        }
        let tracks = store.tracks.values.sorted { $0.since > $1.since }
        List {
            if !open.isEmpty {
                Section("Kumo would like to know") {
                    ForEach(open, id: \.id) { question in QuestionRow(question: question) }
                }
            }
            Section("Getting to know you") {
                if tracks.isEmpty { Text("Nothing yet").foregroundStyle(.ariTertiary) }
                ForEach(tracks, id: \.id) { track in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(track.name)
                            Spacer()
                            Text(Self.stage(track.stage)).font(.caption).foregroundStyle(
                                .ariSecondary)
                        }
                        if let note = track.note {
                            Text(note).font(.caption).foregroundStyle(.ariTertiary)
                        }
                    }
                }
            }
        }
        .navigationTitle("What I know about you")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await sync.refresh { ito async throws(ItoProblem) in
                _ = try await ito.readUnderstanding()
            }
        }
    }

    static func stage(_ stage: Wire.Stage) -> String {
        switch stage {
        case .learning: "Learning"
        case .spotChecks: "Spot checks"
        case .trusted: "Trusted"
        default: stage.rawValue
        }
    }
}

private struct QuestionRow: View {
    let question: Question

    @Environment(Sync.self) private var sync
    @State private var text = ""
    @State private var sending = DeskSending()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question.missing).font(.system(.body, design: .serif))
            Text(question.why).font(.caption).foregroundStyle(.ariTertiary)
            if !question.options.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(question.options, id: \.self) { option in
                        DeskPill(title: option, busy: sending.key == option) {
                            send(option, Wire.QuestionAnswer(picked: [option]))
                        }
                    }
                }
            }
            InlineField(prompt: "In your words", text: $text) {
                let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !words.isEmpty else { return }
                send("text", Wire.QuestionAnswer(text: words))
            }
            HStack(spacing: 16) {
                Button("Not sure") { send("unsure", Wire.QuestionAnswer(notSure: true)) }
                Button("Not now") {
                    let ito = sync.ito
                    let id = question.id
                    Task { await sending.send("later") { _ = try await ito.notNow(question: id) } }
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.ariSecondary)
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
    }

    private func send(_ key: String, _ answer: Wire.QuestionAnswer) {
        let ito = sync.ito
        let id = question.id
        Task { await sending.send(key) { _ = try await ito.answerQuestion(answer, question: id) } }
    }
}
