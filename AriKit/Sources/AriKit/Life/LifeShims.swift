import Foundation

// Why: main's Life showed these, and the server doesn't send them yet. Each waits for ito-core
// #254's regen of `Wire/Generated.swift`; until then it reads as absent, and the screen that shows
// it leaves it out. Once the wire has a field, delete its shim here: the compiler then points at
// each place that should read the real one.

extension Wire.Place {
    /// Why: waits for ito-core #254's regen (the street a place is on).
    public var street: String? { nil }
    /// Why: waits for ito-core #254's regen (a place known only from your photos).
    public var fromPhotos: Bool { false }
    /// Why: waits for ito-core #254's regen (the area or region, for an unnamed place's name).
    public var area: String? { nil }
}

extension Wire.Trip {
    /// Why: waits for ito-core #254's regen (a trip known only from your photos).
    public var fromPhotos: Bool { false }
}

extension Wire.DayThread {
    /// Why: waits for ito-core #254's regen (a day told from your photos).
    public var fromPhotos: Bool { false }
}

extension Wire.Circle {
    /// Why: waits for ito-core #254's regen (the catch-all circle, drawn apart).
    public var others: Bool { false }
}

extension Wire.PersonSummary {
    /// Why: waits for ito-core #254's regen (when you last saw them).
    public var lastSeen: LastSeen? { nil }
    /// Why: waits for ito-core #254's regen (birthdays, events and wake-ups with them).
    public var comingUp: [PersonComingUp] { [] }
}

extension Wire.Chapter {
    /// Why: waits for ito-core #254's regen (the photo a chapter opens with).
    public var cover: MemoryPhoto? { nil }
}

extension Wire.MemoryPage {
    /// Why: waits for ito-core #254's regen (the photos a page keeps with its story).
    public var photos: [MemoryPhoto] { [] }
    /// Why: waits for ito-core #254's regen (when Kumo noticed a chapter).
    public var noticed: LocalTime? { nil }
    /// Why: waits for ito-core #254's regen (what a chapter drew on).
    public var drawnFrom: ChapterFacts.DrawnFrom? { nil }
}

extension Wire.Question {
    /// Why: waits for ito-core #254's regen (a place or contact question, drawn its own way).
    public var kind: QuestionKind? { nil }
    /// Why: waits for ito-core #254's regen (the spot a place question is about).
    public var place: PlaceAsk? { nil }
    /// Why: waits for ito-core #254's regen (who a contact question is about, and the cards).
    public var contact: ContactQuestion? { nil }
}
