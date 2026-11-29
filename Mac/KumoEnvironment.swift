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
            .environment(
                \.deskItems,
                DeskItems(
                    card: { id in
                        guard let desk = session.desk else { return .loading }
                        return desk.waiting.first { $0.id == id }.map { .waiting($0) } ?? .settled
                    },
                    answer: { try await session.answer($0, $1) })
            )
            .environment(\.attachmentBytes) { await session.bytes(of: $0) }
            .environment(\.askKumo) { session.send($0) }
            .environment(\.filesActions, FilesActions(session: session))
            // "What changed" and a made page's thread go back to the main window.
            .environment(\.openInChat) { position in
                model.pane = .chat
                model.openingPosition = position
            }
            .environment(\.openThread) { model.pane = .thread($0) }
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
    @Entry var reflect: (() -> Void)?
    /// How the Mac sends what you write: ⌘↩, or ↩ with ⇧↩ for a new line.
    @Entry var sendsWithReturn = false
}
