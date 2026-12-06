import AriKit
import LocalAuthentication
import SwiftUI

/// Settings: the server Ari talks to, notifications, and the icon. Native grouped lists in Ari's
/// slate, with soft white rather than coloured controls.
struct SettingsView: View {
    let model: AppModel
    let session: Session

    @Environment(\.dismiss) private var dismiss
    @State private var confirmingSwitch = false
    @State private var path = Self.startingPath

    private var capabilities: Capabilities? { session.capabilities }
    private var models: Models? { session.models }
    /// Where memory is backed up, and backing it up to GitHub.
    private var backup: Backup? { session.backup }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                Form {
                    ServerProblems(problems: session.problems)
                    server
                    KumoSettings(session: session, model: model)
                    Section {
                        NavigationLink(value: SettingsRoute.places) {
                            LabeledContent("Places", value: PlacesWords.state(model.places))
                        }
                    }
                    .listRowBackground(Color.ariSurface)
                    DreamingSettings()
                        .id(SettingsAnchor.dreaming)
                    FullAccessSettings(session: session)
                    capabilitiesSection
                    GettingStartedAgain(session: session) { dismiss() }
                    MemoryBackupSection(
                        backup: backup,
                        isBackedUp: model.server?.setup.memoryBackup
                            ?? session.store.backup.map { $0.state == .on }
                    )
                    .id(SettingsAnchor.memory)
                    notifications
                        .id(SettingsAnchor.notifications)
                    OnItsOwnSection(session: session)
                    Section("App icon") {
                        AppIconChooser()
                    }
                    .listRowBackground(Color.ariSurface)
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(.ariBackground)
                .task {
                    model.refreshServer()
                    async let capabilitiesLoaded: Void? = capabilities?.refresh()
                    async let modelsLoaded: Void? = models?.refresh()
                    async let backupLoaded: Void? = backup?.refresh()
                    _ = await (capabilitiesLoaded, modelsLoaded, backupLoaded)
                    #if DEBUG
                        if let anchor = DebugScript.settingsAnchor {
                            proxy.scrollTo(anchor, anchor: .top)
                        }
                    #endif
                }
                .navigationTitle("Settings")
                .navigationDestination(for: SettingsRoute.self) { route in
                    switch route {
                    case .capabilities:
                        if let capabilities { CapabilitiesView(capabilities: capabilities) }
                    case .capability(let id, let setup):
                        if let capabilities {
                            CapabilityView(capabilities: capabilities, id: id, opensSetup: setup)
                        }
                    case .model:
                        if let models {
                            ModelPickerView(models: models, chosen: {})
                        }
                    case .memoryBackup:
                        if let backup { MemoryBackupPage(backup: backup) }
                    case .places:
                        PlacesPage(model: model)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .confirmationDialog(
                    "Connect to another server?", isPresented: $confirmingSwitch,
                    titleVisibility: .visible
                ) {
                    Button(
                        "Disconnect from \(model.server?.name ?? "this server")", role: .destructive
                    ) {
                        dismiss()
                        model.connectAgain()
                    }
                } message: {
                    Text("Ito forgets this server's token. Your conversations stay on the server.")
                }
            }
        }
        .tint(.ariText)
    }

