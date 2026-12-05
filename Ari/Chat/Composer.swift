import AriKit
import PhotosUI
import SwiftUI

/// The composer: what you're writing lives here alone, so typing never redraws the conversation
/// (README). Send while Kumo works and your words reach it in the middle of its turn; Stop ends it.
struct ComposerBar: View {
    let thread: String
    let running: String?
    @Binding var replyingTo: Wire.Message?
    let send: (String, [String]) -> Void
    let stop: (String) -> Void

    @Environment(Sync.self) private var sync
    @State private var text = ""
    @State private var pending = PendingAttachments()
    @State private var photo: PhotosPickerItem?
    @State private var choosingFile = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            if let replyingTo {
                ReplyingChip(message: replyingTo) { self.replyingTo = nil }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !pending.isEmpty {
                PendingStrip(pending: pending)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(alignment: .bottom, spacing: 10) {
                Menu {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label("Photo", systemImage: "photo")
                    }
                    Button("File", systemImage: "doc") { choosingFile = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.ariSecondary)
                        .frame(width: 38, height: 38)
                        .background(.ariSurface, in: Circle())
                }
                .accessibilityLabel("Add a photo or file")
                TextField("Message Kumo", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($focused)
                    .font(.body)
                    .foregroundStyle(.ariText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ariSurface, in: .rect(cornerRadius: 22, style: .continuous))
                if let running, text.isEmpty, pending.isEmpty {
                    CircleButton(symbol: "stop.fill", label: "Stop") { stop(running) }
                        .transition(.scale.combined(with: .opacity))
                } else {
                    CircleButton(
                        symbol: "arrow.up", label: "Send", disabled: blank || pending.isSending
                    ) {
                        send(text, pending.ids)
                        text = ""
                        pending.clear()
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .animation(.snappy(duration: 0.2), value: replyingTo?.id)
        .animation(.snappy(duration: 0.2), value: running == nil || !text.isEmpty)
        .onChange(of: replyingTo?.id) { _, id in if id != nil { focused = true } }
        // What you were writing in a thread waits there while you look elsewhere.
        .onAppear { text = Self.drafts[thread] ?? "" }
        .onChange(of: text) { _, now in Self.drafts[thread] = now }
        .onChange(of: photo) { _, picked in
            guard let picked else { return }
            pending.add(photo: picked, ito: sync.ito)
            photo = nil
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result { pending.add(file: url, ito: sync.ito) }
        }
        .animation(.snappy(duration: 0.2), value: pending.items.count)
    }

    private var blank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pending.ids.isEmpty
    }

    @MainActor private static var drafts: [String: String] = [:]
}

private struct ReplyingChip: View {
    let message: Wire.Message
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(.ariText).frame(width: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(message.role == .you ? "Replying to yourself" : "Replying to Kumo")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.ariSecondary)
                Text(message.text)
                    .font(.caption)
                    .foregroundStyle(.ariTertiary)
                    .lineLimit(1)
            }
            Spacer()
            Button("Cancel reply", systemImage: "xmark", action: cancel)
                .labelStyle(.iconOnly)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.ariSecondary)
                .buttonStyle(.plain)
        }
        .frame(height: 36)
        .padding(.horizontal, 6)
    }
}

/// A round button beside the composer.
struct CircleButton: View {
    let symbol: String
    let label: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(.ariBackground)
                .frame(width: 38, height: 38)
                .background(.ariText, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
        .sensoryFeedback(.impact(weight: .light), trigger: disabled) { was, now in was && !now }
    }
}
