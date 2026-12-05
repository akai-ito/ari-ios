import AriKit
import CoreSpotlight
import SwiftUI

/// Ito's three places: the Desk, where Kumo is; Chat, the one conversation with Kumo; and Life, your
/// days, places, people, what's going on and what Kumo made, unless you hid it to show Ito to
/// someone. Settings open from the corner of Chat.
struct MainView: View {
    let session: Session
    let model: AppModel

    @State private var place = Place.desk
    @State private var showsSettings = false
    /// Where Life is: kept here, so a search result can open a page in it.
    @State private var lifePath = NavigationPath()
    /// Your places and days, your people, and the search at the top of Life.
    @State private var places: LifePlaces?
    @State private var people: LifePeople?
    @State private var summaries: LifeSummaries?
    @State private var search = LifeSearch()
    /// What Ari knows, for the Library, In mind and memory steps on the trail.
    @State private var memory: Memory?
    /// What's in motion, for its tab, the pinned line and compact lines in the chat.
    @State private var motions: Motions?
    /// The pages Kumo made, for their cards in the chat and the Made shelf.
    @State private var made: MadePages?
    /// Kumo's dream, for the moon and the sun on the Desk and their page.
    @State private var dreams: Dreams?
    /// Understanding you, for Getting to know you.
    @State private var understanding: UnderstandingYou?
    #if DEBUG
        /// A page or a name's card `ARI_MADE` or `ARI_NAME` opens.
        @State private var debugMade: MadeID?
        @State private var debugName: NameLink?
    #endif
    /// Calls with Ari, registered with iOS.
    @State private var talk: Talk?
    /// Ari's voice on the server, and whether it can talk.
    @State private var voices: Voices?
    /// The calls Siri asked for that have started here.
    @State private var startedCalls = 0
    /// What Ito asks the server as it opens, by what's on screen.
    @State private var refreshes = LaunchRefreshes()
    private let youTab = YouTab.shared
    @Environment(\.scenePhase) private var scenePhase

    enum Place: Hashable { case desk, chat, life }