    private var server: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.server?.name ?? "Your server")
                        .font(.body.weight(.semibold))
                    Text(session.address)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.ariTertiary)
                        .textSelection(.enabled)
                    // Not answering: which server it's trying, as chat says it, so a wrong one is
                    // plain to see.
                    if let trying = Self.trying(session) {
                        Text(trying)
                            .font(.footnote)
                            .foregroundStyle(.ariSecondary)
                            .padding(.top, 2)
                    }
                }
                Spacer()
                if Self.trying(session) == nil {
                    Text(Self.describe(session.link))
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                }
            }
            .padding(.vertical, 2)
            if let server = model.server {
                LabeledContent("Version", value: server.version)
                LabeledContent("Protocol", value: server.protocol)
            }
            NavigationLink(value: SettingsRoute.model) {
                LabeledContent("Model", value: modelSummary)
            }
            if let account = model.server?.agent.account {
                LabeledContent("Signed in with", value: Self.describe(account))
            }
            Button("Connect to another server…") { confirmingSwitch = true }
        } header: {
            Text("Server")
        } footer: {
            Text("Your token stays in this device's Keychain.")
        }
        .listRowBackground(Color.ariSurface)
    }

    @ViewBuilder
    private var capabilitiesSection: some View {
        if let capabilities {
            Section {
                NavigationLink(value: SettingsRoute.capabilities) {
                    LabeledContent("Capabilities", value: Self.summary(of: capabilities))
                }
            } footer: {
                Text(
                    "What \(LeadName.current) can know about and do. Passwords go to your server, never back to Ito."
                )
            }
            .listRowBackground(Color.ariSurface)
        }
    }

    /// Where Settings opens: at the top, or, in debug builds, wherever `ARI_SETTINGS` says
    /// (`capabilities`, `capability:<id>` or `setup:<id>`).
    private static var startingPath: [SettingsRoute] {
        #if DEBUG
            DebugScript.settingsPath
        #else
            []
        #endif
    }

    /// The model and how hard it thinks, as the picker names them once it has loaded: "GPT-6-Luna ·
    /// Balanced". Until then, what the settings say.
    private var modelSummary: String {
        guard let list = models?.list, let chosen = models?.chosenModel else {
            return session.store.settings?.model ?? "The engine's default"
        }
        let effort = chosen.choices(current: list.chosen.effort).first {
            $0.effort.id == list.chosen.effort
        }
        let word = effort.map { ModelPickerView.word($0.step, effort: $0.effort) }
        return [chosen.title, word].compactMap(\.self).joined(separator: " · ")
    }

    /// "2 on", or the one that needs you.
    private static func summary(of capabilities: Capabilities) -> String {
        if let needy = capabilities.all.first(where: { $0.state == .needsYou }) {
            return "\(needy.title) needs you"
        }
        let on = capabilities.all.filter { $0.state == .on }.count
        return capabilities.all.isEmpty ? "" : "\(on) on"
    }

    @ViewBuilder
    private var notifications: some View {
        Section {
            Toggle(
                "Messages from \(LeadName.current)",
                isOn: Binding(
                    get: { model.notificationsOn },
                    set: { on in
                        if on {
                            Task {
                                // Turned off in iOS Settings before: only iOS can turn it back on.
                                if !(await model.turnOnNotifications()) { openSystemSettings() }
                            }
                        } else {
                            model.turnOffNotifications()
                        }
                    }))
            // The server's own levels, for every device: shown off while this phone's switch is.
            if let levels = session.store.settings?.notifications {
                Group {
                    level("Messages", levels.messages) { $0.notifications.messages = $1 }
                    level("Mail \(LeadName.current) sent", levels.mailSent) {
                        $0.notifications.mailSent = $1
                    }
                    level("\(LeadName.current)'s questions", levels.asks) {
                        $0.notifications.asks = $1
                    }
                    level("Last night's dream", levels.dream) { $0.notifications.dream = $1 }
                    level("Something's wrong", levels.issues) { $0.notifications.issues = $1 }
                }
                .disabled(!model.notificationsOn)
            }
            Button("Notification sounds in iOS Settings…", action: openSystemSettings)
        } header: {
            Text("Notifications")
        } footer: {
            if model.notificationsOn, let problem = model.notificationProblem {
                Text("Notifications couldn't start on this iPhone: \(problem)")
            } else if model.server?.setup.notifications == false {
                Text(
                    "Your server can't send notifications yet. Run ito push setup on it, and "
                        + "they start.")
            } else {
                Text(
                    "Each kind comes as you set it: off, as a notification, or urgent, which breaks "
                        + "through Focus. Otherwise the phone's Focus decides what makes a sound.")
            }
        }
        .listRowBackground(Color.ariSurface)
    }

    /// How one kind of thing reaches you: not at all, as a notification, or through Focus.
    private func level(
        _ title: String, _ value: Wire.LevelField,
        _ set: @escaping (inout Wire.Settings, Wire.LevelField) -> Void
    ) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { value },
                set: { picked in Task { try? await session.saveSettings { set(&$0, picked) } } })
        ) {
            Text("Off").tag(Wire.LevelField.off)
            Text("Notify").tag(Wire.LevelField.normal)
            Text("Urgent").tag(Wire.LevelField.urgent)
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    /// How the agent is signed in, in a few words: "ChatGPT Plus · example.com".
    private static func describe(_ account: Wire.AgentAccount) -> String {
        let kind =
            switch account.kind {
            case "chatgpt":
                ["ChatGPT", account.plan?.capitalized].compactMap(\.self).joined(separator: " ")
            case "api_key": "An API key"
            default: "Another account"
            }
        return [kind, account.emailDomain].compactMap(\.self).joined(separator: " · ")
    }

    /// While the server isn't answering, "Reconnecting to studio.example.ts.net:8443".
    private static func trying(_ session: Session) -> String? {
        switch session.link {
        case .connecting: "Connecting to \(session.address)"
        // Offline, the right side says so.
        case .live, .offline, .needsPairing: nil
        }
    }

    private static func describe(_ link: Sync.Link) -> String {
        switch link {
        case .live: "Connected"
        case .connecting: "Connecting"
        case .offline: "No connection"
        case .needsPairing: "Needs pairing"
        }
    }
}

