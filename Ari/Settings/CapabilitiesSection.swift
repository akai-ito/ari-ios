import AriKit
import SwiftUI

/// What Kumo can reach: iCloud, Gmail and Outlook mail, the browser. One with a setup asks for its
/// fields; Outlook signs in with Microsoft: you enter a code on Microsoft's page.
struct CapabilitiesSection: View {
    @Environment(Store.self) private var store
    @State private var open: Wire.Capability?

    var body: some View {
        Section("Capabilities") {
            ForEach(store.capabilities.values.sorted { $0.title < $1.title }, id: \.id) {
                capability in
                Button {
                    open = capability
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(capability.title).foregroundStyle(.ariText)
                            Text(capability.detail ?? capability.summary)
                                .font(.caption)
                                .foregroundStyle(.ariTertiary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Text(Self.state(capability.state))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(capability.state == .on ? .ariText : .ariSecondary)
                    }
                }
            }
        }
        .sheet(item: $open) { capability in
            CapabilitySheet(id: capability.id)
                .presentationDetents([.medium, .large])
        }
    }

    static func state(_ state: Wire.CapabilityState) -> String {
        switch state {
        case .on: "On"
        case .connecting: "Connecting"
        case .needsYou: "Needs you"
        default: "Off"
        }
    }
}

extension Wire.Capability: Identifiable {}

/// One capability: set it up, sign in, or turn it off.
struct CapabilitySheet: View {
    let id: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var values: [String: String] = [:]
    @State private var signIn: Wire.SignIn?
    @State private var sending = DeskSending()

    var body: some View {
        NavigationStack {
            if let capability = store.capabilities[id] {
                Form {
                    Section { Text(capability.summary).foregroundStyle(.ariSecondary) }
                    if capability.state == .on {
                        Section {
                            Button("Turn off", role: .destructive) {
                                let ito = sync.ito
                                Task {
                                    await sending.send("off") {
                                        _ = try await ito.turnOffCapability(capability: id)
                                    }
                                }
                            }
                        }
                    } else if let signIn, capability.state == .connecting {
                        Section {
                            Text(signIn.code)
                                .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity)
                            Button("Copy the code and open Microsoft") {
                                Pasteboard.copy(signIn.code)
                                if let url = URL(string: signIn.url) { openURL(url) }
                            }
                        } footer: {
                            Text(
                                "Enter the code there, before \(signIn.expiresAt.formatted(date: .omitted, time: .shortened)). Ito turns Outlook on by itself once you have."
                            )
                        }
                    } else {
                        Section {
                            ForEach(capability.fields, id: \.key) { field in
                                if field.secret {
                                    SecureField(
                                        field.label, text: binding(field.key),
                                        prompt: field.placeholder.map { Text($0) })
                                } else {
                                    TextField(
                                        field.label, text: binding(field.key),
                                        prompt: field.placeholder.map { Text($0) }
                                    )
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                }
                            }
                        }
                        Section {
                            Button(capability.signsIn ? "Sign in" : "Turn on") {
                                connect(capability)
                            }
                            .disabled(sending.isSending || missing(capability))
                        }
                    }
                    if let problem = sending.problem {
                        Text(problem).foregroundStyle(.ariSecondary)
                    }
                }
                .navigationTitle(capability.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        }
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { values[key] ?? "" }, set: { values[key] = $0 })
    }

    private func missing(_ capability: Wire.Capability) -> Bool {
        capability.fields.contains {
            !$0.optional && (values[$0.key] ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    private func connect(_ capability: Wire.Capability) {
        let ito = sync.ito
        let setup = Wire.Setup(values: values)
        let id = id
        Task {
            await sending.send("connect", failure: "Couldn't connect") {
                if capability.signsIn {
                    signIn = try await ito.connectCapability(setup, capability: id)
                } else {
                    _ = try await ito.setUpCapability(setup, capability: id)
                }
            }
        }
    }
}

/// Memory's backup to your private ito-thread on GitHub, through Ito Memory, Ito's GitHub app:
/// approve a code, install the app on just that repository, and memory goes there after each change.
struct BackupSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.openURL) private var openURL
    @State private var sending = DeskSending()

    var body: some View {
        Section {
            if let backup = store.backup {
                switch backup.state {
                case .connecting:
                    if let code = backup.code {
                        Text(code)
                            .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity)
                        Button("Copy the code and open GitHub") {
                            Pasteboard.copy(code)
                            if let url = backup.url.flatMap(URL.init(string:)) { openURL(url) }
                        }
                    }
                case .installing:
                    Text(
                        "GitHub is connected. Install Ito Memory on \(backup.repository ?? "your ito-thread"), and only that repository."
                    )
                    .foregroundStyle(.ariSecondary)
                    if let link = backup.newRepositoryUrl.flatMap(URL.init(string:)) {
                        Button("Make a private ito-thread first") { openURL(link) }
                    }
                    if let link = backup.installUrl.flatMap(URL.init(string:)) {
                        Button("Install Ito Memory") { openURL(link) }
                    }
                case .on:
                    if let repository = backup.repository {
                        LabeledContent("Backs up to", value: repository)
                    } else if let remote = backup.remote {
                        LabeledContent("Backs up to", value: remote)
                    }
                    if let pushed = backup.pushedAt {
                        LabeledContent(
                            "Last backed up",
                            value: pushed.formatted(.relative(presentation: .named)))
                    }
                case .stopped:
                    Text(backup.problem ?? "Memory isn't backed up.").foregroundStyle(.ariSecondary)
                    connect("Connect GitHub again")
                default:
                    if let problem = backup.problem { Text(problem).foregroundStyle(.ariSecondary) }
                    connect("Back up to GitHub")
                }
                if backup.state != .off, backup.remote == nil {
                    Button("Stop backing up", role: .destructive) {
                        let ito = sync.ito
                        Task {
                            await sending.send("stop") {
                                sync.store.take(backup: try await ito.stopBackup())
                            }
                        }
                    }
                }
            }
            if let problem = sending.problem {
                Text(problem).font(.caption).foregroundStyle(.ariSecondary)
            }
        } header: {
            Text("Memory's backup")
        } footer: {
            Text("Memory goes to your own private repository. The token stays on your server.")
        }
        .task(id: store.backup?.state) {
            // Coming back from GitHub's page, reading again looks there at once.
            if store.backup?.state == .installing {
                await sync.refresh { ito async throws(ItoProblem) in _ = try await ito.readBackup()
                }
            }
        }
    }

    private func connect(_ title: String) -> some View {
        Button(title) {
            let ito = sync.ito
            Task {
                await sending.send("connect", failure: "Couldn't start") {
                    sync.store.take(backup: try await ito.backUpMemory())
                }
            }
        }
        .disabled(sending.isSending)
    }
}
