import Foundation
import Synchronization

/// Date formatters, each made once for its shape and kept while Ari runs. Making a `DateFormatter`
/// costs far more than using one (about 60 µs on a Mac, more on a phone, against a microsecond or
/// two), and Life's rows, a trip's days and the Desk's cards format several dates each time they're
/// drawn. A kept formatter is never changed once made, which is what makes sharing it safe.
public enum KeptFormatters {
    /// What a formatter is made from. `site` keeps two callers that set the same values in another
    /// way from sharing one.
    public struct Shape: Hashable, Sendable {
        public var site: String
        public var pattern: String
        public var locale: Locale?
        public var calendar: Calendar?
        public var timeZone: TimeZone?

        public init(
            _ site: String, _ pattern: String, locale: Locale? = nil, calendar: Calendar? = nil,
            timeZone: TimeZone? = nil
        ) {
            self.site = site
            self.pattern = pattern
            self.locale = locale
            self.calendar = calendar
            self.timeZone = timeZone
        }
    }

    /// The formatter for `shape`, made by `make` the first time it's asked for. Never change what it
    /// returns: other callers, on any thread, share it.
    public static func formatter(_ shape: Shape, make: () -> DateFormatter) -> DateFormatter {
        kept.withLock { kept in
            if let found = kept[shape] { return found }
            let made = Kept(make())
            kept[shape] = made
            return made
        }
        .formatter
    }

    /// A formatter for a fixed pattern, such as "HH:mm", set up in this order: the calendar, the
    /// locale, the time zone, then the pattern.
    public static func fixed(
        _ pattern: String, calendar: Calendar? = nil, locale: Locale, timeZone: TimeZone? = nil
    ) -> DateFormatter {
        let shape = Shape("fixed", pattern, locale: locale, calendar: calendar, timeZone: timeZone)
        return formatter(shape) {
            let formatter = DateFormatter()
            if let calendar { formatter.calendar = calendar }
            formatter.locale = locale
            if let timeZone { formatter.timeZone = timeZone }
            formatter.dateFormat = pattern
            return formatter
        }
    }

    /// Reads and writes fixed-format text in UTC, whatever the phone's language and region, such as
    /// a protocol day with a time on the end.
    public static func posixUTC(_ pattern: String) -> DateFormatter {
        fixed(
            pattern, locale: Locale(identifier: "en_US_POSIX"),
            timeZone: TimeZone(identifier: "UTC"))
    }

    /// A formatter from a localized template, such as "d MMM", in `locale`, with the calendar and
    /// time zone given.
    public static func template(
        _ template: String, locale: Locale, calendar: Calendar? = nil, timeZone: TimeZone? = nil
    ) -> DateFormatter {
        let shape = Shape(
            "template", template, locale: locale, calendar: calendar, timeZone: timeZone)
        return formatter(shape) {
            let formatter = DateFormatter()
            formatter.locale = locale
            if let calendar { formatter.calendar = calendar }
            if let timeZone { formatter.timeZone = timeZone }
            formatter.setLocalizedDateFormatFromTemplate(template)
            return formatter
        }
    }

    /// Holds a formatter that's never changed after it's made: Foundation's formatters are safe to
    /// use from any thread then.
    private final class Kept: @unchecked Sendable {
        let formatter: DateFormatter

        init(_ formatter: DateFormatter) {
            self.formatter = formatter
        }
    }

    private static let kept = Mutex<[Shape: Kept]>([:])
}
