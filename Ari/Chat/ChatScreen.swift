import AriKit
import SwiftUI

/// A conversation with Kumo: the main chat, or one of its side threads. The newest rows in a plain
/// stack that starts at the bottom, the composer under them. Swipe a message to the right to reply
/// to it; swipe the conversation to the left to see when everything was said.
struct ChatScreen: View {
    let thread: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var cache = ChatRowsCache()
    @State private var replyingTo: Wire.Message?
    /// How far the conversation is pulled to the left, showing times.
    @State private var timesPull: CGFloat = 0
    @State private var loadingEarlier = false

    private static let timesWidth: CGFloat = 64

    var body: some View {
        let log = store.log(thread)
        let rows = cache.rows(for: log, sending: sync.sending, refused: sync.refused)
        VStack(spacing: 0) {
            Conversation(
                rows: rows, timesPull: timesPull, loadingEarlier: loadingEarlier,
                reply: { replyingTo = $0 }, loadEarlier: loadEarlier
            )
            .simultaneousGesture(timesGesture)
            ComposerBar(
                thread: thread, running: log.running?.id, replyingTo: $replyingTo,
                send: send, stop: stop)
        }
        .background(.ariBackground)
        .task(id: thread) { await sync.open(thread: thread) }
    }

    /// Pulls the conversation left to show times, and lets go back.
    private var timesGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { drag in
                let horizontal = abs(drag.translation.width) > abs(drag.translation.height) * 1.5
                guard horizontal, drag.translation.width < 0 else { return }
                timesPull = min(-drag.translation.width, Self.timesWidth * 1.3)
            }
            .onEnded { _ in
                withAnimation(.spring(duration: 0.3, bounce: 0.15)) { timesPull = 0 }
            }
    }

    private func loadEarlier() {
        guard !loadingEarlier else { return }
        loadingEarlier = true
        Task {
            await sync.loadEarlier(in: thread)
            loadingEarlier = false
        }
    }

    private func send(_ text: String, _ attachments: [String]) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty || !attachments.isEmpty else { return }
        let said = replyingTo.map { ChatRowsCache.replying(to: $0, with: words) } ?? words
        replyingTo = nil
        sync.send(
            Wire.NewMessage(
                id: "msg-\(UUID().uuidString.lowercased())", thread: thread, text: said,
                attachments: attachments.isEmpty ? nil : attachments))
    }

    private func stop(_ turn: String) {
        Task { _ = try? await sync.ito.stopTurn(turn: turn) }
    }
}

/// The rows, newest at the bottom. It follows the end when a row is added, without animation, and
/// never for a change in height: following every change, animated, fed itself and froze (README).
private struct Conversation: View {
    let rows: [ChatRow]
    let timesPull: CGFloat
    let loadingEarlier: Bool
    let reply: (Wire.Message) -> Void
    let loadEarlier: () -> Void

    @State private var position = ScrollPosition(edge: .bottom)

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    RowView(
                        row: row, timesPull: timesPull, loadingEarlier: loadingEarlier,
                        reply: reply, loadEarlier: loadEarlier
                    )
                    .id(row.id)
                }
            }
            .padding(.vertical, 12)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: rows.last?.id) { _, _ in
            position.scrollTo(edge: .bottom)
        }
    }
}

/// One row, as wide as the screen so scrolling to it never slides sideways (README).
private struct RowView: View {
    let row: ChatRow
    let timesPull: CGFloat
    let loadingEarlier: Bool
    let reply: (Wire.Message) -> Void
    let loadEarlier: () -> Void

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .offset(x: -timesPull)
            .overlay(alignment: .trailing) {
                if timesPull > 0, let at = row.at {
                    Text(at, format: .dateTime.hour().minute())
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.ariTertiary)
                        .opacity(min(1, timesPull / 48))
                        .padding(.trailing, 12)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch row {
        case .earlier:
            Button(action: loadEarlier) {
                Text(loadingEarlier ? "Reading…" : "Earlier messages")
                    .font(.footnote)
                    .foregroundStyle(.ariSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        case .day(let day):
            DayDivider(day: Day(rawValue: day))
        case .yours(let message, let quote, let body):
            VStack(alignment: .trailing, spacing: 6) {
                if !message.attachments.isEmpty {
                    MessageAttachments(attachments: message.attachments)
                        .padding(.trailing, 16)
                }
                if !body.isEmpty { YourBubble(text: body, quote: quote, at: message.at) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .swipeToReply { reply(message) }
            .contextMenu { MessageMenu(text: message.text, reply: { reply(message) }) }
        case .sending(let message, let refused):
            SendingBubble(message: message, refused: refused)
        case .kumo(let message, let document, let from, let streaming):
            KumoMessage(message: message, document: document, from: from, streaming: streaming)
                .swipeToReply { reply(message) }
                .contextMenu { MessageMenu(text: message.text, reply: { reply(message) }) }
        case .note(_, let document):
            ReplyView(document: document, position: .infinity, tone: .note)
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
        case .trail(let turn, let steps):
            TrailRow(turn: turn, steps: steps)
        case .ask(let ask):
            AskRow(ask: ask)
        }
    }
}

/// Copy and Reply, on a long press.
private struct MessageMenu: View {
    let text: String
    let reply: () -> Void

    var body: some View {
        Button("Reply", systemImage: "arrowshape.turn.up.left", action: reply)
        Button("Copy", systemImage: "doc.on.doc") { Pasteboard.copy(text) }
        ShareLink(item: text)
    }
}

private struct DayDivider: View {
    let day: Day

    var body: some View {
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(.ariTertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .padding(.bottom, 8)
    }

    private var title: String {
        let today = Day(.now)
        if day == today { return "Today" }
        if day == today.adding(days: -1) { return "Yesterday" }
        guard let start = day.start() else { return day.rawValue }
        return start.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}
