import AriKit
import CoreSpotlight
import SwiftUI

/// Ito's places: the Desk, where Kumo is; Chat, the one conversation with Kumo; and Life. Settings
/// open from the corner of Chat.
struct MainView: View {
    let session: Session
    let model: AppModel

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var place = Place.desk
    @State private var showsSettings = false

    enum Place: Hashable { case desk, chat, life }

    /// Getting started shows until Kumo has caught up and you've opened the Desk.
    private var onboarding: Bool { store.onboarding.map { $0.state != .done } ?? false }

    var body: some View {
        TabView(selection: $place) {
            Tab("Desk", systemImage: "rectangle.grid.1x2", value: .desk) {
                DeskScreen(session: session, model: model)
            }
            Tab("Chat", systemImage: "bubble.left", value: .chat) {
                ConversationView(
                    session: session, connectAgain: model.connectAgain,
                    openingPosition: Binding(
                        get: { model.openingPosition }, set: { model.openingPosition = $0 }),
                    offersNotifications: model.offersNotifications,
                    answerOffer: { yes in
                        if yes {
                            Task { await model.turnOnNotifications() }
                        } else {
                            model.declineNotifications()
                        }
                    },
                    openingThread: Binding(
                        get: { model.opening.flatMap { $0 == "main" ? nil : $0 } },
                        set: { model.opening = $0 })
                )
                // The composer sits at the bottom of the conversation, above the tab bar.
                .overlay(alignment: .topTrailing) {
                    SettingsButton { showsSettings = true }
                        .padding(.trailing, 16)
                        .padding(.top, 2)
                }
                // Kumo out of its sandbox shows here, on the main chat only.
                .overlay(alignment: .topLeading) {
                    ZStack {
                        if store.access?.mode == .full {
                            FullAccessMarker { showsSettings = true }
                                .padding(.leading, 16)
                                .padding(.top, 7)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.3), value: store.access?.mode)
                }
            }
            Tab(
                "Life", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath",
                value: .life
            ) {
                LifeView(
                    session: session, memory: session.memory,
                    opening: Binding(get: { model.openingPage }, set: { model.openingPage = $0 })
                )
                // Made's documents open in the viewer, as their cards do in a thread.
                .filesInChat(place: nil)
            }
        }
        // What the Desk, the chat and Life read, made once with the session.
        .environment(session.dreams)
        .environment(session.understanding)
        .environment(session.memory)
        // Offline, what's on screen is the copy Ari kept: a quiet note says so, and what the
        // server must answer at once waits.
        .environment(\.offline, Offline(session))
        // A Desk item in the chat is the Desk's own card, as it is now.
        .environment(\.deskItems, DeskItems(session: session))
        .environment(\.askKumo, AskKumo(session: session))
        .environment(\.attachmentBytes, AttachmentBytes(sync: sync))
        // Your places, people and days, and the search at the top of Life: Life and the Desk's
        // pages about you read them.
        .environment(session.places)
        .environment(session.people)
        .environment(session.summaries)
        .environment(session.search)
        // "What changed" goes back to where in the chat it happened.
        .environment(
            \.openInChat,
            EnvironmentAction(ObjectIdentifier(model)) { model.openingPosition = $0 }
        )
        // A page Kumo made, or a search result, goes back to the thread it was in.
        .environment(
            \.openThread, EnvironmentAction(ObjectIdentifier(model)) { model.opening = $0 }
        )
        .takeoverWindow(session.hands)
        .onChange(of: store.pages.count, initial: true) { _, _ in Spotlight.update(store.pages) }
        // A page found in Spotlight opens in Life.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let address = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
            else { return }
            place = .life
            model.openingPage = address
        }
        .sheet(isPresented: $showsSettings) {
            // A sheet doesn't see the environment set on the view it's presented from.
            SettingsView(model: model, session: session)
                .environment(session.dreams)
                .environment(\.offline, Offline(session))
        }
        // A notification opens the chat, and the thread it's about over it.
        .onChange(of: model.opening) { _, thread in
            guard let thread else { return }
            place = .chat
            if thread == "main" { model.opening = nil }
        }
        .onChange(of: store.settings?.leadName, initial: true) { _, name in
            LeadName.remember(name)
        }
        .task {
            model.refreshServer()
            await model.refreshNotificationOffer()
        }
        // Getting started, until Kumo has caught up and you've opened the Desk.
        .fullScreenCover(isPresented: Binding(get: { onboarding }, set: { _ in })) {
            OnboardingHost(session: session, app: model)
                .environment(store)
                .environment(sync)
                .environment(session)
        }
        // Places' honest ask, once, after getting started.
        .fullScreenCover(
            isPresented: Binding(
                get: { model.asksPlaces && !onboarding }, set: { if !$0 { model.answeredPlaces() } }
            )
        ) {
            PlacesAsk(places: model.places, close: model.answeredPlaces)
        }
        .task { model.offerPlaces() }
        #if DEBUG
            // ARI_OPEN opens a place at launch, for checking it and for screenshots.
            .task {
                switch ProcessInfo.processInfo.environment["ARI_OPEN"] {
                case "settings": showsSettings = true
                case "chat": place = .chat
                case "life": place = .life
                default: break
                }
            }
        #endif
    }
}

/// The gear in the corner: a small glass circle, quiet until you need it.
struct SettingsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.system(size: 17))
                .foregroundStyle(.ariSecondary)
                .frame(width: 40, height: 40)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // On the button, and interactive: glass on the label took the touch, so the gear did
        // nothing when tapped.
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Settings")
    }
}
