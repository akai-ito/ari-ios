import AriKit
import SwiftUI

@main
struct AriApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private var model: AppModel { delegate.model }
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            app
                .onOpenURL { model.open($0) }
                .preferredColorScheme(.dark)
                .tint(.ariText)
                // On screen, the stream is live; in the background it closes, and the copy is kept.
                // Only the background: Control Centre or a permission prompt make Ito inactive for
                // a moment, and closing the stream for each made it reconnect.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    model.isLooking = phase == .active
                    switch phase {
                    case .active:
                        model.sync?.start()
                        model.cameBack()
                    case .background: model.sync?.pause()
                    default: break
                    }
                }
        }
    }

    /// Ito itself once connected, else connecting.
    @ViewBuilder
    private var app: some View {
        if let sync = model.sync, let session = model.session, model.pairing == nil {
            MainView(session: session, model: model)
                .environment(sync)
                .environment(sync.store)
                .environment(session)
        } else {
            ConnectView(
                address: model.lastAddress, pairing: model.pairing,
                cancel: model.sync == nil ? nil : { model.pairing = nil },
                connected: model.connected
            )
            .id(model.pairing?.code)
        }
    }
}
