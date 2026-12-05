import AriKit
import SwiftUI

/// What you said: a quiet bubble on the right, with the line it replies to above it.
struct YourBubble: View {
    let text: String
    let quote: String?
    let at: Date

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if let quote {
                Text(quote)
                    .font(.footnote)
                    .foregroundStyle(.ariSecondary)
                    .lineLimit(2)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(.ariLine).frame(width: 2)
                    }
            }
            Text(text)
                .font(.body)
                .foregroundStyle(.ariText)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 56)
        .padding(.trailing, 16)
        .padding(.vertical, 4)
    }
}

/// A message the server hasn't taken yet: faint while it goes, with Try again when it was refused.
struct SendingBubble: View {
    let message: Wire.NewMessage
    let refused: String?

    @Environment(Sync.self) private var sync

    var body: some View {
        let (quote, body) = ChatRowsCache.split(message.text)
        VStack(alignment: .trailing, spacing: 6) {
            YourBubble(text: body, quote: quote, at: .now)
                .opacity(refused == nil ? 0.55 : 1)
            if let refused {
                HStack(spacing: 14) {
                    Text(refused).foregroundStyle(.ariSecondary)
                    Button("Try again") { sync.resend(message.id) }
                    Button("Delete", role: .destructive) { sync.discard(message.id) }
                }
                .font(.caption)
                .buttonStyle(.plain)
                .padding(.trailing, 18)
            } else if case .offline = sync.link {
                Text("Sends when you're back online")
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
                    .padding(.trailing, 18)
            }
        }
    }
}

/// What Kumo said, in its serif, full width. While it streams it's revealed at reading pace, with
/// only this row redrawing (README).
struct KumoMessage: View {
    let message: Wire.Message
    let document: ReplyDocument
    let from: Wire.StartedBy?
    let streaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let from {
                Label(Self.caption(from), systemImage: Self.symbol(from))
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
            }
            if streaming {
                Revealed(document: document, length: document.length)
            } else {
                ReplyView(document: document, position: .infinity)
            }
            if message.outcome == .stopped || message.outcome == .interrupted {
                Text("Stopped")
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    static func caption(_ started: Wire.StartedBy) -> String {
        switch started {
        case .wakeUp: "From a wake-up"
        case .mail: "From your mail"
        default: "On its own"
        }
    }

    static func symbol(_ started: Wire.StartedBy) -> String {
        switch started {
        case .wakeUp: "alarm"
        case .mail: "envelope"
        default: "sparkle"
        }
    }
}

/// A streaming reply, revealed at reading pace from when it appeared, and never more than a few
/// lines behind what's arrived, so a long burst doesn't lag. Thirty frames a second while there's
/// more to show, still once it's caught up.
private struct Revealed: View {
    let document: ReplyDocument
    let length: Int

    @State private var appeared = Date.now

    /// Characters a second: a quick reader's pace.
    private static let pace = 80.0
    /// The most it falls behind what's arrived.
    private static let behind = 240.0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: caughtUp(at: .now))) { context in
            ReplyView(document: document, position: position(at: context.date))
        }
    }

    private func position(at now: Date) -> Double {
        let read = now.timeIntervalSince(appeared) * Self.pace
        return min(Double(length), max(read, Double(length) - Self.behind))
    }

    private func caughtUp(at now: Date) -> Bool {
        position(at: now) >= Double(length)
    }
}

extension ReplyDocument {
    /// How long the text is, in the units a reveal counts.
    var length: Int {
        blocks.last.map { block in
            block.runs.last.map { $0.start + $0.text.utf16.count } ?? block.start
        } ?? 0
    }
}

/// The pasteboard, the same on the iPhone and the Mac.
enum Pasteboard {
    static func copy(_ text: String) {
        #if os(iOS)
            UIPasteboard.general.string = text
        #else
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
