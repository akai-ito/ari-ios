import AriKit
import SwiftUI

/// The end of a conversation while Kumo's hands are busy in it: its live line on the rail, which
/// takes you to the page when it needs you or is yours.
struct HandsTail: View {
    let session: Session
    /// The thread, or `nil` for the main chat.
    let place: String?
    /// Whether the conversation's last row is a trail, which the rail carries on from.
    let followsTrail: Bool

    var body: some View {
        let hands = session.hands
        if let line = hands.line(in: session.resolved(place) ?? "main") {
            RailRow(dot: .live, breathing: true, starts: !followsTrail, continues: false) {
                LiveBrowseLine(line: line, hands: hands, open: Self.opens(line, hands))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// What a tap on the line does: take the page when it needs you or is yours. Kumo at work has
    /// none, as the server shows the page only while you hold it.
    private static func opens(_ line: LiveLine, _ hands: Hands) -> (() -> Void)? {
        switch line.kind {
        case .browsing: nil
        case .needsYou, .yours: { Task { await hands.takeOver() } }
        }
    }
}

/// Kumo's live line while it browses: where it is and what it's doing, what a tap does, and, while
/// you hold the page, a small live picture of it.
struct LiveBrowseLine: View {
    let line: LiveLine
    let hands: Hands
    let open: (() -> Void)?

    var body: some View {
        if let open {
            Button(action: open) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else {
            content.accessibilityElement(children: .combine)
        }
    }

    private var content: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(line.text)
                    .font(.footnote)
                    .foregroundStyle(.ariText)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: line.text)
                if let hint = line.hint {
                    HStack(spacing: 4) {
                        Image(systemName: "hand.point.up.left")
                        Text(hint)
                    }
                    .font(.caption)
                    .foregroundStyle(.ariBone)
                }
            }
            Spacer(minLength: 4)
            if line.showsPicture {
                LivePicture(hands: hands, width: 40)
            }
        }
        .contentShape(Rectangle())
    }
}

/// A small live picture of the page, while it's on screen.
struct LivePicture: View {
    let hands: Hands
    let width: CGFloat

    var body: some View {
        let page = PageGeometry.phone
        Group {
            if let image = hands.stream.flatMap({ LiveFrame.of($0).image }) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(Color.ariSurface)
            }
        }
        .livePictures(of: hands.stream)
        .frame(width: width, height: width * page.height / page.width, alignment: .top)
        .clipShape(.rect(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(
                Color.ariLine, lineWidth: 1)
        )
        .accessibilityHidden(true)
        .onAppear { hands.watch() }
        .onDisappear { hands.unwatch() }
    }
}
