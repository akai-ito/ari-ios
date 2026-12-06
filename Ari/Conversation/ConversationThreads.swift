import AriKit
import SwiftUI

/// Moving a message: the one chosen from its own menu, or none yet, from the thread's ⋯ menu.
struct MoveRequest: Identifiable {
    let id = UUID()
    let chosen: Conversation.Entry?
}

/// Replying, moving and keeping a thread: what you do with threads from the conversation.
extension ConversationView {
    /// In a reply thread, the main chat's message it hangs from: the server's, or for one you're
    /// starting, the message you replied to.
    func anchor(of conversation: Conversation) -> Conversation.Entry? {
        guard let place else { return nil }
        if let anchor = conversation.anchor { return Conversation.Entry(anchor) }
        guard let replied = session.drafts[place] ?? nil else { return nil }
        return session.conversation(in: nil)[replied]
    }

    /// Replying to a message: in the main chat, it opens the thread under it, or starts one; in a
    /// thread, your next message quotes it.
    func reply(to entry: Conversation.Entry) {
        if place == nil {
            openedThread = OpenedThread(id: session.startThread(replyingTo: entry.id))
        } else {
            replyingTo = entry
        }
    }

    /// A message's own actions for threads: reply, and in a thread, move it elsewhere.
    @ViewBuilder
    func threadActions(for entry: Conversation.Entry) -> some View {
        if entry.position != nil {
            Button(
                place == nil ? "Reply in thread" : "Reply",
                systemImage: "arrowshape.turn.up.left"
            ) { reply(to: entry) }
            if place != nil, entry.id != conversation.anchor?.id {
                Button("Move…", systemImage: "arrow.turn.up.right") {
                    moving = MoveRequest(chosen: entry)
                }
            }
        }
    }

    /// The thread's ⋯ menu: done, or open again.
    func markDone(_ isDone: Bool) {
        guard let place else { return }
        Task { await session.setDone(place, isDone) }
    }

    func rename(to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let place, !trimmed.isEmpty else { return }
        Task { await session.rename(place, to: trimmed) }
    }

    /// Where a message can go, and which messages can go: the main chat and the other open threads.
    func moveSheet(_ request: MoveRequest) -> some View {
        let here = session.resolved(place)
        let movable = conversation.entries.filter { $0.isShown && $0.position != nil }
        return MoveSheet(
            messages: movable.reversed(), chosen: request.chosen,
            destinations: session.conversation(in: nil).openThreads.filter { $0.id != here },
            isInMainChat: place == nil
        ) { entry, destination in
            Task { await session.move(entry.id, to: destination) }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.ariBackground)
    }
}
