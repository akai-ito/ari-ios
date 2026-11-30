import AriKit
import SwiftUI

/// The main window: the sidebar (Kumo's main chat pinned, side threads by day, Life at the foot),
/// and whatever it opens. Reflect takes the whole window while it's open.
struct MainWindow: View {
    let model: KumoModel
    let session: Session

    @State private var columns = NavigationSplitViewVisibility.all
    /// Reflect made the window full screen, so leaving it gives the screen back.
    @State private var filledScreen = false
    @AppStorage(MacSettings.sendsWithReturnKey) private var sendsWithReturn = false
    @AppStorage(MacSettings.reflectFullScreenKey) private var reflectFullScreen = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let reflecting = model.reflecting {
                ReflectPage(session: session, place: reflecting) { shown in
                    model.reflecting = nil
                    if let shown { model.pane = .thread(shown) }
                }
                .transition(.opacity)
            } else {
                NavigationSplitView(columnVisibility: $columns) {
                    Sidebar(model: model, session: session)
                        .navigationSplitViewColumnWidth(min: 230, ideal: 272, max: 360)
                } detail: {
                    detail
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.reflecting)
        .background(.ariBackground)
        .frame(minWidth: 760, minHeight: 520)
        .environment(\.reflect, EnvironmentAction(ObjectIdentifier(model)) { model.reflect() })
        .environment(\.sendsWithReturn, sendsWithReturn)
        // Reflect fills the screen when you'd like it to, and leaves it when you're done, unless
        // the window was full screen already.
        .onChange(of: model.reflecting != nil) { _, reflecting in
            guard let window = NSApp.keyWindow else { return }
            let full = window.styleMask.contains(.fullScreen)
            if reflecting, reflectFullScreen, !full {
                filledScreen = true
                window.toggleFullScreen(nil)
            } else if !reflecting, filledScreen {
                filledScreen = false
                if full { window.toggleFullScreen(nil) }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                session.start()
                model.refreshServer()
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.pane {
        case .chat:
            ChatPane(model: model, session: session, place: nil)
        case .thread(let id):
            ChatPane(model: model, session: session, place: id).id(id)
        case .journal:
            JournalPane(session: session)
        case .places:
            PlacesPane(session: session)
        case .people:
            PeoplePane()
        case .made:
            MadePane(model: model)
        }
    }
}

/// The main chat or a side thread, drawn by the phone's own conversation, with the window's
/// toolbar: what waits for you, and Reflect.
struct ChatPane: View {
    let model: KumoModel
    let session: Session
    let place: ThreadID?

    @State private var showsDesk = false
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ConversationView(
            session: session, connectAgain: model.connectAgain,
            openingPosition: Binding(
                get: { model.openingPosition }, set: { model.openingPosition = $0 }),
            place: place,
            close: { model.pane = .chat },
            showThread: { model.pane = .thread($0) }
        )
        .background(.ariBackground)
        .navigationTitle(title)
        .task {
            guard place == nil, debugPane != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if debugPane == "desk" { showsDesk = true }
            if debugPane == "settings" { openSettings() }
        }
        .toolbar {
            ToolbarSpacer(.flexible)
            ToolbarItemGroup {
                if waiting > 0 {
                    Button {
                        showsDesk = true
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(.ariBone).frame(width: 6, height: 6)
                            Text("\(waiting) for you")
                        }
                    }
                    .help("What waits for you, on the Desk")
                    .popover(isPresented: $showsDesk, arrowEdge: .bottom) {
                        DeskMenu(model: model).kumoEnvironment(model)
                    }
                }
                Button {
                    if let place {
                        // A thread as a page: Reflect is how a thread reads at length.
                        model.reflecting = session.resolved(place)
                    } else {
                        model.reflect()
                    }
                } label: {
                    Label("Reflect", systemImage: "pencil.line")
                        .labelStyle(.titleAndIcon)
                }
                .help(place == nil ? "Start a reflection (⇧⌘R)" : "Read this thread as a page")
            }
        }
    }

    private var waiting: Int { session.desk?.waiting.count ?? 0 }

    /// `ARI_PANE=desk` opens what waits for you, `settings` opens Settings.
    private var debugPane: String? {
        #if DEBUG
            ProcessInfo.processInfo.environment["ARI_PANE"]
        #else
            nil
        #endif
    }

    private var title: String {
        guard let place else { return LeadName.current }
        return session.conversation(in: place).thread?.shownTitle
            ?? session.conversation.threads[session.resolved(place) ?? place]?.shownTitle
            ?? "New thread"
    }
}
