import AriKit
import SwiftUI

/// You hold the page Kumo was on: the site at its real phone size (taps go to the page, the iOS
/// keyboard types into it), a slim header in Kumo's words saying what it needs and where you are,
/// and Hand back to Kumo at the bottom, riding above the keyboard. Nothing of remote desktop: no
/// frame, no zoom, no cursor.
struct TakeoverScreen: View {
    let hands: Hands

    @Environment(\.keyboardShown) private var keyboard
    @State private var typing = false

    var body: some View {
        let takeover = hands.takeover
        let holding = takeover?.acceptsInput ?? false
        VStack(spacing: 0) {
            TakeoverHeader(
                title: Self.title(takeover), site: LiveLine.site(hands.browser.site) ?? "",
                slow: hands.stream?.isDegraded ?? false,
                reconnecting: hands.stream?.isReconnecting ?? false, leave: hands.leave)
            ZStack {
                if let stream = hands.stream {
                    PageSurface(
                        stream: stream, need: takeover?.need, live: holding, keyboard: keyboard,
                        typing: $typing, send: hands.send)
                }
                TakeoverCover(
                    takeover: takeover, picture: hands.stream?.picture != nil,
                    ended: hands.stream?.endReason,
                    retry: { Task { await hands.takeOver() } }, close: hands.close)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HandBackBar(
                problem: takeover?.problem,
                busy: takeover?.phase == .handingBack,
                enabled: holding,
                typing: $typing
            ) {
                Task { await hands.handBack() }
            }
        }
        .background(Color.ariBackground)
        .onAppear { hands.watch() }
        .onDisappear { hands.unwatch() }
    }

    /// What Kumo needs, in its words; a plain line for each kind when it gave none.
    static func title(_ takeover: Takeover?) -> String {
        if let why = takeover?.why, !why.isEmpty { return why }
        return switch takeover?.need?.shown {
        case .login: "Log in, then hand back"
        case .code: "Put the code in, then hand back"
        case .captcha: "Get past the check, then hand back"
        case .payment: "Check the order and press Pay yourself"
        default: "You have the page"
        }
    }
}

/// The takeover's header: Kumo, waiting on you; what it needs, in its serif; the site (or, only
/// when the stream struggles, that it's slow); and a menu.
struct TakeoverHeader: View {
    let title: String
    let site: String
    var slow = false
    /// The picture isn't live: the connection dropped.
    var reconnecting = false
    let leave: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            PresenceView(history: PoseHistory(.asking), size: 24)
                .padding(.leading, 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.ariName)
                    .foregroundStyle(.ariText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Group {
                    if reconnecting {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("Reconnecting…")
                        }
                        .foregroundStyle(.ariBone)
                    } else if slow {
                        HStack(spacing: 5) {
                            Image(systemName: "wifi.exclamationmark")
                            Text("Slow connection · taps may lag")
                        }
                        .foregroundStyle(.ariBone)
                    } else {
                        // The site the page was on when you took it: the stream doesn't say
                        // where it goes after, so there's no padlock to vouch for it.
                        Text(site).foregroundStyle(.ariTertiary)
                    }
                }
                .font(.caption)
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            Menu {
                Button("Leave it with me for now", systemImage: "hand.raised", action: leave)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.ariText)
                    .frame(width: 36, height: 36)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background(Color.ariBackground)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.ariLine).frame(height: 1)
        }
    }
}

/// The bar under the page: the keyboard, and one wide Hand back to Kumo. Above the keyboard, it
/// slims down.
struct HandBackBar: View {
    var problem: String?
    var busy = false
    var enabled = true
    /// Whether you're typing into the page.
    @Binding var typing: Bool
    let handBack: () -> Void

    @Environment(\.keyboardShown) private var keyboard

    var body: some View {
        let height: CGFloat = keyboard ? 42 : 50
        VStack(spacing: 6) {
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.ariSecondary)
                    .padding(.top, 8)
            }
            HStack(spacing: 10) {
                // The stream doesn't say when a field on the page takes the focus, so the keyboard
                // comes when you ask: tap the field on the page, then this.
                Button {
                    typing.toggle()
                } label: {
                    Image(systemName: typing ? "keyboard.chevron.compact.down" : "keyboard")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.ariText)
                        .frame(width: height, height: height)
                        .overlay(Circle().strokeBorder(Color.ariLine, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.5)
                .accessibilityLabel(typing ? "Hide the keyboard" : "Type into the page")
                Button(action: handBack) {
                    Text("Hand back to \(LeadName.current)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.ariBackground)
                        .opacity(busy ? 0 : 1)
                        .overlay {
                            if busy { ProgressView().tint(.ariBackground) }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .background(Color.ariText, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!enabled || busy)
                .opacity(enabled || busy ? 1 : 0.5)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, keyboard ? 7 : 10)
        .padding(.bottom, keyboard ? 7 : 4)
        .background(Color.ariBackground)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.ariLine).frame(height: 1)
        }
    }
}

/// Over the page while it isn't yours yet, or no longer is: taking it, the server refusing, the
/// page gone back, or the browser stopped.
private struct TakeoverCover: View {
    let takeover: Takeover?
    let picture: Bool
    let ended: String?
    let retry: () -> Void
    let close: () -> Void

    var body: some View {
        if let message {
            VStack(spacing: 14) {
                Text(message)
                    .font(.ariBody)
                    .foregroundStyle(.ariText)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    if canRetry { DeskPill(title: "Try again", acts: true, action: retry) }
                    DeskPill(title: "Close", action: close)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.ariBackground.opacity(0.92))
        } else if takeover?.phase == .taking || !picture {
            VStack(spacing: 10) {
                ProgressView().tint(.ariSecondary)
                Text(takeover?.phase == .taking ? "Asking for the page…" : "Loading the page…")
                    .font(.footnote)
                    .foregroundStyle(.ariSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.ariBackground.opacity(picture ? 0.6 : 1))
            .allowsHitTesting(false)
        }
    }

    private var message: String? {
        if let ended { return ended }
        switch takeover?.phase {
        case .failed(let why), .lost(let why): return why
        default: return nil
        }
    }

    private var canRetry: Bool {
        if ended != nil { return false }
        if case .failed = takeover?.phase { return true }
        return false
    }
}

extension EnvironmentValues {
    /// Whether the keyboard is up, for the takeover's bar to slim down.
    @Entry var keyboardShown = false
}
