import AriKit
import SwiftUI

/// What files and proposed changes can do in the conversation: read what you've already tapped
/// on them, and send what a tap says. Equal while it's the same connection in the same place, so a
/// conversation redrawing every frame as a reply reveals doesn't redraw every card reading it.
struct FilesActions: Equatable {
    var store: Store?
    var sync: Sync?
    /// Where the cards are: the main chat (`nil`), or the thread a tap goes back into.
    var place: String?

    static func == (a: FilesActions, b: FilesActions) -> Bool {
        a.sync === b.sync && a.place == b.place
    }

    /// The thread the cards are in.
    var thread: String { place ?? "main" }

    /// What you've chosen on the proposed changes in Kumo's message, in the thread the card is in.
    func decisions(on message: String) -> [String: (choice: YourTap.Choice, sent: String)] {
        guard let store, let sync else { return [:] }
        return store.log(thread).decisions(on: message, sending: sync.sending)
    }

    /// Whether Kumo is still on what your message asked.
    func isWorking(on message: String) -> Bool {
        guard let store, let sync else { return false }
        return store.log(thread).isWorking(on: message, sending: sync.sending)
    }

    /// Sends a tap's message, as if you'd typed its words, into the thread the card is in.
    func send(_ tap: YourTap, saying words: String) {
        sync?.send(
            Wire.NewMessage(
                id: "msg-\(UUID().uuidString.lowercased())", thread: thread,
                text: tap.message(saying: words)))
    }
}

extension EnvironmentValues {
    @Entry var filesActions = FilesActions()
}

extension View {
    /// Files and Kumo's proposed changes in the chat or a thread (`place`): a tap goes as your
    /// message, into the same place.
    func filesInChat(place: String?) -> some View {
        modifier(FilesInChat(place: place))
    }
}

private struct FilesInChat: ViewModifier {
    let place: String?

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    func body(content: Content) -> some View {
        content.environment(\.filesActions, FilesActions(store: store, sync: sync, place: place))
    }
}

// MARK: - Shared pieces

/// A card's button, smaller than the Desk's so two sit beside a line.
struct SmallPill: View {
    let title: String
    var acts = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(acts ? Color.ariBackground : .ariText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background {
                    if acts {
                        Capsule().fill(Color.ariText)
                    } else {
                        Capsule().strokeBorder(Color.ariLine, lineWidth: 1)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
    }
}
