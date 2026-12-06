import AriKit
import SwiftUI

/// Settings › Kumo, under the lead's own name: what it's called, where it thinks you are, and
/// whether it may compact a long chat to keep going.
struct KumoSettings: View {
    let session: Session
    let model: AppModel

    @State private var renaming = false

    private var name: String { session.store.settings?.leadName ?? LeadName.current }

    var body: some View {
        Section {
            Button {
                renaming = true
            } label: {
                LabeledContent("Name", value: name)
                    .foregroundStyle(.ariText)
            }
            .disabled(session.store.settings == nil)
            .sheet(isPresented: $renaming) {
                RenameSheet(
                    title: "\(name)'s name", original: name,
                    footer: "What \(name) answers to, from its next message."
                ) { (newName: String) throws(ItoProblem) in
                    try await session.saveSettings { $0.leadName = newName }
                }
            }
            LabeledContent("Where you are", value: whereabouts)
                .foregroundStyle(.ariText)
            switch model.whereabouts.permission {
            case .notAsked:
                Button("Allow location", action: model.whereabouts.ask)
            case .refused:
                Button("Location in iOS Settings…") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            case .allowed:
                EmptyView()
            }
            if let settings = session.store.settings {
                Toggle(
                    "Compacts long chats",
                    isOn: Binding(
                        get: { settings.compaction.allowed },
                        set: { on in
                            Task { try? await session.saveSettings { $0.compaction.allowed = on } }
                        }))
            }
        } header: {
            Text(name)
        } footer: {
            Text(
                "Your phone tells \(name) its time zone, and its town when you allow location, "
                    + "for the weather on your Desk and so \(name) follows you when you travel. "
                    + "Only Places, when you turn them on, sends more. Compacting lets a long chat "
                    + "go on by summing up its start.")
        }
        .listRowBackground(Color.ariSurface)
    }

    /// What the phone says: "London · Europe/London", or the time zone alone.
    private var whereabouts: String {
        [model.whereabouts.town, TimeZone.current.identifier].compactMap { $0 }
            .joined(separator: " · ")
    }
}

/// A name to change, in a small sheet: Save sends it, and the sheet closes once the box has it.
struct RenameSheet: View {
    let title: String
    let original: String
    var footer: String?
    let save: (String) async throws(ItoProblem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var saving = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    init(
        title: String, original: String, footer: String? = nil,
        save: @escaping (String) async throws(ItoProblem) -> Void
    ) {
        self.title = title
        self.original = original
        self.footer = footer
        self.save = save
        _name = State(initialValue: original)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { !saving && !trimmed.isEmpty && trimmed != original }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($focused)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { if canSave { Task { await commit() } } }
                } footer: {
                    if let problem {
                        Text(problem)
                    } else if let footer {
                        Text(footer)
                    }
                }
                .listRowBackground(Color.ariSurface)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(.ariBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await commit() } }
                        .disabled(!canSave)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
        .tint(.ariText)
    }

    private func commit() async {
        saving = true
        problem = nil
        defer { saving = false }
        do throws(ItoProblem) {
            try await save(trimmed)
            dismiss()
        } catch {
            problem = "Couldn't rename it: \(error.title)"
        }
    }
}
