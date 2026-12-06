import Foundation

/// The weather where you roughly are, read on the server every half hour or so.
public struct Ambient: Sendable, Equatable {
    /// Now, in degrees Celsius, rounded.
    public let temperature: Int
    public let condition: Weather
    /// Whether it's daylight there now.
    public let isDay: Bool
    /// Today's sunset there.
    public let sunset: Date
    /// Where, when the phone named it, such as "Rome".
    public let place: String?

    public init(
        temperature: Int, condition: Weather, isDay: Bool, sunset: Date, place: String? = nil
    ) {
        self.temperature = temperature
        self.condition = condition
        self.isDay = isDay
        self.sunset = sunset
        self.place = place
    }
}

/// The sky, in a word. One Ari doesn't know shows as cloudy.
public struct Weather: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let clear = Weather(rawValue: "clear")
    public static let partlyCloudy = Weather(rawValue: "partly_cloudy")
    public static let cloudy = Weather(rawValue: "cloudy")
    public static let fog = Weather(rawValue: "fog")
    public static let drizzle = Weather(rawValue: "drizzle")
    public static let rain = Weather(rawValue: "rain")
    public static let snow = Weather(rawValue: "snow")
    public static let thunder = Weather(rawValue: "thunder")
    public static let known = [clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, thunder]

    /// The sky to show: this one, or cloudy for one Ari doesn't know.
    public var shown: Weather { Self.known.contains(self) ? self : .cloudy }
}

/// The Desk as it reads: Kumo's line, the weather, the plans it's set, what's coming up, and what
/// waits on you, worked out from the store's kinds.
public struct Desk: Sendable, Equatable {
    public var line: Wire.DeskLine?
    public var ambient: Ambient?
    public var plans: [Wire.WakeUp]
    public var comingUp: [Wire.CalendarItem]
    public var waiting: [DeskCard]
    /// How many things Kumo handled today without you.
    public var handled: Int

    public init(
        line: Wire.DeskLine? = nil, ambient: Ambient? = nil, plans: [Wire.WakeUp] = [],
        comingUp: [Wire.CalendarItem] = [], waiting: [DeskCard] = [], handled: Int = 0
    ) {
        self.line = line
        self.ambient = ambient
        self.plans = plans
        self.comingUp = comingUp
        self.waiting = waiting
        self.handled = handled
    }
}

extension Desk {
    /// What else in Coming up shares some of an item's time, such as a call Kumo is holding under
    /// a walk it planned, soonest first. All-day items overlap nothing.
    public func overlapping(_ item: Wire.CalendarItem) -> [Wire.CalendarItem] {
        guard !item.allDay else { return [] }
        return comingUp.filter { other in
            other.uid != item.uid && !other.allDay && other.start < item.end
                && item.start < other.end
        }
        .sorted { $0.start < $1.start }
    }
}

extension Wire.CalendarItem: Identifiable {
    public var id: String { uid }
}
