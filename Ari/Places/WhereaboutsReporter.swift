import AriKit
import Foundation

/// Tells the server the phone's time zone, so Kumo's clock and repeating wake-ups follow you when
/// you travel: at launch, and whenever the zone changes.
@MainActor
final class WhereaboutsReporter {
    var report: (Wire.Whereabouts) -> Void = { _ in }
    private var lastSent: String?
    private var observer: (any NSObjectProtocol)?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(force: true) }
        }
    }

    func refresh(force: Bool = false) {
        let zone = TimeZone.current.identifier
        guard force || zone != lastSent else { return }
        lastSent = zone
        report(Wire.Whereabouts(timeZone: zone))
    }
}