    var body: some View {
        TabView(selection: $place) {
            Tab("Desk", systemImage: "rectangle.grid.1x2", value: .desk) {
                DeskScreen(session: session, model: model)
            }
            Tab("Chat", systemImage: "bubble.left", value: .chat) {
                chat
                    // The composer sits at the bottom of the conversation, just above the tab bar.
                    .overlay(alignment: .topTrailing) {
                        SettingsButton { showsSettings = true }
                            .padding(.trailing, 16)
                            .padding(.top, 2)
                    }
                    // Kumo out of its sandbox shows here, on the main chat only.
                    .overlay(alignment: .topLeading) {
                        ZStack {
                            if session.access.isFull {
                                FullAccessMarker { showsSettings = true }
                                    .padding(.leading, 16)
                                    .padding(.top, 7)
                                    .transition(.opacity)
                            }
                        }
                        .animation(.easeInOut(duration: 0.3), value: session.access.isFull)
                    }
            }
            if !youTab.isHidden {
                Tab(
                    "Life", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath",
                    value: .life
                ) {
                    LifeView(session: session, memory: memory, path: $lifePath)
                        // Made's documents open in the viewer, as their cards do in a thread.
                        .environment(\.filesActions, FilesActions(session: session))
                }
            }
        }
        .environment(places)
        .environment(people)
        .environment(search)
        .environment(summaries)
        .environment(memory)
        .environment(model.uploads)
        .environment(model.hands)
        .environment(\.hidesYou, youTab.isHidden)
        // Offline, what's on screen is the copy Ari kept: a quiet note says so, and what the server
        // must answer at once waits.
        .environment(\.offline, Offline(session))
        .environment(motions)
        .environment(made)
        .environment(dreams)
        .environment(understanding)
        // A Desk item in the chat is the Desk's own card, as it is now.
        .environment(\.deskItems, DeskItems(session: session))
        .environment(\.askKumo, AskKumo(session: session))
        .environment(\.attachmentBytes, AttachmentBytes(session: session))
        // "What changed" goes back to where in the chat it happened.
        .environment(
            \.openInChat,
            EnvironmentAction(ObjectIdentifier(model)) {
                model.openingPosition = $0
            }
        )
        // A page Kumo made goes back to the thread it was made in.
        .environment(
            \.openThread,
            EnvironmentAction(ObjectIdentifier(model)) {
                model.openingThread = $0
            }
        )
        // The models are made at once and show what they kept on the device, read away from the
        // main thread, while they ask the server, what's on screen first.
        .task {
            makeModels()
            async let kept: Void = restoreKept()
            await refreshes.start(showing: place)
            await kept
        }
        .onChange(of: place) { _, place in
            Task { await refreshes.show(place) }
        }
        #if DEBUG
            // `ARI_MADE` and `ARI_NAME` open once the pages Kumo made are in.
            .task {
                while made == nil || made?.load == .loading {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                debugMade = DebugScript.made
                debugName = DebugScript.name
            }
            .fullScreenCover(item: $debugMade) {
                MadePageView(id: $0).environment(made)
                .environment(\.attachmentBytes, AttachmentBytes(session: session))
                .environment(
                    \.openInChat,
                    EnvironmentAction(ObjectIdentifier(model)) {
                        model.openingPosition = $0
                    }
                )
                .environment(
                    \.openThread,
                    EnvironmentAction(ObjectIdentifier(model)) {
                        model.openingThread = $0
                    })
            }
            .sheet(item: $debugName) { name in
                NameCardContent(name: name).padding(20).presentationDetents([.medium])
                .presentationBackground(Color.ariSurface)
                .environment(made).environment(motions).environment(memory)
            }
        #endif
        // Initial too: a notification tapped as Ari launches can set these before this view is up.
        .onChange(of: model.openingPosition, initial: true) { _, position in
            if position != nil { place = .chat }
        }
        // A search result opens its page in Life; with Life hidden, the Desk.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let page = Spotlight.page(from: activity), !youTab.isHidden else {
                place = .desk
                return
            }
            place = .life
            lifePath = NavigationPath([LifeRoute.page(page)])
        }
        // Hidden, Life leaves the screen and the device's search; shown again, it's all back.
        .onChange(of: youTab.isHidden) { _, hidden in
            if hidden {
                if place == .life { place = .desk }
                lifePath = NavigationPath()
            }
            Task { await indexMemory() }
        }
        .environment(talk)
        .environment(voices)
        // "Hey Siri, talk to Ari", including when it opened Ari.
        .onChange(of: TalkRequests.shared.count, initial: true) { _, count in
            guard count > startedCalls else { return }
            startedCalls = count
            makeTalk()
            place = .chat
            Task {
                // Opened by Siri: know whether the server can talk before starting.
                if voices?.state == nil { await voices?.refresh() }
                talk?.start()
            }
        }
        // The server's voice changed: Talk follows, and a call ends if it can't go on.
        .onChange(of: session.voiceStatus) { _, status in
            guard let status, let voices else { return }
            voices.apply(status)
            if talk?.call != nil, !voices.canTalk {
                talk?.end(
                    because: voices.reason ?? "\(LeadName.current)'s voice stopped on your server.")
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                // During onboarding, onboarding shows the call over itself.
                get: { (talk?.showsCall ?? false) && !onboarding }, set: { talk?.showsCall = $0 })
        ) {
            if let talk, let call = talk.call {
                CallView(talk: talk, call: call, session: session)
            }
        }
        // Getting started, until Kumo has caught up and you've opened the Desk.
        .fullScreenCover(
            isPresented: Binding(
                get: { onboarding }, set: { _ in })
        ) {
            OnboardingHost(session: session, app: model)
                .environment(talk)
                .environment(voices)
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
        // A tab bar on the iPhone; a sidebar once there's an iPad layout.
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $showsSettings) {
            // A sheet takes the environment from where it's attached, outside the one above.
            SettingsView(model: model, session: session).environment(voices).environment(dreams)
        }
        // Notifications show as banners, except while you're reading the chat.
        .onChange(of: scenePhase == .active && place == .chat, initial: true) { _, looking in
            model.setLooking(looking)
        }
        .onChange(of: session.link) { _, link in
            guard link == .live,
                refreshes.voicesAgainOnLive(knowsVoice: voices?.state != nil)
            else { return }
            // The voice may have changed while the stream was down.
            Task { await voices?.refresh() }
        }
        // A tapped notification opens the chat, at its message or in its thread.
        .onChange(of: model.opening != nil || model.openingThread != nil, initial: true) {
            _, opens in
            if opens { place = .chat }
        }
        // Kumo needs your hand: straight into the takeover, in a window above everything.
        .onChange(of: model.openingTakeover, initial: true) { _, opens in
            guard opens, let hands = model.hands else { return }
            model.openingTakeover = false
            Task { await hands.takeOver() }
        }
        .onChange(of: model.hands?.showsTakeover ?? false, initial: true) {
            guard let hands = model.hands else { return }
            TakeoverWindow.shared.follow(hands, session: session)
        }
        #if DEBUG
            .task {
                place =
                    [
                        "chat": .chat, "motion": .life, "library": .life, "you": .life,
                        "life": .life,
                    ][
                        DebugScript.place ?? ""] ?? place
                if youTab.isHidden, place == .life { place = .desk }
                showsSettings = DebugScript.opensSettings
            }
        #endif
    }
}

