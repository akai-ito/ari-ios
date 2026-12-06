import AppIntents
import AriKit
import UIKit
import UserNotifications

/// Notifications: registers this phone with the server, shows what arrives while Ito is closed,
/// answers an ask from the notification itself, and opens the thread a notification is about.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor let model = AppModel()

    /// The category of a notification that asks you something: Reply answers it from there.
    static let askCategory = "ask"
    static let reply = "reply"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Siri's and Shortcuts' intents send through the same model.
        let model = model
        AppDependencyManager.shared.add(dependency: model)
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let reply = UNTextInputNotificationAction(
            identifier: Self.reply, title: "Reply", options: [],
            textInputButtonTitle: "Send", textInputPlaceholder: "Your answer")
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.askCategory, actions: [reply], intentIdentifiers: [])
        ])
        Task { @MainActor in
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .authorized {
                application.registerForRemoteNotifications()
            }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            model.notificationProblem = nil
            model.register(pushToken: token)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: any Error
    ) {
        let words = error.localizedDescription
        Task { @MainActor in model.notificationProblem = words }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Looking at Ito already shows it, live; anything else still notifies.
        await MainActor.run { model.isLooking } ? [.list] : [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let ito = info["ito"] as? [String: Any] ?? [:]
        let thread = ito["thread"] as? String
        let kind = ito["kind"] as? String
        let typed = (response as? UNTextInputNotificationResponse)?.userText
        await MainActor.run {
            if let typed, !typed.trimmingCharacters(in: .whitespaces).isEmpty {
                model.answerFromNotification(typed, in: thread ?? "main")
            } else if kind == "takeover", let hands = model.session?.hands {
                // Kumo needs your hand on a page: straight into it, over its thread.
                model.opening = thread ?? "main"
                Task { await hands.takeOver() }
            } else {
                model.opening = thread ?? "main"
            }
        }
    }
}
