import AriKit
import SwiftUI

/// The end of a conversation while Kumo's hands are busy in it: its live line on the rail, which
/// lets you watch it at work, or takes you to the page when it needs you or is yours.
struct HandsTail: View {
    let session: Session
    /// The thread, or `nil` for the main chat.
    let place: String?
    /// Whether the conversation's last row is a trail, which the rail carries on from.
    let followsTrail: Bool

    @State private var peeking = false

    var body: some View {
        let hands = session.hands
        if let line = hands.line(in: session.resolved(place) ?? "main") {
            RailRow(dot: .live, breathing: true, starts: !followsTrail, continues: false) {
                LiveBrowseLine(line: line, hands: hands) { open(line, hands) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(isPresented: $peeking) {
                PeekSheet(hands: hands) {
                    peeking = false
                    Task { await hands.takeOver() }
                }
                .presentationDetents([.large])
                .presentationBackground(Color.ariBackground)
            }
        }
    }

    /// A tap on the line: watch Kumo at work, or take the page when it needs you or is yours.
    private func open(_ line: LiveLine, _ hands: Hands) {
        switch line.kind {
        case .browsing: peeking = true
        case .needsYou, .yours: Task { await hands.takeOver() }
        }
    }
}

/// Kumo's live line while it browses: where it is and what it's doing, what a tap does, and a
/// small live picture of the page.
struct LiveBrowseLine: View {
    let line: LiveLine
    let hands: Hands
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(line.text)
                        .font(.footnote)
                        .foregroundStyle(.ariText)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: line.text)
                    HStack(spacing: 4) {
                        Image(systemName: line.kind == .browsing ? "eye" : "hand.point.up.left")
                        Text(line.hint)
                    }
                    .font(.caption)
                    .foregroundStyle(line.kind == .browsing ? Color.ariTertiary : .ariBone)
                }
                Spacer(minLength: 4)
                LivePicture(hands: hands, width: 40)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A small live picture of the page, while it's on screen.
struct LivePicture: View {
    let hands: Hands
    let width: CGFloat

    var body: some View {
        let page =
            hands.stream?.view.map { CGSize(width: $0.width, height: $0.height) }
            ?? PageGeometry.phone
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

/// Watching Kumo work, live and watch-only: the page shrunk inside a frame (your taps do nothing on
/// it), what Kumo's doing in a line, and Take over.
struct PeekSheet: View {
    let hands: Hands
    let takeOver: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Circle().fill(Color.ariBone).frame(width: 6, height: 6)
                        Text("Watching \(LeadName.current) · live")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.ariSecondary)
                    Text(LiveLine.site(hands.browser.site).map { "On \($0)" } ?? "On the web")
                        .font(.ariHeading)
                        .foregroundStyle(.ariText)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.ariText)
                        .frame(width: 36, height: 36)
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)

            GeometryReader { proxy in
                let page =
                    hands.stream?.view.map { CGSize(width: $0.width, height: $0.height) }
                    ?? PageGeometry.phone
                let aspect = page.height / page.width
                let width = min(proxy.size.width * 0.78, proxy.size.height / aspect)
                Group {
                    if let image = hands.stream.flatMap({ LiveFrame.of($0).image }) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ZStack {
                            Rectangle().fill(Color.ariSurface)
                            ProgressView().tint(.ariSecondary)
                        }
                    }
                }
                .livePictures(of: hands.stream)
                .frame(width: width, height: width * aspect, alignment: .top)
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.ariLine, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.vertical, 16)
            .accessibilityLabel("The page \(LeadName.current) is on, live")

            VStack(spacing: 14) {
                Text(doing)
                    .font(.system(.callout, design: .serif))
                    .foregroundStyle(.ariText)
                Button(action: takeOver) {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.point.up.left")
                        Text("Take over")
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.ariText)
                    .padding(.horizontal, 26)
                    .frame(height: 46)
                    .overlay(Capsule().strokeBorder(Color.ariLine, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Text("\(LeadName.current) waits while you have the page")
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
            }
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .onAppear { hands.watch() }
        .onDisappear { hands.unwatch() }
    }

    /// What Kumo's doing, in its words: the server's step.
    private var doing: String {
        guard let doing = hands.browser.step else { return LiveLine(hands.browser)?.text ?? "" }
        return doing.prefix(1).uppercased() + doing.dropFirst()
    }
}
