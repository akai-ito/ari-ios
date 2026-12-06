import AppIntents
import AriKit
import Foundation

/// "Ask Kumo": what you say goes to Kumo in the main chat, and Siri reads its answer when it comes
/// within half a minute; a longer one waits in Ito.
struct AskAriIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Kumo"
    static let description = IntentDescription("Ask Kumo something, and hear its answer.")

    @Parameter(title: "What to ask", requestValueDialog: "What would you like to ask?")
    var message: String

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let sync = model.sync else { throw AskKumoError.notConnected }
        sync.start()
        let id = "msg-\(UUID().uuidString.lowercased())"
        let sent = try? await sync.ito.sendMessage(
            Wire.NewMessage(id: id, thread: "main", text: message))
        guard let turn = sent?.turn else { throw AskKumoError.notSent }
        let log = sync.store.log("main")
        for _ in 0..<60 {
            if let ended = log.turns[turn], ended.state == .ended {
                let answer = log.messages.last {
                    $0.turn == turn && $0.role == .kumo && $0.kind == .reply
                }
                if let answer { return .result(dialog: IntentDialog(stringLiteral: answer.text)) }
                break
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return .result(dialog: "Kumo's on it. Its answer will be in Ito.")
    }
}

enum AskKumoError: Error, CustomLocalizedStringResourceConvertible {
    case notConnected, notSent

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notConnected: "Ito isn't connected to your server yet."
        case .notSent: "Kumo couldn't be reached. Try again in Ito."
        }
    }
}
