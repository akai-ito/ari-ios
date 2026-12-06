import Foundation

// The names the app's screens use for what the server sends: each is the generated wire type, so
// a screen reads exactly what the protocol says.
public typealias CardKind = Wire.CardKind
public typealias CardAnswer = Wire.CardAnswer
public typealias TimeSlot = Wire.Slot
public typealias WakeUp = Wire.WakeUp
public typealias Repeat = Wire.Repeat
public typealias Weekday = Wire.Weekday
public typealias DoneEntry = Wire.DoneEntry
public typealias CalendarItem = Wire.CalendarItem
public typealias Dream = Wire.Dream
public typealias Track = Wire.Track
public typealias Question = Wire.Question
public typealias Issue = Wire.Issue
public typealias Placemark = Wire.Placemark

// Wire's kinds that carry an id are listed by it.
extension Wire.Attachment: Identifiable {}
extension Wire.Thread: Identifiable {}
extension Wire.Card: Identifiable {}
extension Wire.Track: Identifiable {}
extension Wire.Question: Identifiable {}
extension Wire.DoneEntry: Identifiable {}
extension Wire.WakeUp: Identifiable {}
extension Wire.Issue: Identifiable {}
extension Wire.Dream: Identifiable {}
public typealias CardOption = Wire.CardOption

extension CaseIterable where Self: Equatable {
    /// Whether this Ari knows the value: one a newer server sends that it doesn't shows plainly.
    public var isKnown: Bool { Self.allCases.contains(self) }
}
