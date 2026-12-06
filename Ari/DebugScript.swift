import AriKit
import SwiftUI

#if DEBUG
    /// For trying Ari against a server without typing, in debug builds only. `ARI_SAY` sends a
    /// message once the stream is live, `ARI_STOP_AFTER` taps Stop that many seconds later,
    /// `ARI_DRAFT` fills in the composer (`\n` for a new line), `ARI_ATTACH` attaches files (paths,
    /// separated by commas) to the message `ARI_SAY` sends, `ARI_OPEN_TRAIL` opens every run and
    /// step on the trail, `ARI_THREADS` opens Threads by day, `ARI_OPEN_THREAD` opens a thread (its
    /// id), `ARI_OPEN_ROW` opens the conversation at a row (a message's id), `ARI_MOTION` opens a
    /// thing in motion (with `ARI_MOTION_TAB` on one of a trip's sections, such as `Map`,
    /// `ARI_MOTION_PLACE` on a place's page, `ARI_MOTION_PIN` with a map pin's callout up, or
    /// `ARI_MOTION_CHANGES` showing what changed; `ARI_MOTION_ROUTE` is `history`, or `bottom` for
    /// its foot), and `ARI_MADE` opens a page Kumo made (its id; with `ARI_MADE_END` at its foot).
    /// `ARI_DESK`, `ARI_GUESS` and `ARI_SETTINGS` open the Desk's and Settings' places. The connect
    /// screen's `ARI_ADDRESS` and `ARI_TOKEN`, the Desk's `ARI_CLOCK` and the tabs' `ARI_OPEN` are
    /// read where they're used.
    enum DebugScript {
        static let environment = ProcessInfo.processInfo.environment

        static let opensTrail = environment["ARI_OPEN_TRAIL"] != nil
        static let opensThreads = environment["ARI_THREADS"] != nil
        static let openThread = environment["ARI_OPEN_THREAD"]
        static let openRow = environment["ARI_OPEN_ROW"]
        static let motion = environment["ARI_MOTION"]
        static let motionTab = environment["ARI_MOTION_TAB"]
        static let motionPlace = environment["ARI_MOTION_PLACE"]
        static let motionPin = environment["ARI_MOTION_PIN"]
        static let opensChanges = environment["ARI_MOTION_CHANGES"] != nil
        static let motionRoute = environment["ARI_MOTION_ROUTE"]
        /// `ARI_DESK`: what the Desk opens once it's up (`needs`, `sky`, `line`, `done`, `today`,
        /// `lower`, `plans`, `plan`, `know`, `question`, `weave`, `day`, `problems` or `wrong`).
        static let desk = environment["ARI_DESK"]
        /// `ARI_GUESS` shows the day's first guess open (`open`), or with what it really was
        /// (`correct`).
        static let guess = environment["ARI_GUESS"]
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
        /// `ARI_PAGE` opens a page of memory in the Library (`memory:people/alex`), `ARI_SHELF` a
        /// shelf (`people`, `made`, or `journal`, with `ARI_CALENDAR` its calendar), and `ARI_NAME`
        /// a name's card (such as `memory:people/alex`).
        static let page = environment["ARI_PAGE"].map(PageAddress.init(rawValue:))
        static let shelf = environment["ARI_SHELF"]
        static let showsCalendar = environment["ARI_CALENDAR"] != nil
        static let name = environment["ARI_NAME"].flatMap(URL.init(string:)).flatMap(NameLink.init)
        static let made = environment["ARI_MADE"]
        static let opensMadeAtEnd = environment["ARI_MADE_END"] != nil

        /// Where `ARI_SETTINGS` goes past the top of Settings: `capabilities`, `model`, `backup`,
        /// `places`, `capability:<id>` or `setup:<id>`.
        static var settingsPath: [SettingsRoute] {
            let value = environment["ARI_SETTINGS"] ?? ""
            let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
            switch parts.first {
            case "capabilities": return [.capabilities]
            case "model": return [.model]
            case "backup": return [.memoryBackup]
            case "places": return [.places]
            case "capability" where parts.count == 2: return [.capabilities, .capability(parts[1])]
            case "setup" where parts.count == 2:
                return [.capabilities, .capability(parts[1], setup: true)]
            default: return []
            }
        }

        /// Where `ARI_SETTINGS` scrolls Settings' own list to: `memory`, `dreaming` or
        /// `notifications`.
        static var settingsAnchor: SettingsAnchor? {
            switch environment["ARI_SETTINGS"] {
            case "memory": .memory
            case "notifications": .notifications
            case "dreaming": .dreaming
            default: nil
            }
        }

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
