import AriKit
import SwiftUI

/// The Mac's composer, made for writing at length: a roomy box that grows with what you write,
/// Return for a new line and ⌘↩ to send (or the other way round, in Settings), and Reflect beside
/// Send for when a message wants a page of its own. It takes what the phone's composer takes, so
/// the conversation hands either the same things.
struct RoomyComposer<Leading: View, Above: View>: View {
    @Binding var draft: String
    let role: ComposerRole
    var prompt = "Message \(LeadName.current)"
    let send: () -> Void
    let stop: () -> Void
    let leading: Leading
    let above: Above

    @Environment(\.reflect) private var reflect
    @Environment(\.sendsWithReturn) private var sendsWithReturn
    @FocusState private var focused: Bool

    init(
        draft: Binding<String>, role: ComposerRole, prompt: String = "Message \(LeadName.current)",
        send: @escaping () -> Void, stop: @escaping () -> Void,
        talk: (() -> Void)? = nil, talkReady: Bool = true,
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder above: () -> Above = { EmptyView() }
    ) {
        _draft = draft
        self.role = role
        self.prompt = prompt
        self.send = send
        self.stop = stop
        self.leading = leading()
        self.above = above()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            above
            VStack(alignment: .leading, spacing: 6) {
                field
                HStack(spacing: 10) {
                    leading
                    Spacer(minLength: 8)
                    hint
                    if let reflect {
                        Button(action: { reflect() }) {
                            HStack(spacing: 6) {
                                Image(systemName: "pencil.line")
                                Text("Reflect")
                                KeyCap(text: "⇧⌘R")
                            }
                            .font(.callout)
                            .foregroundStyle(.ariSecondary)
                        }
                        .buttonStyle(.plain)
                        .help("A quiet page for writing at length, in a thread of its own")
                    }
                    button
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(.ariSurface, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.ariLine, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(maxWidth: Rhythm.column + 40)
        .frame(maxWidth: .infinity)
        .onAppear { focused = true }
    }

    /// The words: sized by a hidden copy of them, so the box grows a line at a time up to a third
    /// of a page, then scrolls.
    private var field: some View {
        Text(draft.isEmpty ? " " : draft + " ")
            .font(.body)
            .lineSpacing(3)
            .lineLimit(14)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .overlay(alignment: .topLeading) {
                TextEditor(text: $draft)
                    .font(.body)
                    .lineSpacing(3)
                    .foregroundStyle(.ariText)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
                    .focused($focused)
                    .onKeyPress(.return, phases: .down) { press in
                        guard sendsWithReturn, press.modifiers.isEmpty else { return .ignored }
                        if role == .send { send() }
                        return .handled
                    }
                    .accessibilityLabel(prompt)
            }
            .overlay(alignment: .topLeading) {
                if draft.isEmpty {
                    Text(prompt)
                        .font(.body)
                        .foregroundStyle(.ariTertiary)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    private var hint: some View {
        HStack(spacing: 6) {
            Text(sendsWithReturn ? "⇧Return for a new line" : "Return for a new line")
            KeyCap(text: sendsWithReturn ? "↩" : "⌘↩")
            Text("sends")
        }
        .font(.caption)
        .foregroundStyle(.ariTertiary)
        .opacity(role == .send ? 1 : 0.6)
    }

    @ViewBuilder
    private var button: some View {
        let stops = role == .stop
        let base = Button(action: stops ? stop : send) {
            ZStack {
                if role == .send {
                    Circle().fill(.ariText)
                } else {
                    Circle().strokeBorder(.ariLine, lineWidth: 1)
                }
                Image(systemName: stops ? "stop.fill" : "arrow.up")
                    .font(.system(size: stops ? 11 : 14, weight: .bold))
                    .foregroundStyle(
                        role == .send ? .ariBackground : stops ? .ariText : .ariTertiary
                    )
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .disabled(role == .idle)
        .accessibilityLabel(stops ? "Stop" : "Send")
        .animation(.smooth(duration: 0.3), value: role)
        if stops {
            base.keyboardShortcut(.cancelAction)
        } else if sendsWithReturn {
            base
        } else {
            base.keyboardShortcut(.return, modifiers: .command)
        }
    }
}

/// A key or a shortcut, drawn as a small key cap: ⌘↩, esc, ⌥ Space.
struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.ariSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.ariField, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.ariLine, lineWidth: 0.5))
    }
}