extension MainView {
    /// The chat, opening at a notification's message, its thread, or a place a thing in motion
    /// points back to.
    fileprivate var chat: some View {
        ConversationView(
            session: session, connectAgain: model.connectAgain,
            opening: Binding(get: { model.opening }, set: { model.opening = $0 }),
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
            openingThread: Binding(get: { model.openingThread }, set: { model.openingThread = $0 })
        )
    }
}

extension MainView {
    /// Every model the places read, made once there's a server, with what asking for each does.
    fileprivate func makeModels() {
        guard let client = model.client() else { return }
        if motions == nil {
            let made = Motions(client: client)
            session.motions = made
            motions = made
        }
        if dreams == nil {
            let dream = Dreams(client: client)
            session.dreams = dream
            dreams = dream
            let questions = UnderstandingYou(client: client)
            session.understanding = questions
            understanding = questions
        }
        if made == nil {
            let pages = MadePages(client: client)
            session.made = pages
            made = pages
        }
        if places == nil {
            places = LifePlaces(client: client)
            people = LifePeople(client: client)
            summaries = LifeSummaries(client: client)
            search.source = ServerSearch(client: client)
        }
        if memory == nil { memory = Memory(client: client) }
        refreshes.follow(session)
        makeTalk()
        #if DEBUG
            LifeSearch.shared = search
        #endif
        refreshes.prepare(.dreams) { await dreams?.refresh() }
        refreshes.prepare(.motions) { await motions?.refresh() }
        refreshes.prepare(.made) { await made?.refresh() }
        refreshes.prepare(.voices) {
            await voices?.refresh()
            #if DEBUG
                if DebugScript.talks { talk?.start() }
            #endif
        }
        // Every page in the device's search, from the start, not only once the Library opens.
        refreshes.prepare(.memory) {
            guard let memory else { return }
            await memory.refresh()
            await indexMemory()
        }
        // The year's places, so the phone can guess the names of those that matter in the
        // background, before Life is ever opened.
        refreshes.prepare(.places) {
            guard let places, !youTab.isHidden else { return }
            await places.refresh(LifeCalendar.range(.year, around: LifeCalendar.day(.now)))
            PlaceGuesser.shared.guess(places)
        }
    }

    /// What each model kept on the device, all at once, each read away from the main thread.
    fileprivate func restoreKept() async {
        async let motions: Void? = motions?.restore()
        async let made: Void? = made?.restore()
        async let memory: Void? = memory?.restore()
        async let people: Void? = people?.restore()
        async let summaries: Void? = summaries?.restore()
        _ = await (motions, made, memory, people, summaries)
    }

    /// Whether getting started is still going: Kumo catching up, or the reveal not yet seen.
    fileprivate var onboarding: Bool { session.onboarding.map { $0.state != .done } ?? false }

    /// Every page in the device's search, or none while You is hidden.
    fileprivate func indexMemory() async {
        if youTab.isHidden {
            await Spotlight.clear()
        } else if let memory {
            await Spotlight.index(memory)
        }
    }

    /// Ari's voice and calls, made once there's a server to talk to.
    fileprivate func makeTalk() {
        if voices == nil, let client = model.client() { voices = Voices(client: client) }
        if talk == nil, let voices { talk = Talk(session: session, voices: voices) }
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
