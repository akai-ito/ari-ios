import AppKit
import AriKit
import Observation
import UserNotifications

/// Mac banners from Kumo. The Mac keeps the stream open while Kumo runs, in the menu bar or its
/// window, so it notifies from what it hears rather than through push: every message from Kumo,
/// unless its window is in front (Settings can change that). Each can be answered in the banner;
/// a draft opens or waits for later, and nothing is sent without your tap.
@MainActor
final class MacNotifier: NSObject, UNUserNotificationCenterDelegate {
    private let model: KumoModel
    private var notices = LiveNotices()
    /// The session `notices` learnt from: a new one starts over, quietly.
    private var listening: ObjectIdentifier?

    static let replyCategory = "kumo.reply"
    static let draftCategory = "kumo.draft"
    private static let reply = "reply"
    private static let openDraft = "draft.open"
    private static let later = "draft.later"

    init(model: KumoModel) {
        self.model = model
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let reply = UNTextInputNotificationAction(
            identifier: Self.reply, title: "Reply", options: [], textInputButtonTitle: "Send",
            textInputPlaceholder: "Reply to \(LeadName.current)")
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.replyCategory, actions: [reply], intentIdentifiers: []),
            UNNotificationCategory(
                identifier: Self.draftCategory,
                actions: [
                    UNNotificationAction(
                        identifier: Self.openDraft, title: "Open the draft", options: [.foreground]),
                    UNNotificationAction(identifier: Self.later, title: "Later", options: []),
                ], intentIdentifiers: []),
        ])
        Task { _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge]) }
        watch()
    }

    /// Looks again whenever what it read changes.
    private func watch() {
        withObservationTracking {
            check()
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    private func check() {
        guard let session = model.session else {
            listening = nil
            return
        }
        if listening != ObjectIdentifier(session) {
            listening = ObjectIdentifier(session)
            notices = LiveNotices()
        }
        let new = notices.update(session.conversation, desk: session.desk)
        guard !new.isEmpty, MacSettings.notifies(lookingAt: Self.lookingAtKumo) else { return }
        for notice in new { post(notice) }
    }

    /// Kumo's own window is in front.
    private static var lookingAtKumo: Bool {
        NSApp.isActive && NSApp.keyWindow?.identifier?.rawValue.contains(KumoWindow.main) == true
    }

    private func post(_ notice: LiveNotices.Notice) {
        let content = UNMutableNotificationContent()
        content.title = LeadName.current
        if let title = notice.threadTitle { content.subtitle = title }
        content.body = notice.text
        content.sound = .default
        content.categoryIdentifier = notice.draft == nil ? Self.replyCategory : Self.draftCategory
        var info: [String: String] = [:]
        if let thread = notice.thread { info["thread"] = thread.rawValue }
        if let draft = notice.draft { info["draft"] = draft.rawValue }
        content.userInfo = info
        content.threadIdentifier = notice.thread?.rawValue ?? "main"
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
    }

    // MARK: - Answers from a banner

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let thread = (info["thread"] as? String).map(ThreadID.init(rawValue:))
        let action = response.actionIdentifier
        let typed = (response as? UNTextInputNotificationResponse)?.userText
        let done = Handler(completionHandler)
        Task { @MainActor in
            switch action {
            case Self.reply:
                if let typed, let session = model.session {
                    await session.sendFromNotification(typed, in: thread)
                }
            case Self.later:
                break
            default:
                // A tap, or Open the draft: the window, at the conversation it came from, where
                // the draft waits as its card.
                model.reflecting = nil
                model.pane = thread.map(Pane.thread) ?? .chat
                model.showMainWindow?()
            }
            done.call(())
        }
    }

    /// A completion handler, carried to the main actor and called there, once.
    private nonisolated struct Handler<Value>: @unchecked Sendable {
        let call: (Value) -> Void
        init(_ call: @escaping (Value) -> Void) { self.call = call }
    }
}
