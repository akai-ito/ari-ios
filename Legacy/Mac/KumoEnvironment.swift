import AriKit
import SwiftUI

/// What the phone's views read from their surroundings, set once for each of the Mac's windows: the
/// stores, the Desk's cards in the chat, the offline note, and where a link to the chat or a thread
/// goes, which on the Mac is the main window.
struct KumoEnvironment: ViewModifier {
    let model: KumoModel
    let session: Session
    let stores: Stores

    func body(content: Content) -> some View {
        content
            .environment(stores.places)
            .environment(stores.people)
            .environment(stores.summaries)
            .environment(stores.search)
            .environment(stores.memory)
            .environment(stores.motions)
            .environment(stores.made)
            .environment(stores.dreams)
            .environment(stores.understanding)
            .environment(stores.hands)
            .environment(stores.finder)
            .environment(\.offline, Offline(session))
            .environment(\.deskItems, DeskItems(session: session))
            .environment(\.attachmentBytes, AttachmentBytes(session: session))
            .environment(\.askKumo, AskKumo(session: session))
            .environment(\.filesActions, FilesActions(session: session))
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
        if let session = model.session, let stores = model.stores {
            modifier(KumoEnvironment(model: model, session: session, stores: stores))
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
