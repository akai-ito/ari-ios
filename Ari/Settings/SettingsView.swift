import AriKit
import SwiftUI

/// Settings: the server Ito is connected to, and leaving it.
struct SettingsView: View {
    let model: AppModel

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    LabeledContent("Address", value: sync.ito.address.description)
                    LabeledContent("Token", value: sync.ito.token?.lastFour ?? "None")
                }
                Section {
                    Button("Disconnect", role: .destructive) {
                        dismiss()
                        model.disconnect()
                    }
                } footer: {
                    Text("Ito forgets this server's token and its offline copy.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
