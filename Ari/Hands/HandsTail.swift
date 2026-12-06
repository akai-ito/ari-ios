import AriKit
import SwiftUI

/// The end of a conversation while Kumo's hands are busy in it: its live line on the rail, which
/// takes you to the page when it needs you. The times it needed you are in the trail.
struct HandsTail: View {
    let session: Session
    /// The thread, or `nil` for the main chat.
    let place: String?
    /// Whether the conversation's last row is a trail, which the rail carries on from.
    let followsTrail: Bool

    @State private var taking = false
    @State private var open = false

    var body: some View {
        let thread = session.resolved(place) ?? "main"
        if let line = session.browsing(in: thread), let browser = session.store.browser {
            let needsYou = browser.state == "needs_you" || browser.state == "taken"
            RailRow(dot: .live, breathing: true, starts: !followsTrail, continues: false) {
                Button(action: { if needsYou { takeOver() } }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            needsYou ? (browser.why ?? "\(LeadName.current) needs your hand") : line
                        )
                        .font(.footnote)
                        .foregroundStyle(.ariText)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: line)
                        if needsYou {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.point.up.left")
                                Text(taking ? "Opening…" : "Tap to take the page")
                            }
                            .font(.caption)
                            .foregroundStyle(.ariBone)
                        } else if let site = browser.site {
                            Text(site).font(.caption).foregroundStyle(.ariTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!needsYou || taking)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fullScreenCover(isPresented: $open) { TakeoverView() }
        }
    }

    private func takeOver() {
        taking = true
        let sync = session.sync
        Task {
            if let taken = try? await sync.ito.takeOverBrowser() {
                sync.store.take(browser: taken)
                open = true
            }
            taking = false
        }
    }
}
