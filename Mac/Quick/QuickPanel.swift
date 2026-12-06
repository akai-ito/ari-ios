import AppKit
import AriKit
import SwiftUI

/// The quick window: a floating panel over any app, like Spotlight, opened with ⌥Space. Return
/// asks in the main chat, so there's one conversation and one memory; Kumo's answer shows in a few
/// lines with its choices. ⌘O opens the main window there; esc, or clicking elsewhere, closes it.
@MainActor
final class QuickPanel: NSObject, NSWindowDelegate {
    private let model: KumoModel
    private lazy var panel = makePanel()
    /// What the panel shows: emptied each time it opens.
    private let state = QuickState()

    init(model: KumoModel) {
        self.model = model
    }

    func toggle() {
        panel.isVisible ? close() : show()
    }

    func show() {
        state.reset()
        panel.place()
        // A panel that doesn't activate Kumo: the app you were in stays in front behind it.
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel.orderOut(nil)
    }

    /// Asks in the main chat, as Return does.
    func ask(_ question: String) {
        // The question stays at the top while its answer comes; Return again doesn't repeat it.
        guard question != state.askedText, let session = model.session,
            let id = session.send(question, in: nil)
        else { return }
        state.question = question
        state.askedText = question
        state.asked = id
    }

    /// The main window, at the main chat.
    func openInWindow() {
        close()
        model.reflecting = nil
        model.pane = .chat
        model.showMainWindow?()
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func makePanel() -> QuickWindow {
        let panel = QuickWindow()
        panel.delegate = self
        let root = QuickView(
            model: model, state: state, close: { [weak self] in self?.close() },
            open: { [weak self] in self?.openInWindow() },
            ask: { [weak self] in self?.ask($0) }
        )
        .kumoEnvironment(model)
        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = [.preferredContentSize]
        panel.contentViewController = controller
        return panel
    }
}

/// A borderless floating panel that can take typing without bringing Kumo's other windows forward,
/// and grows downward from where it opened.
final class QuickWindow: NSPanel {
    private var top: CGFloat?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 80),
            styleMask: [.nonactivatingPanel, .fullSizeContentView], backing: .buffered,
            defer: true)
        isMovableByWindowBackground = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        appearance = NSAppearance(named: .darkAqua)
    }

    override var canBecomeKey: Bool { true }

    /// A third of the way down the screen with the pointer, centred.
    func place() {
        guard
            let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main
        else { return }
        let visible = screen.visibleFrame
        top = visible.maxY - visible.height / 4
        setFrameOrigin(
            NSPoint(x: visible.midX - frame.width / 2, y: (top ?? visible.midY) - frame.height))
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var frame = frameRect
        if let top { frame.origin.y = top - frame.height }
        super.setFrame(frame, display: flag)
    }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}

/// What the quick window asked, so it can show Kumo's answer to it.
@MainActor
@Observable
final class QuickState {
    var question = ""
    /// The message it sent, once it has, and its words.
    var asked: String?
    var askedText: String?

    func reset() {
        question = ""
        asked = nil
        askedText = nil
    }
}

/// The panel's face: Kumo and your question, then its answer and choices, and the keys.
private struct QuickView: View {
    let model: KumoModel
    @Bindable var state: QuickState
    let close: () -> Void
    let open: () -> Void
    let ask: (String) -> Void

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                KumoFace(mood: working ? .focused : .calm, size: 26)
                    .frame(width: 30, height: 28)
                TextField(
                    "", text: $state.question,
                    prompt: Text("Ask \(LeadName.current)").foregroundStyle(.ariTertiary),
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 20))
                .foregroundStyle(.ariText)
                .lineLimit(1...4)
                .focused($focused)
                .onSubmit { ask(state.question) }
                KeyCap(text: QuickShortcut.current.label)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            if let session = model.session, let asked = state.asked {
                Divider().overlay(Color.ariLine)
                QuickAnswer(session: session, asked: asked)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            }
            Divider().overlay(Color.ariLine)
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Circle().strokeBorder(.ariTertiary, lineWidth: 1).frame(width: 8, height: 8)
                    Text(
                        model.session == nil
                            ? "Connect Kumo to your box first" : "In your main chat")
                }
                Spacer()
                key("↩", "Ask")
                Button(action: open) { key("⌘O", "Open in \(LeadName.current)") }
                    .buttonStyle(.plain)
                    .keyboardShortcut("o")
                Button(action: close) { key("esc", "Close") }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
            }
            .font(.caption)
            .foregroundStyle(.ariTertiary)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .frame(width: 600)
        .background(Color.ariBackground.opacity(0.94))
        .background(.ultraThinMaterial)
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .ignoresSafeArea()
        .onAppear { focused = true }
        .onChange(of: state.asked) { focused = true }
    }

    private var working: Bool {
        guard let session = model.session, state.asked != nil else { return false }
        return session.conversation(in: nil).turn != nil
    }

    private func key(_ cap: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            KeyCap(text: cap)
            Text(title)
        }
    }

}

/// Kumo's answer to what the quick window asked: what it's doing, its words when they come, and
/// the choices it offers, each answering with a tap.
private struct QuickAnswer: View {
    let session: Session
    let asked: String

    var body: some View {
        let conversation = session.conversation(in: nil)
        let after = conversation.entries.drop { $0.id != asked }.dropFirst()
        let reply = after.last { $0.role == .agent && $0.isShown }
        VStack(alignment: .leading, spacing: 12) {
            if let line = conversation.turn?.status?.label ?? lastStep(in: conversation) {
                HStack(spacing: 6) {
                    Circle().fill(.ariTertiary).frame(width: 4, height: 4)
                    Text(line).lineLimit(1)
                }
                .font(.callout)
                .foregroundStyle(.ariTertiary)
                .transition(.opacity)
            }
            if let ask = conversation.waitingAsk,
                reply == nil || ask.at > (reply?.at ?? .distantPast)
            {
                Text(Self.attributed(ask.question))
                    .font(.system(size: 16, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(.ariText)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let reply {
                Text(Self.attributed(reply.text))
                    .font(.system(size: 16, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(.ariText)
                    .lineLimit(8)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else if conversation.turn == nil {
                Text("Sent. \(LeadName.current) answers in your main chat.")
                    .font(.callout)
                    .foregroundStyle(.ariTertiary)
            }
            if let ask = conversation.waitingAsk, !ask.options.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(ask.options.enumerated()), id: \.offset) { index, option in
                        Button {
                            session.send(option.label, in: nil)
                        } label: {
                            Text(option.label)
                                .font(.callout.weight(index == 0 ? .semibold : .regular))
                                .foregroundStyle(index == 0 ? .ariBackground : .ariText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    index == 0 ? Color.ariText : Color.ariField, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: conversation.turn?.status?.label)
    }

    /// What Kumo did last for this question, such as "Checked your calendar", once it's done.
    private func lastStep(in conversation: Conversation) -> String? {
        guard let position = conversation[asked]?.position else { return nil }
        return conversation.steps.last { $0.position > position }?.title
    }

    static func attributed(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
