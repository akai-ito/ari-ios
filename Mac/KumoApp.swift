import AppKit
import AriKit
import SwiftUI

/// Kumo on the Mac: one window for the chat, its threads and Life; Reflect, a page for writing at
/// length; a quick window over any app on ⌥Space; the Desk in the menu bar; and Settings.
@main
struct KumoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: KumoDelegate
    @AppStorage(MacSettings.menuBarKey) private var showsMenuBar = true

    private var model: KumoModel { delegate.model }

    var body: some Scene {
        Window("Kumo", id: KumoWindow.main) {
            Group {
                if let session = model.session, model.pairing == nil {
                    MainWindow(model: model, session: session)
                } else {
                    ConnectWindow(model: model)
                }
            }
            .kumoEnvironment(model)
            .modifier(OpensMainWindow(model: model))
            .onOpenURL { model.open($0) }
        }
        .defaultSize(width: 1200, height: 800)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands { KumoCommands(model: model) }

        Settings {
            MacSettings(model: model)
                .kumoEnvironment(model)
        }

        MenuBarExtra(isInserted: $showsMenuBar) {
            DeskMenu(model: model)
                .kumoEnvironment(model)
        } label: {
            MenuBarPebble(model: model)
                .modifier(OpensMainWindow(model: model))
        }
        .menuBarExtraStyle(.window)
    }
}

enum KumoWindow {
    static let main = "main"
}

/// Hands the model a way to bring the main window forward, for the quick window, notifications
/// and the menu bar.
private struct OpensMainWindow: ViewModifier {
    let model: KumoModel
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            guard model.showMainWindow == nil else { return }
            model.showMainWindow = { [openWindow] in
                NSApp.activate()
                openWindow(id: KumoWindow.main)
            }
        }
    }
}

/// What starts with the app and lives as long as it does: the model, the quick window and its
/// shortcut, and notifications.
final class KumoDelegate: NSObject, NSApplicationDelegate {
    /// The one delegate, for views that open the quick window or change its shortcut: SwiftUI
    /// stands its own delegate in front of this one, so `NSApp.delegate` isn't it.
    private(set) static weak var shared: KumoDelegate?

    let model = KumoModel()
    private(set) lazy var quick = QuickPanel(model: model)
    private(set) lazy var notifier = MacNotifier(model: model)
    private var hotKey: HotKey?

    /// Whether another app holds the quick window's shortcut, for Settings to say.
    var quickShortcutTaken: Bool { hotKey?.isRegistered == false }

    override init() {
        super.init()
        Self.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.session?.start()
        notifier.start()
        registerQuickShortcut()
        #if DEBUG
            // `ARI_QUICK` opens the quick window and asks it, as ⌥Space and Return would.
            if let question = ProcessInfo.processInfo.environment["ARI_QUICK"] {
                Task {
                    try? await Task.sleep(for: .seconds(8))
                    quick.show()
                    quick.ask(question)
                }
            }
        #endif
    }

    /// ⌥Space, or whichever shortcut Settings chose, from any app.
    func registerQuickShortcut() {
        hotKey?.unregister()
        hotKey = HotKey(QuickShortcut.current.combination) { [weak self] in self?.quick.toggle() }
    }

    /// Closing the window leaves Kumo in the menu bar, still listening for Kumo's messages.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// The menu bar's commands and their shortcuts.
struct KumoCommands: Commands {
    let model: KumoModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Thread") {
                show(.chat)
                if let session = model.session {
                    model.pane = .thread(session.startThread(replyingTo: nil))
                }
            }
            .keyboardShortcut("n")
            .disabled(model.session == nil)
            Button("Reflect") {
                openWindow(id: KumoWindow.main)
                model.reflect()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(model.session == nil)
        }
        CommandGroup(before: .sidebar) {
            Button("Kumo") { show(.chat) }.keyboardShortcut("1")
            Button("Journal") { show(.journal) }.keyboardShortcut("2")
            Button("Places") { show(.places) }.keyboardShortcut("3")
            Button("People") { show(.people) }.keyboardShortcut("4")
            Button("Made") { show(.made) }.keyboardShortcut("5")
            Divider()
        }
    }

    private func show(_ pane: Pane) {
        openWindow(id: KumoWindow.main)
        model.reflecting = nil
        model.pane = pane
    }
}
