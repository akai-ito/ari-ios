import AriKit
import SwiftUI

#if DEBUG
    /// For trying Ari against a server without typing, in debug builds only: `ARI_SERVER` and
    /// `ARI_TOKEN` fill in and submit the connect screen, `ARI_SAY` sends a message once the stream
    /// is live, `ARI_STOP_AFTER` taps Stop that many seconds later, `ARI_DRAFT` fills in the
    /// composer (`\n` for a new line), `ARI_OPEN_TRAIL` opens every run and step on the trail,
    /// `ARI_PLACE` opens a tab (`chat` or `life`; `motion` and `library` open Life), `ARI_LIFE` opens a screen of Life (see `LifeStills`), `ARI_MOTION` opens a thing in motion
    /// there (with `ARI_MOTION_TAB` on one of a trip's sections, such as `Map`,
    /// `ARI_MOTION_PLACE` on a place's page,
    /// `ARI_MOTION_PIN` with a map pin's callout up (a stop's id), or `ARI_MOTION_CHANGES` showing what changed), `ARI_SETTINGS` opens Settings (or, with
    /// `capabilities`, `capability:<id>`, `setup:<id>`, `model`, `voice` or `backup`, goes on to that place, or with `memory` scrolls to it),
    /// `ARI_THREADS` opens Threads by day, `ARI_OPEN_THREAD` opens a thread (its id), `ARI_DESK` opens part of the Desk (`needs` for what waits on you, `sky` for the moon or sun's page, with `line`, `done` or `today` opening a line's detail and `lower` at its foot, `plans` and `plan` for the Plans page, `know` for Getting to know you, `question` for a question's answer sheet, `weave` for the dream as it's woven, `day` for your day, `problems`, or `wrong` for That was wrong in Kumo's work), `ARI_STILL` and `ARI_CLOCK` run it on samples at a time of day (see `DeskStills`), `ARI_PAGE` opens a page of memory in the Library (`memory:people/alex`),
    /// `ARI_SHELF` opens a shelf (`people`, `made`, or `journal` and with `ARI_CALENDAR` its calendar), and
    /// `ARI_NOTIFICATION_KEY` (base64) makes the notification key one a test can seal pushes with,
    /// `ARI_ATTACH` attaches files (paths, separated by commas) to the message `ARI_SAY` sends, and
    /// `ARI_OPEN_URL` opens Ari with a link, as the Camera does with a pairing code, and
    /// `ARI_OPEN_ROW` opens the conversation at a row (a message's id, or `call <id>`), `ARI_TALK`
    /// starts a call, `ARI_MADE` opens a page Kumo made (its id; with `ARI_MADE_END` at its foot),
    /// `ARI_NAME` opens a name's card (such as `memory:people/alex`), and `ARI_OFFLINE` takes the
    /// network away that many seconds after launch (`0` for none from the start), to see Ari read
    /// from its copy.
    enum DebugScript {
        static let environment = ProcessInfo.processInfo.environment

        static var connection: (address: String, token: String)? {
            guard let address = environment["ARI_SERVER"], let token = environment["ARI_TOKEN"]
            else {
                return nil
            }
            return (address, token)
        }

        static let opensTrail = environment["ARI_OPEN_TRAIL"] != nil
        static let opensSettings = !(environment["ARI_SETTINGS"] ?? "").isEmpty
        static let opensThreads = environment["ARI_THREADS"] != nil
        static let openThread = environment["ARI_OPEN_THREAD"].map(ThreadID.init(rawValue:))
        #if os(iOS)
            /// `ARI_ONBOARDING` opens getting started, while it's on, at a step: `knowYou` or
            /// `checkIn`.
            static let onboardingStep: OnboardingModel.Step? = {
                switch environment["ARI_ONBOARDING"] {
                case "knowYou": .knowYou
                case "checkIn": .checkIn
                default: nil
                }
            }()
        #endif
        /// `ARI_MOODS` opens Ari on Kumo's moods side by side, without a server.
        static let showsMoods = environment["ARI_MOODS"] != nil
        /// Shows places' first-run ask, whatever was answered before.
        static let asksPlaces = environment["ARI_PLACES_ASK"] != nil
        /// `ARI_DESK`: what the Desk opens once it's up.
        static let desk = environment["ARI_DESK"]
        /// `ARI_GUESS` shows the day's first guess open (`open`), or with what it really was
        /// (`correct`).
        static let guess = environment["ARI_GUESS"]
        static let page = environment["ARI_PAGE"].map(PageAddress.init(rawValue:))
        static let shelf = environment["ARI_SHELF"]
        static let showsCalendar = environment["ARI_CALENDAR"] != nil
        static let made = environment["ARI_MADE"].map(MadeID.init(rawValue:))
        static let opensMadeAtEnd = environment["ARI_MADE_END"] != nil
        static let name = environment["ARI_NAME"].flatMap(URL.init(string:)).flatMap(NameLink.init)
        static let offlineAfter = environment["ARI_OFFLINE"].flatMap(Double.init)

        /// A network that goes away `after` seconds, as airplane mode would.
        struct LosingNetwork: NetworkPath {
            let after: Double

            func updates() -> AsyncStream<Bool> {
                AsyncStream { continuation in
                    guard after > 0 else {
                        continuation.yield(false)
                        return
                    }
                    continuation.yield(true)
                    let losing = Task {
                        try? await Task.sleep(for: .seconds(after))
                        continuation.yield(false)
                    }
                    continuation.onTermination = { _ in losing.cancel() }
                }
            }
        }

        /// Where `ARI_SETTINGS` goes past the top of Settings.
        static var settingsPath: [SettingsRoute] {
            let value = environment["ARI_SETTINGS"] ?? ""
            let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
            switch parts.first {
            case "capabilities": return [.capabilities]
            case "model": return [.model]
            case "voice": return [.voice]
            case "backup": return [.memoryBackup]
            case "places": return [.places]
            case "capability" where parts.count == 2:
                return [.capabilities, .capability(CapabilityID(parts[1]))]
            case "setup" where parts.count == 2:
                return [.capabilities, .capability(CapabilityID(parts[1]), setup: true)]
            default: return []
            }
        }

        /// Where `ARI_SETTINGS` scrolls Settings' own list to: `memory` or `dreaming`.
        static var settingsAnchor: SettingsAnchor? {
            switch environment["ARI_SETTINGS"] {
            case "memory": .memory
            case "dreaming": .dreaming
            default: nil
            }
        }

        /// Adopts the test's notification key, so `xcrun simctl push` can send a sealed push.
        static func adoptNotificationKey(into store: NotificationStore) {
            guard
                let key = environment["ARI_NOTIFICATION_KEY"].flatMap(NotificationKey.init(base64:))
            else { return }
            store.adopt(key)
            _ = store.deviceID
        }
        static let place = environment["ARI_PLACE"]
        static let motion = environment["ARI_MOTION"]
        static let motionTab = environment["ARI_MOTION_TAB"]
        static let motionPlace = environment["ARI_MOTION_PLACE"]
        static let motionPin = environment["ARI_MOTION_PIN"]
        static let opensChanges = environment["ARI_MOTION_CHANGES"] != nil
        /// In motion's own pages: `history`, or `bottom` to scroll to its foot.
        static let motionRoute = environment["ARI_MOTION_ROUTE"]
        static let openRow = environment["ARI_OPEN_ROW"]
        static let talks = environment["ARI_TALK"] != nil
        static let openURL = environment["ARI_OPEN_URL"].flatMap(URL.init(string:))

        static var attachments: [URL] {
            (environment["ARI_ATTACH"] ?? "").split(separator: ",").map {
                URL(filePath: String($0))
            }
        }

        static var draft: String? {
            environment["ARI_DRAFT"]?.replacingOccurrences(of: "\\n", with: "\n")
        }

        @MainActor
        static func run(
            in session: Session, send: @escaping (String) -> Void, stop: @escaping () -> Void
        ) async {
            guard let message = environment["ARI_SAY"] else { return }
            while session.link != .live {
                try? await Task.sleep(for: .milliseconds(100))
            }
            try? await Task.sleep(for: .seconds(1))
            send(message)
            guard let delay = environment["ARI_STOP_AFTER"].flatMap(Double.init) else { return }
            try? await Task.sleep(for: .seconds(delay))
            stop()
        }
    }
#endif
