import AriKit
import SwiftUI

/// A thing in motion, open: its widget, full screen, with what changed behind a button at the top.
/// Swipe down, or the chevron, to put it back.
struct MotionView: View {
    let id: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?

    var body: some View {
        let pages = sync.motionPages
        // A stack, so a trip's place can open as its own page.
        NavigationStack {
            ZStack(alignment: .top) {
                Color.ariBackground.ignoresSafeArea()
                if let detail = pages.details[id] {
                    MotionContentView(detail: detail)
                } else if let problem {
                    Notice(text: problem) {
                        self.problem = nil
                        Task { await load() }
                    }
                } else if pages.gone.contains(id) {
                    Notice(text: "This is no longer in motion.")
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                // "What changed" isn't here: the server doesn't send a thing's changes yet.
                HStack {
                    GlassButton(symbol: "chevron.down", label: "Close") { dismiss() }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        // Its photos load wherever it's opened from, not only over the chat.
        .environment(\.attachmentBytes, AttachmentBytes(sync: sync))
        // Read again whenever the thing changes, such as a tick on another device.
        .task(id: store.motions[id]?.changedAt) { await load() }
    }

    private func load() async {
        do throws(ItoProblem) {
            try await sync.motionPages.open(id)
        } catch {
            if sync.motionPages.details[id] == nil { problem = "Couldn't open it: \(error.title)" }
        }
    }
}

/// A thing's page: once it's ended, its story; otherwise drawn for its kind.
struct MotionContentView: View {
    let detail: MotionDetail
    /// As it was, for an ended thing's "What it held".
    var asItWas = false

    var body: some View {
        if detail.motion.isInHistory, !asItWas {
            StoryView(detail: detail)
        } else {
            switch detail.content {
            case .career(let career): CareerView(detail: detail, career: career)
            case .body(let block): BodyView(detail: detail, block: block)
            case .trip(let trip): TripView(detail: detail, trip: trip)
            case .project(let project): ProjectView(detail: detail, project: project)
            case .learning(let learning): LearningView(detail: detail, learning: learning)
            case .other(let other): OtherView(detail: detail, other: other)
            case .training(let training): TrainingView(detail: detail, training: training)
            case .pursuit(let pursuit): PursuitView(detail: detail, pursuit: pursuit)
            case .occasion(let occasion): OccasionView(detail: detail, occasion: occasion)
            case .caseFile(let file): CaseView(detail: detail, file: file)
            case .unknown, .unreadable: PlainMotionView(detail: detail)
            }
        }
    }
}

/// Another thing in motion, opened from this one's page, such as what followed it.
struct LinkedMotionView: View {
    let id: String

    @Environment(Sync.self) private var sync

    var body: some View {
        Group {
            if let detail = sync.motionPages.details[id] {
                MotionContentView(detail: detail)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.ariBackground)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task { try? await sync.motionPages.open(id) }
    }
}

/// A round glass button over a thing's cover, tinted dark so it shows over a bright photo.
private struct GlassButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.ariText)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.black.opacity(0.3)).interactive(), in: Circle())
        .accessibilityLabel(label)
    }
}

/// Something Ari couldn't show, said plainly, with a way to try again where that might help.
private struct Notice: View {
    let text: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Text(text)
                .font(.ariBody)
                .foregroundStyle(.ariSecondary)
                .multilineTextAlignment(.center)
            if let retry {
                Button("Try again", action: retry).buttonStyle(.bordered).tint(.ariText)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A kind this Ari doesn't know, or can't read: its title and Ari's line on where it stands. Nothing
/// pretends to be the widget it should be.
struct PlainMotionView: View {
    let detail: MotionDetail

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(detail.motion.title).font(.ariTitle).foregroundStyle(.ariText)
                    Text(detail.motion.summary).font(.subheadline).foregroundStyle(.ariSecondary)
                }
                Text(
                    detail.content == .unreadable
                        ? "This version of Ito can't show all of it. Update Ito to see it in full."
                        : "This version of Ito can't show this kind of thing yet. Update Ito to see "
                            + "it in full."
                )
                .font(.footnote)
                .foregroundStyle(.ariTertiary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 64)
            .padding(.bottom, 40)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}
