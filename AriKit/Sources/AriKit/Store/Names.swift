import Foundation

// The names the app's screens use for what the server sends: each is the generated wire type, so
// a screen reads exactly what the protocol says.
public typealias DeskCard = Wire.Card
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
