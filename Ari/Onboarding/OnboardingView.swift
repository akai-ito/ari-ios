import AriKit
import SwiftUI
import UserNotifications

/// Getting started, over the app until it's done: meet Kumo, connect your mail, a short talk while
/// Kumo reads your recent mail, notifications, then what it found to look over.
struct OnboardingView: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var step = Step.meet
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Step: Int, CaseIterable { case meet, connect, talk, notifications, reveal }

    var body: some View {
        VStack(spacing: 0) {
            ProgressDots(step: step.rawValue, count: Step.allCases.count)
                .padding(.top, 12)
            ZStack {
                page.id(step).transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 14)), removal: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.ariBackground)
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : .smooth(duration: 0.5), value: step)
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .meet: MeetStep { step = .connect }
        case .connect: ConnectStep { step = .talk }
        case .talk: TalkStep { step = .notifications }
        case .notifications: NotificationsStep { step = .reveal }
        case .reveal: RevealStep()
        }
    }
}

private struct ProgressDots: View {
    let step: Int
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? Color.ariText : Color.ariLine)
                    .frame(width: index == step ? 18 : 6, height: 6)
            }
        }
        .animation(.snappy, value: step)
        .accessibilityLabel("Step \(step + 1) of \(count)")
    }
}

private struct StepFrame<Content: View>: View {
    let title: String
    let words: String
    var button = "Continue"
    var ready = true
    let next: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                Text(title).font(.system(.largeTitle, design: .serif)).multilineTextAlignment(
                    .center)
                Text(words).font(.body).foregroundStyle(.ariSecondary).multilineTextAlignment(
                    .center)
            }
            .padding(.top, 28)
            .padding(.horizontal, 28)
            content.frame(maxHeight: .infinity)
            Button(action: next) {
                Text(button)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.ariBackground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(.ariText, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!ready)
            .opacity(ready ? 1 : 0.4)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .foregroundStyle(.ariText)
    }
}

private struct MeetStep: View {
    let next: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        StepFrame(
            title: "Hi, I'm \(store.settings?.leadName ?? "Kumo")",
            words:
                "I keep track of your life so you don't have to: your mail, your days, what's coming up. I ask before anything that matters.",
            next: next
        ) {
            KumoFace(mood: .bright, size: 160, glance: nil)
        }
    }
}

private struct ConnectStep: View {
    let next: () -> Void
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var open: Wire.Capability?

    var body: some View {
        let mail = store.capabilities.values.filter {
            ["icloud", "gmail", "outlook"].contains($0.id)
        }
        .sorted { $0.title < $1.title }
        StepFrame(
            title: "Your mail",
            words:
                "Connect where your mail is. I read the last three months to catch up, and never send anything without asking.",
            button: mail.contains { $0.state == .on } ? "Continue" : "Not now",
            next: next
        ) {
            VStack(spacing: 10) {
                ForEach(mail, id: \.id) { capability in
                    Button {
                        open = capability
                    } label: {
                        HStack {
                            Text(capability.title).font(.headline)
                            Spacer()
                            Text(CapabilitiesSection.state(capability.state)).foregroundStyle(
                                .ariSecondary)
                        }
                        .padding(16)
                        .background(.ariSurface, in: .rect(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
        }
        .task {
            await sync.refresh { ito async throws(ItoProblem) in
                _ = try await ito.listCapabilities()
            }
        }
        .sheet(item: $open) { CapabilitySheet(id: $0.id).presentationDetents([.medium, .large]) }
    }
}

private struct TalkStep: View {
    let next: () -> Void
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            if let progress = store.onboarding?.progress, progress.mailsTotal > 0 {
                VStack(spacing: 6) {
                    ProgressView(
                        value: Double(progress.mailsRead), total: Double(progress.mailsTotal))
                    Text("Reading your mail · \(progress.mailsRead) of \(progress.mailsTotal)")
                        .font(.caption)
                        .foregroundStyle(.ariSecondary)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
            } else {
                Text("A few questions while I catch up.")
                    .font(.subheadline)
                    .foregroundStyle(.ariSecondary)
                    .padding(.vertical, 10)
            }
            ChatScreen(thread: "main")
            Button("Continue", action: next)
                .font(.subheadline.weight(.semibold))
                .padding(.bottom, 10)
        }
    }
}

private struct NotificationsStep: View {
    let next: () -> Void

    var body: some View {
        StepFrame(
            title: "When I need you",
            words:
                "I only notify you when something's worth it, and you choose how each kind reaches you in Settings.",
            button: "Turn on notifications",
            next: turnOn
        ) {
            Image(systemName: "bell.badge").font(.system(size: 64)).foregroundStyle(.ariSecondary)
        }
    }

    private func turnOn() {
        Task {
            let allowed =
                (try? await UNUserNotificationCenter.current().requestAuthorization(
                    options: [.alert, .sound, .badge, .timeSensitive])) ?? false
            if allowed { UIApplication.shared.registerForRemoteNotifications() }
            next()
        }
    }
}

/// What Kumo found: beliefs to confirm or correct, bookings it added, things it put in motion.
private struct RevealStep: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var correcting: Wire.Belief?
    @State private var text = ""

    var body: some View {
        let onboarding = store.onboarding
        StepFrame(
            title: onboarding?.state == .ready ? "Here's what I found" : "Still reading",
            words: onboarding?.state == .ready
                ? "Tell me if I've got anything wrong."
                : "This takes a few minutes. You can finish now and see it later.",
            button: "Done",
            next: finish
        ) {
            List {
                if let proposal = onboarding?.proposal {
                    if !proposal.beliefs.isEmpty {
                        Section("What I believe") {
                            ForEach(proposal.beliefs, id: \.id) { belief in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(belief.text)
                                    if let answer = belief.answer {
                                        Text(answer == .corrected ? "Corrected" : "Confirmed").font(
                                            .caption
                                        ).foregroundStyle(.ariTertiary)
                                    } else {
                                        HStack(spacing: 12) {
                                            DeskPill(title: "Right") { answer(belief, nil) }
                                            DeskPill(title: "Not quite") { correcting = belief }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if !proposal.added.isEmpty {
                        Section("On your calendar") {
                            ForEach(proposal.added, id: \.uid) { item in
                                LabeledContent(
                                    item.title,
                                    value: item.start.formatted(.dateTime.day().month(.abbreviated))
                                )
                            }
                        }
                    }
                    if !proposal.motions.isEmpty {
                        Section("In motion") {
                            ForEach(proposal.motions, id: \.self) { id in
                                Text(store.motions[id]?.title ?? "A thing in motion")
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .alert(
            "What's right?",
            isPresented: Binding(get: { correcting != nil }, set: { if !$0 { correcting = nil } })
        ) {
            TextField("In your words", text: $text)
            Button("Tell Kumo") {
                if let belief = correcting { answer(belief, text) }
                text = ""
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func answer(_ belief: Wire.Belief, _ correction: String?) {
        let ito = sync.ito
        Task {
            if let updated = try? await ito.answerBelief(
                Wire.BeliefReply(correction: correction), belief: belief.id)
            {
                sync.store.take(onboarding: updated)
            }
        }
    }

    private func finish() {
        let ito = sync.ito
        Task {
            if let done = try? await ito.finishOnboarding() { sync.store.take(onboarding: done) }
        }
    }
}
