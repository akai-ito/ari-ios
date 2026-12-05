import Foundation

/// How far out Days is zoomed: one day's thread, or a week, a month or a year on the lit map.
public enum LifeZoom: Int, Sendable, CaseIterable, Hashable {
    case day, week, month, year

    public var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }

    /// The hours at which a heat cell is fully lit, as the server counts them.
    public var full: Double {
        switch self {
        case .day, .week: 10
        case .month: 40
        case .year: 500
        }
    }

    /// The geohash length that fits the map's span: a city for a week or a month, the world for
    /// a year.
    public var precision: Int {
        switch self {
        case .day: 7
        case .week: 6
        case .month: 6
        case .year: 3
        }
    }
}

/// A stretch of days, `YYYY-MM-DD` to `YYYY-MM-DD`, both included.
public struct DayRange: Sendable, Hashable {
    public let from: String
    public let to: String
    public let zoom: LifeZoom

    public init(from: String, to: String, zoom: LifeZoom) {
        self.from = from
        self.to = to
        self.zoom = zoom
    }
}

/// Days as the protocol writes them, in your own time zone, and the ranges Life looks at. Weeks
/// start on Monday.
public enum LifeCalendar {
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "en_GB")
        return calendar
    }

    /// A day as `YYYY-MM-DD`.
    public static func day(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The start of a `YYYY-MM-DD` day, or `nil` if it isn't one.
    public static func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public static func adding(_ days: Int, to day: String) -> String {
        guard let date = date(day), let moved = calendar.date(byAdding: .day, value: days, to: date)
        else { return day }
        return Self.day(moved)
    }

    /// The range at a zoom around a day: the day, its week (Monday to Sunday), its month or its
    /// year.
    public static func range(_ zoom: LifeZoom, around day: String) -> DayRange {
        guard let date = date(day) else { return DayRange(from: day, to: day, zoom: zoom) }
        let unit: Calendar.Component =
            switch zoom {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
        guard let interval = calendar.dateInterval(of: unit, for: date) else {
            return DayRange(from: day, to: day, zoom: zoom)
        }
        let last = interval.end.addingTimeInterval(-1)
        return DayRange(from: Self.day(interval.start), to: Self.day(last), zoom: zoom)
    }

    /// Every day of a range, oldest first.
    public static func days(in range: DayRange) -> [String] {
        var days: [String] = []
        var day = range.from
        while day <= range.to, days.count < 400 {
            days.append(day)
            day = adding(1, to: day)
        }
        return days
    }

    /// Whole days from one day to another.
    public static func distance(from: String, to: String) -> Int {
        guard let a = date(from), let b = date(to) else { return 0 }
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// Where a day falls in its year, in months from the start of January (0 to 12).
    public static func month(of day: String) -> Double {
        guard let date = date(day) else { return 0 }
        let month = Double(calendar.component(.month, from: date) - 1)
        let days = Double(calendar.range(of: .day, in: .month, for: date)?.count ?? 30)
        return month + Double(calendar.component(.day, from: date) - 1) / days
    }

    /// The day Days shows once today may have changed: a new day moves it on if it was on the
    /// day before, or somehow past today; any other day you chose stays.
    public static func following(_ day: String, known: String, today: String) -> String {
        guard today != known else { return day }
        return day == known || day > today ? today : day
    }

    public static func format(_ day: String, _ pattern: String) -> String {
        guard let date = date(day) else { return day }
        return format(date, pattern)
    }

    public static func format(_ date: Date, _ pattern: String) -> String {
        // Kept for each time zone, so a phone that crosses one writes the new zone's times.
        KeptFormatters.fixed(
            pattern, calendar: calendar, locale: Locale(identifier: "en_GB"), timeZone: .current
        )
        .string(from: date)
    }

    /// A time as the day's thread shows it, such as 08:10.
    public static func clock(_ time: Timestamp) -> String { format(time.date, "HH:mm") }
}
