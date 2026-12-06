import AriKit
import SwiftUI

// Opening things in motion and pages Kumo made from a screen that lists them, such as Life: each
// opens full screen over it, as from the chat, a thing grown from the row you tapped.

extension EnvironmentValues {
    /// Opens a page Kumo made full screen over the screen that set it.
    @Entry var madeOpener: EnvironmentAction<String>?
}

extension View {
    /// Things in motion and pages Kumo made, opened from inside this view, open full screen over
    /// it.
    func opensMotionAndMade() -> some View {
        modifier(OpensMotionAndMade())
    }
}

private struct OpensMotionAndMade: ViewModifier {
    @State private var opened: OpenedMotion?
    @State private var made: OpenedMade?
    @Namespace private var space

    func body(content: Content) -> some View {
        content
            .environment(
                \.motionOpener,
                MotionOpener(namespace: space) { id, source in
                    opened = OpenedMotion(id: id, source: source)
                }
            )
            .environment(\.madeOpener, EnvironmentAction("made") { made = OpenedMade(id: $0) })
            .motionCover($opened, in: space)
            .fullScreenCover(item: $made) { MadePageView(id: $0.id) }
            #if DEBUG
                .task {
                    if let id = DebugScript.motion {
                        opened = OpenedMotion(id: id, source: "row \(id)")
                    }
                    if let id = DebugScript.made { made = OpenedMade(id: id) }
                }
            #endif
    }
}

/// A page Kumo made, to open full screen.
struct OpenedMade: Identifiable, Hashable {
    let id: String
}

/// A row that opens a thing in motion full screen, grown from the row.
struct MotionRowButton<Label: View>: View {
    let id: String
    @ViewBuilder let label: Label

    @Environment(\.motionOpener) private var opener

    var body: some View {
        let source = "row \(id)"
        Button {
            opener.open?(id, source)
        } label: {
            label.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(opener.open == nil)
        .motionSource(source, in: opener.namespace)
        .accessibilityHint("Opens it")
    }
}

/// A row that opens a page Kumo made full screen.
struct MadeRowButton<Label: View>: View {
    let id: String
    @ViewBuilder let label: Label

    @Environment(\.madeOpener) private var opener

    var body: some View {
        Button {
            opener?(id)
        } label: {
            label.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(opener == nil)
        .accessibilityHint("Opens the page")
    }
}
