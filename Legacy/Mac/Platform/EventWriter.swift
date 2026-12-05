import AriKit
import EventKit

/// Adds an event Kumo suggests to the Mac's calendar. The Mac has no sheet for a new event as the
/// phone does, so it asks once for leave to add events, then adds this one as Kumo wrote it.
enum EventWriter {
    /// Returns whether it's on the calendar now.
    static func add(_ event: ReplyShape.CalendarEvent) async -> Bool {
        let store = EKEventStore()
        guard (try? await store.requestWriteOnlyAccessToEvents()) == true else { return false }
        let new = EKEvent(eventStore: store)
        new.title = event.title
        new.startDate = event.start
        new.endDate = event.end ?? event.start.addingTimeInterval(event.allDay ? 0 : 3600)
        new.isAllDay = event.allDay
        new.location = event.place
        new.notes = event.notes
        new.calendar = store.defaultCalendarForNewEvents
        return (try? store.save(new, span: .thisEvent)) != nil
    }
}
