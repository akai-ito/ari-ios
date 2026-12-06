#if DEBUG
    import AriKit
    import Foundation
    import SwiftUI

    /// Opens a screen of Life at launch, for checking it and for screenshots against a server,
    /// such as ito-core's demo engine. `ARI_LIFE` names the screen:
    ///
    /// `day`, `week`, `month`, `year` (Days), `journal`, `search` (with `ARI_LIFE_QUERY`, or
    /// "dinner with Omar"), `places`, `people`, `orbits`, `order`, `contacts`, `going` and `made`;
    /// `place` and `person` open the one `ARI_LIFE_ID` names, and `card` their Contact card.
    ///
    /// Main's in-process stills server, which answered these from made-up samples, went with v0.
    nonisolated enum LifeStills {
        static let screen = ProcessInfo.processInfo.environment["ARI_LIFE"]
        static let id = ProcessInfo.processInfo.environment["ARI_LIFE_ID"]
        static let query = ProcessInfo.processInfo.environment["ARI_LIFE_QUERY"]

        @MainActor
        static func open(_ finder: LifeFinder, path: Binding<NavigationPath>) {
            guard let screen else { return }
            switch screen {
            case "week": finder.zoom = .week
            case "month": finder.zoom = .month
            case "year": finder.zoom = .year
            case "search":
                finder.query = query ?? "dinner with Omar"
                finder.searching = true
            case "places": finder.section = .places
            case "place":
                finder.section = .places
                if let id { path.wrappedValue = NavigationPath([LifeRoute.place(PlaceID(id))]) }
            case "journal":
                path.wrappedValue = NavigationPath([LifeRoute.journal])
            case "people", "order": finder.section = .people
            case "orbits":
                UserDefaults.standard.set(true, forKey: "peopleAsOrbits")
                finder.section = .people
            case "person", "card":
                finder.section = .people
                if let id { path.wrappedValue = NavigationPath([LifeRoute.person(PersonID(id))]) }
            case "contacts":
                finder.section = .people
                path.wrappedValue = NavigationPath([LifeRoute.contacts])
            case "going": finder.section = .goingOn
            case "made": finder.section = .made
            default: break
            }
            if screen == "people" || screen == "order" {
                UserDefaults.standard.set(false, forKey: "peopleAsOrbits")
            }
        }
    }
#endif
