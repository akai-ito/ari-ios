import SwiftUI

extension View {
    /// Swipe to the right to reply: the row follows the finger with resistance, an arrow fades in,
    /// and past the threshold a tap of feedback says letting go will reply.
    func swipeToReply(enabled: Bool = true, _ reply: @escaping () -> Void) -> some View {
        modifier(SwipeToReply(isEnabled: enabled, reply: reply))
    }
}

private struct SwipeToReply: ViewModifier {
    let isEnabled: Bool
    let reply: () -> Void

    @State private var pull: CGFloat = 0
    @State private var armed = false

    private static let threshold: CGFloat = 64
    private static let most: CGFloat = 96

    func body(content: Content) -> some View {
        content
            .offset(x: pull)
            .background(alignment: .leading) {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(armed ? .ariText : .ariTertiary)
                    .scaleEffect(armed ? 1.15 : 0.85)
                    .opacity(min(1, pull / Self.threshold))
                    .padding(.leading, 16)
                    .animation(.spring(duration: 0.2), value: armed)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { drag in
                        let dx = drag.translation.width
                        guard dx > 0, abs(dx) > abs(drag.translation.height) * 1.5 else { return }
                        // Rubber-band past the threshold.
                        pull =
                            dx < Self.threshold
                            ? dx : Self.threshold + (dx - Self.threshold) * 0.3
                        pull = min(pull, Self.most)
                        armed = pull >= Self.threshold
                    }
                    .onEnded { _ in
                        if armed { reply() }
                        armed = false
                        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { pull = 0 }
                    },
                isEnabled: isEnabled
            )
            .sensoryFeedback(.impact(weight: .light), trigger: armed) { _, now in now }
            .accessibilityAction(named: "Reply") { if isEnabled { reply() } }
    }
}
