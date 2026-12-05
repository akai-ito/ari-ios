import AriKit
import CoreSpotlight
import SwiftUI

/// Ito's places: the Desk, where Kumo is; Chat, the one conversation with Kumo; and Life. Settings
/// open from the corner of Chat.
struct MainView: View {
    let model: AppModel

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var place = Place.desk
    @State private var showsSettings = false
    @State private var chatPath = NavigationPath()

    enum Place: Hashable { case desk, chat, life }

    var body: some View {
        TabView(selection: $place) {
            Tab("Desk", systemImage: "rectangle.grid.1x2", value: .desk) {
                DeskScreen()
            }
            Tab("Chat", systemImage: "bubble.left", value: .chat) {
                NavigationStack(path: $chatPath) {
                    ChatScreen(thread: "main")
                        .toolbar {
                            ToolbarItem(placement: .principal) { ChatTitle() }
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Settings", systemImage: "gearshape") {
                                    showsSettings = true
                                }
                            }
                            ToolbarItem(placement: .topBarLeading) { ThreadsButton() }
                        }
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationDestination(for: ThreadLink.self) { link in
                            ChatScreen(thread: link.id)
                                .navigationTitle(store.threads[link.id]?.title ?? "Thread")
                                .navigationBarTitleDisplayMode(.inline)
                        }
                }
            }
            Tab(
                "Life", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath",
                value: .life
            ) {
                LifeView(
                    opening: Binding(get: { model.openingPage }, set: { model.openingPage = $0 }))
            }
        }
        .overlay(alignment: .top) { BrowserBanner() }
        .onChange(of: store.pages.count, initial: true) { _, _ in Spotlight.update(store.pages) }
        // A page found in Spotlight opens in Life.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let address = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
            else { return }
            place = .life
            model.openingPage = address
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView(model: model)
        }
        // A notification opens the thread it's about.
        .onChange(of: model.opening) { _, thread in
            guard let thread else { return }
            place = .chat
            chatPath = NavigationPath()
            if thread != "main" { chatPath.append(ThreadLink(id: thread)) }
            model.opening = nil
        }
        // Getting started covers the app until it's done; an older server says nothing of it.
        .fullScreenCover(
            isPresented: Binding(
                get: { store.onboarding.map { $0.state != .done } ?? false },
                set: { _ in }
            )
        ) {
            OnboardingView()
                .environment(store)
                .environment(sync)
        }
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

/// A side thread to open.
struct ThreadLink: Hashable {
    let id: String
}

/// Kumo's name, and whether what's shown is live.
private struct ChatTitle: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        VStack(spacing: 0) {
            Text(store.settings?.leadName ?? "Kumo")
                .font(.headline)
                .foregroundStyle(.ariText)
            switch sync.link {
            case .connecting:
                Text("Connecting…").font(.caption2).foregroundStyle(.ariTertiary)
            case .offline(let why):
                Text(why).font(.caption2).foregroundStyle(.ariTertiary).lineLimit(1)
            case .needsPairing:
                Text("Pair again in Settings").font(.caption2).foregroundStyle(.ariTertiary)
            case .live:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: sync.link)
    }
}

/// The open side threads, newest first.
private struct ThreadsButton: View {
    @Environment(Store.self) private var store

    var body: some View {
        let open = store.threads.values.filter { $0.id != "main" && $0.state == .open }
            .sorted { $0.startedAt > $1.startedAt }
        Menu {
            if open.isEmpty {
                Text("No side threads")
            }
            ForEach(open, id: \.id) { thread in
                NavigationLink(thread.title, value: ThreadLink(id: thread.id))
            }
        } label: {
            Image(systemName: "text.bubble")
        }
        .accessibilityLabel("Side threads")
    }
}