/// started can open over everything.
private struct GettingStartedAgain: View {
    let session: Session
    let close: () -> Void

    @State private var opening = false
    @State private var problem: String?

    var body: some View {
        Section {
            Button {
                Task { await open() }
            } label: {
                HStack {
                    Text("Go through getting started again")
                    Spacer()
                    if opening { ProgressView() }
                }
            }
            .disabled(opening)
        } footer: {
            Text(
                problem
                    ?? "Nothing is wiped. Connected accounts stay connected, and \(LeadName.current) reads mail again only for an account you add."
            )
        }
        .listRowBackground(Color.ariSurface)
    }

    private func open() async {
        opening = true
        problem = nil
        do throws(ItoProblem) {
            session.store.take(onboarding: try await session.sync.ito.replayOnboarding())
            close()
        } catch {
            problem = "Couldn't open getting started: \(error.title)"
        }
        opening = false
    }
}

/// What's wrong on the server, at the top of Settings until it's fixed: each problem, what it means
/// and how to fix it.
private struct ServerProblems: View {
    let problems: [Wire.Issue]

    var body: some View {
        if !problems.isEmpty {
            Section {
                ForEach(problems) { problem in
                    ProblemDetail(problem: problem).padding(.vertical, 4)
                }
            } header: {
                Text("Needs you")
            } footer: {
                Text("Each goes away by itself once it's fixed.")
            }
            .listRowBackground(Color.ariSurface)
        }
    }
}

/// What Kumo may do without asking: send low-stakes mail itself, after Face ID says it's you.
private struct OnItsOwnSection: View {
    let session: Session

    @State private var problem: String?

    var body: some View {
        if let settings = session.store.settings {
            Section {
                Toggle(
                    "Sends low-stakes mail itself",
                    isOn: Binding(
                        get: { settings.autoSend },
                        set: { on in Task { await change(on) } }))
            } header: {
                Text("On its own")
            } footer: {
                Text(
                    problem
                        ?? "Mail \(LeadName.current) sends waits two minutes, with Undo. Anything with money, a commitment or feelings stays a draft. Turning it on asks for Face ID."
                )
            }
            .listRowBackground(Color.ariSurface)
        }
    }

    private func change(_ on: Bool) async {
        if on, !(await Self.itsYou("let \(LeadName.current) send mail for you")) { return }
        do throws(ItoProblem) {
            try await session.saveSettings { $0.autoSend = on }
            problem = nil
        } catch {
            problem = "Couldn't change it: \(error.title)"
        }
    }

    /// Face ID, or the passcode, says it's you. Cancelling is a quiet no.
    static func itsYou(_ reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            return true
        }
        return
            (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason))
            ?? false
    }
}
