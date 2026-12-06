import AppIntents

struct AriShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        // Not "Tell Ari": Siri takes that as a text to the contact named Ari. The titles are fixed
        // when the app is built, so they name Ito, never the lead, whom you can rename.
        AppShortcut(
            intent: AskAriIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Note for \(.applicationName)",
            ],
            shortTitle: "Ask Ito", systemImageName: "bubble.left")
    }
}
