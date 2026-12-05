import AriKit
import LocalAuthentication
import SwiftUI

/// Settings, from the corner of Chat: what's wrong, Kumo, notifications, what Kumo may do on its
/// own, its capabilities, memory's backup, and the server Ito is connected to.
struct SettingsView: View {
    let model: AppModel

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if !store.issues.isEmpty {
                    Section("What's wrong") {
                        ForEach(store.issues.values.sorted { $0.since > $1.since }, id: \.id) {
                            issue in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(issue.title).font(.subheadline.weight(.semibold))
                                Text(issue.fix).font(.caption).foregroundStyle(.ariSecondary)
                            }
                        }
                    }
                }
                KumoSection()
                Section {
                    NavigationLink("Places") { PlacesPage(model: model) }
                }
                NotificationsSection()
                OnItsOwnSection()
                CapabilitiesSection()
                BackupSection()
                Section {
                    Button("Run getting started again") {
                        let ito = sync.ito
                        Task { _ = try? await ito.replayOnboarding() }
                        dismiss()
                    }
                } footer: {
                    Text("Kumo asks what's changed and checks what it believes. Nothing is reset.")
                }
                Section("App icon") { AppIconChooser() }
                Section {
                    LabeledContent("Server", value: sync.ito.address.shown)
                    LabeledContent("This phone's token", value: sync.ito.token?.lastFour ?? "None")
                    Button("Disconnect", role: .destructive) {
                        dismiss()
                        model.disconnect()
                    }
                } footer: {
                    Text(
                        "Disconnecting forgets this server's token and the copy kept on this phone."
                    )
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.ariBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task {
                await sync.refresh { ito async throws(ItoProblem) in
                    _ = try await ito.listCapabilities()
                }
            }
        }
    }
}

/// Saves a change to the settings, at once, and answers with what the server kept.
@MainActor
func saveSettings(_ sync: Sync, _ change: (inout Wire.Settings) -> Void) {
    guard var settings = sync.store.settings else { return }
    change(&settings)
    let changed = settings
    let ito = sync.ito
    Task {
        if let kept = try? await ito.putSettings(changed) {
            sync.store.take(Wire.SettingsRead(settings: kept, cursor: sync.store.cursor))
        }
    }
}

/// Kumo: its name, the model it thinks with and how hard, when it dreams, and compaction.
private struct KumoSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var models: [Wire.ModelOption] = []
    @State private var name = ""

    var body: some View {
        if let settings = store.settings {
            Section("Kumo") {
                TextField("Name", text: $name)
                    .onAppear { name = settings.leadName }
                    .onSubmit {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty { saveSettings(sync) { $0.leadName = trimmed } }
                    }
                Picker(
                    "Model",
                    selection: Binding(
                        get: { settings.model ?? "" },
                        set: { picked in
                            saveSettings(sync) { $0.model = picked.isEmpty ? nil : picked }
                        }
                    )
                ) {
                    Text("Codex's default").tag("")
                    ForEach(models, id: \.id) { option in Text(option.name).tag(option.id) }
                }
                if let chosen = models.first(where: { $0.id == settings.model }) ?? models.first {
                    Picker(
                        "Thinks",
                        selection: Binding(
                            get: { settings.effort ?? chosen.defaultEffort },
                            set: { effort in saveSettings(sync) { $0.effort = effort } }
                        )
                    ) {
                        ForEach(chosen.efforts, id: \.self) { effort in
                            Text(effort.rawValue.capitalized).tag(effort)
                        }
                    }
                }
                DatePicker(
                    "Dreams at",
                    selection: Binding(
                        get: { Self.time(settings.dreamAt) },
                        set: { picked in saveSettings(sync) { $0.dreamAt = Self.clock(picked) } }
                    ), displayedComponents: .hourAndMinute)
                Toggle(
                    "Compacts long chats",
                    isOn: Binding(
                        get: { settings.compaction.allowed },
                        set: { on in saveSettings(sync) { $0.compaction.allowed = on } }
                    ))
            }
            .task {
                if let read = try? await sync.ito.listModels() { models = read.models }
            }
        }
    }

    static func time(_ clock: String) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(
            bySettingHour: parts.first ?? 4, minute: parts.dropFirst().first ?? 0, second: 0,
            of: .now)
            ?? .now
    }

    static func clock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 4, parts.minute ?? 0)
    }
}

/// How each kind of thing reaches you: not at all, as a notification, or breaking through Focus.
private struct NotificationsSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        if let levels = store.settings?.notifications {
            Section {
                level("Messages from Kumo", levels.messages) { $0.notifications.messages = $1 }
                level("Mail Kumo sent", levels.mailSent) { $0.notifications.mailSent = $1 }
                level("Kumo's questions", levels.asks) { $0.notifications.asks = $1 }
                level("Last night's dream", levels.dream) { $0.notifications.dream = $1 }
                level("Something's wrong", levels.issues) { $0.notifications.issues = $1 }
            } header: {
                Text("Notifications")
            } footer: {
                Text("Urgent breaks through Focus.")
            }
        }
    }

    private func level(
        _ title: String, _ value: Wire.LevelField,
        _ set: @escaping (inout Wire.Settings, Wire.LevelField) -> Void
    ) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { value }, set: { picked in saveSettings(sync) { set(&$0, picked) } })
        ) {
            Text("Off").tag(Wire.LevelField.off)
            Text("Notify").tag(Wire.LevelField.normal)
            Text("Urgent").tag(Wire.LevelField.urgent)
        }
    }
}

/// What Kumo may do without asking: send low-stakes mail itself, and work outside its sandbox.
/// Both need Face ID to turn on.
private struct OnItsOwnSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var problem: String?

    var body: some View {
        Section {
            if let settings = store.settings {
                Toggle(
                    "Sends low-stakes mail itself",
                    isOn: Binding(
                        get: { settings.autoSend },
                        set: { on in
                            Task {
                                let allowed =
                                    on ? await Self.itsYou("let Kumo send mail for you") : true
                                if allowed { saveSettings(sync) { $0.autoSend = on } }
                            }
                        }
                    ))
            }
            Toggle(
                "Full access to your box",
                isOn: Binding(
                    get: { store.access?.mode == .full },
                    set: { on in
                        Task {
                            let allowed =
                                on ? await Self.itsYou("give Kumo full access to your box") : true
                            guard allowed else { return }
                            let ito = sync.ito
                            if let access = try? await ito.putAccess(
                                Wire.AccessEdit(mode: on ? .full : .sandboxed))
                            {
                                sync.store.take(access: access)
                            }
                        }
                    }
                ))
            if let problem { Text(problem).font(.caption).foregroundStyle(.ariSecondary) }
        } header: {
            Text("On its own")
        } footer: {
            Text(
                "Mail Kumo sends waits two minutes, with Undo. Anything with money, a commitment or feelings stays a draft. With full access Kumo can change anything on your box; it shows on Chat while it's on."
            )
        }
    }

    static func itsYou(_ reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return true
        }
        return
            (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason))
            ?? false
    }
}
