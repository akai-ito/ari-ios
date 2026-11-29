import AriKit
import ServiceManagement
import SwiftUI

/// Settings, one page, holding only the Mac's own: how Reflect looks, the quick window's shortcut,
/// how you send, Kumo in the menu bar, notifications and opening at login, and the box's status.
/// Dreaming, full access, capabilities and backup are set on the phone, so they aren't here.
struct MacSettings: View {
    let model: KumoModel

    static let menuBarKey = "menuBar"
    static let sendsWithReturnKey = "sendsWithReturn"
    static let reflectFullScreenKey = "reflectFullScreen"
    static let reflectAppearanceKey = "reflectAppearance"
    static let notifyKey = "notify"
    static let quickShortcutKey = "quickShortcut"

    @AppStorage(menuBarKey) private var menuBar = true
    @AppStorage(sendsWithReturnKey) private var sendsWithReturn = false
    @AppStorage(reflectFullScreenKey) private var reflectFullScreen = true
    @AppStorage(reflectAppearanceKey) private var appearance = ReflectAppearance.dark
    @AppStorage(notifyKey) private var notify = Notify.whenAway
    @AppStorage(quickShortcutKey) private var shortcut = QuickShortcut.optionSpace
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?
    @State private var disconnecting = false

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    HStack(spacing: 12) {
                        ForEach(ReflectAppearance.allCases, id: \.self) { look in
                            Swatch(look: look, chosen: appearance == look) { appearance = look }
                        }
                    }
                } label: {
                    Text("Reflect's page")
                    Text("The rest of \(LeadName.current) keeps its gentle dark.")
                }
            }
            Section {
                Picker(selection: $shortcut) {
                    ForEach(QuickShortcut.allCases, id: \.self) { Text($0.label).tag($0) }
                } label: {
                    Text("Quick window")
                    Text(
                        KumoDelegate.shared?.quickShortcutTaken == true
                            ? "Another app has this shortcut: choose the other one."
                            : "Ask from any app; the answer lands in your main chat.")
                }
                Picker(selection: $sendsWithReturn) {
                    Text("⌘ Return").tag(false)
                    Text("Return").tag(true)
                } label: {
                    Text("Send with")
                    Text(
                        sendsWithReturn
                            ? "⇧Return makes a new line."
                            : "Return makes a new line, so long messages stay comfortable.")
                }
                Toggle(isOn: $reflectFullScreen) {
                    Text("Reflect full screen")
                    Text("⇧⌘R opens a quiet page for writing at length.")
                }
            }
            Section {
                Toggle(isOn: $menuBar) {
                    Text("\(LeadName.current) in the menu bar")
                    Text("The Desk at a glance: what needs you, last night, today.")
                }
                Picker(selection: $notify) {
                    Text("When \(LeadName.current) isn't in front").tag(Notify.whenAway)
                    Text("Always").tag(Notify.always)
                    Text("Never").tag(Notify.never)
                } label: {
                    Text("Notify me")
                    Text("Every message from \(LeadName.current), unless you're in its window.")
                }
                Toggle(isOn: loginBinding) {
                    Text("Open at login")
                    if let loginProblem { Text(loginProblem) }
                }
            }
            Section {
                LabeledContent {
                    HStack(spacing: 6) {
                        Circle().fill(statusColour).frame(width: 7, height: 7)
                        Text(status).foregroundStyle(.ariSecondary)
                    }
                } label: {
                    Text("Your box")
                    Text("Dreaming, full access and capabilities are set on your phone.")
                }
                if model.session != nil {
                    Button("Disconnect…", role: .destructive) { disconnecting = true }
                        .confirmationDialog(
                            "Disconnect from your box?", isPresented: $disconnecting
                        ) {
                            Button("Disconnect", role: .destructive) { model.connectAgain() }
                        } message: {
                            Text(
                                "The Mac forgets its token and what it kept to read offline. Your box and your phone keep everything."
                            )
                        }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.ariBackground)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: shortcut) { KumoDelegate.shared?.registerQuickShortcut() }
        .task { model.refreshServer() }
    }

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { opensAtLogin },
            set: { on in
                do {
                    if on {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                    loginProblem = nil
                } catch {
                    loginProblem = "macOS didn't allow it: \(error.localizedDescription)"
                }
                opensAtLogin = SMAppService.mainApp.status == .enabled
            })
    }

    private var status: String {
        guard let session = model.session else { return "Not connected" }
        let version = model.server.map { "Ito \($0.version)" }
        switch session.link {
        case .live: return ["Connected", version].compactMap(\.self).joined(separator: " · ")
        case .offline: return "Offline"
        case .connecting, .reconnecting: return "Connecting…"
        case .paused: return "Paused"
        }
    }

    private var statusColour: Color {
        model.session?.link == .live ? .green.opacity(0.8) : .ariTertiary
    }

    /// Whether a message from Kumo shows as a banner now.
    static func notifies(lookingAt kumo: Bool) -> Bool {
        let notify =
            UserDefaults.standard.string(forKey: notifyKey).flatMap(Notify.init) ?? .whenAway
        switch notify {
        case .always: return true
        case .never: return false
        case .whenAway: return !kumo
        }
    }

    enum Notify: String {
        case whenAway, always, never
    }
}

/// The quick window's shortcut: ⌥Space, or ⌃⌥Space where a launcher already has ⌥Space.
enum QuickShortcut: String, CaseIterable {
    case optionSpace, controlOptionSpace

    var label: String {
        switch self {
        case .optionSpace: "⌥ Space"
        case .controlOptionSpace: "⌃⌥ Space"
        }
    }

    var combination: HotKey.Combination {
        switch self {
        case .optionSpace: .optionSpace
        case .controlOptionSpace: .controlOptionSpace
        }
    }

    static var current: QuickShortcut {
        UserDefaults.standard.string(forKey: MacSettings.quickShortcutKey).flatMap(Self.init)
            ?? .optionSpace
    }
}

/// A choice of look for Reflect's page, drawn as a small page.
private struct Swatch: View {
    let look: ReflectAppearance
    let chosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 5) {
                ZStack {
                    switch look {
                    case .dark: page(ReflectInk(light: false))
                    case .light: page(ReflectInk(light: true))
                    case .system:
                        HStack(spacing: 0) {
                            ReflectInk(light: false).paper
                            ReflectInk(light: true).paper
                        }
                    }
                }
                .frame(width: 64, height: 42)
                .clipShape(.rect(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(chosen ? Color.ariText : .ariLine, lineWidth: chosen ? 2 : 1))
                Text(title).font(.caption).foregroundStyle(chosen ? .ariText : .ariSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var title: String {
        switch look {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "Match the Mac"
        }
    }

    private func page(_ ink: ReflectInk) -> some View {
        ZStack {
            ink.paper
            Circle().fill(ink.secondary).frame(width: 12, height: 12).offset(x: -10, y: -4)
            Capsule().fill(ink.tertiary).frame(width: 26, height: 3).offset(x: 6, y: 8)
        }
    }
}
