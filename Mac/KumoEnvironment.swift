import AriKit
import SwiftUI

/// What the phone's views read from their surroundings, set once for each of the Mac's windows: the
/// store and the session's models, the Desk's cards in the chat, the offline note, and where a link
/// to the chat or a thread goes, which on the Mac is the main window.
struct KumoEnvironment: ViewModifier {
    let model: KumoModel
    let sync: Sync
    let session: Session

    func body(content: Content) -> some View {
        content
            .environment(sync)
            .environment(sync.store)
            .environment(session)
            .environment(session.places)
            .environment(session.people)
            .environment(session.summaries)
            .environment(session.search)
            .environment(session.memory)
            .environment(session.dreams)
            .environment(session.understanding)
            .environment(model.finder)
            .environment(\.offline, Offline(session))
            .environment(\.deskItems, DeskItems(session: session))
            .environment(\.attachmentBytes, AttachmentBytes(sync: sync))
            .environment(\.askKumo, AskKumo(session: session))
            // "What changed" and a made page's thread go back to the main window.
            .environment(
                \.openInChat,
                EnvironmentAction(ObjectIdentifier(model)) { position in
                    model.pane = .chat
                    model.openingPosition = position
                }
            )
            .environment(
                \.openThread,
                EnvironmentAction(ObjectIdentifier(model)) { model.pane = .thread($0) }
            )
            .preferredColorScheme(.dark)
            .tint(.ariText)
    }
}

extension View {
    /// The phone's surroundings for its views, in one of the Mac's windows; nothing until there's a
    /// box to read from.
    @ViewBuilder
    func kumoEnvironment(_ model: KumoModel) -> some View {
        if let sync = model.sync, let session = model.session {
            modifier(KumoEnvironment(model: model, sync: sync, session: session))
        } else {
            preferredColorScheme(.dark).tint(.ariText)
        }
    }
}

extension EnvironmentValues {
    /// Opens Reflect: a calm page for writing at length, in a side thread of its own.
    @Entry var reflect: EnvironmentAction<Void>?
    /// How the Mac sends what you write: ⌘↩, or ↩ with ⇧↩ for a new line.
    @Entry var sendsWithReturn = false
}
