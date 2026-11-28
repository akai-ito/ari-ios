import Foundation

/// How Life puts places, days and people into words: plain, short, in your own time.
public enum LifeReading {
    // MARK: - Durations and distances

    /// Minutes as the thread says them: "50 min", "4 h 05", "2 h".
    public static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(max(minutes, 1)) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : String(format: "%d h %02d", hours, rest)
    }

    /// Hours in a ranked list: "160 h", "22 h", "45 min".
    public static func hours(_ hours: Double) -> String {
        hours < 1 ? "\(Int((hours * 60).rounded())) min" : "\(Int(hours.rounded())) h"
    }

    public static func distance(metres: Int) -> String {
        metres < 1000
            ? "\(metres) m"
            : metres < 10_000
                ? String(format: "%.1f km", Double(metres) / 1000) : "\(metres / 1000) km"
    }

    // MARK: - A day of places

    /// "24 November · 4 places · 6.2 km": the places you stopped at and how far you went.
    public static func daySubtitle(_ day: PlaceDay) -> String {
        let places = Set(day.stops.map(\.place)).count
        let metres = day.moves.reduce(0) { $0 + $1.metres }
        var parts = [LifeCalendar.format(day.day, "d MMMM")]
        if places > 0 { parts.append(places == 1 ? "1 place" : "\(places) places") }
        if metres > 0 { parts.append(distance(metres: metres)) }
        if day.fromPhotos { parts.append("from your photos") }
        return parts.joined(separator: " · ")
    }

    /// The way between two stops: "15 min walk · 1.2 km".
    public static func move(_ move: PlaceMove) -> String {
        let time = duration(minutes: move.minutes)
        let how =
            switch move.mode {
            case .walk: "\(time) walk"
            case .cycle: "\(time) by bike"
            case .flight: "\(time) flight"
            default: "\(time) ride"
            }
        return move.metres > 0 ? "\(how) · \(distance(metres: move.metres))" : how
    }

    /// Under a stop's name: Apple's name when it says more, and how long, or since when if you're
    /// still there.
    public static func stopDetail(_ stop: PlaceStop) -> String {
        let apple = stop.appleName.flatMap { $0 == stop.name ? nil : $0 }
        let time =
            stop.here
            ? stop.arrivedAt.map { "Since \(LifeCalendar.clock($0))" } ?? "Now"
            : duration(minutes: stop.minutes)
        return [apple, time].compactMap(\.self).joined(separator: " · ")
    }

    // MARK: - A place

    /// "3 visits since October · Fridays, about 2 h 30": how often, since when, and the usual day
    /// and length when there is one.
    public static func visits(_ page: PlacePage) -> String {
        let count = page.visits.count
        let since = LifeCalendar.format(page.place.firstVisit.date, "MMMM")
        var line = count == 1 ? "1 visit, in \(since)" : "\(count) visits since \(since)"
        let timed = page.visits.compactMap { visit in visit.arrivedAt.map { ($0, visit.minutes) } }
        let weekdays = Dictionary(grouping: timed) {
            LifeCalendar.calendar.component(.weekday, from: $0.0.date)
        }
        if count >= 3, let usual = weekdays.max(by: { $0.value.count < $1.value.count }),
            Double(usual.value.count) >= Double(timed.count) * 0.6
        {
            let name = LifeCalendar.calendar.weekdaySymbols[usual.key - 1]
            let minutes = usual.value.map(\.1).reduce(0, +) / max(usual.value.count, 1)
            line += " · \(name)s, about \(duration(minutes: minutes))"
        } else if count >= 2 {
            let minutes = page.visits.map(\.minutes).reduce(0, +) / max(count, 1)
            line += " · about \(duration(minutes: minutes)) each"
        }
        return line
    }

    /// Under a place's name in a list: its street or Apple's name, and the town.
    public static func placeDetail(_ place: Place) -> String {
        let first = place.name == nil ? place.street : (place.appleName ?? place.street)
        return [first, place.locality].compactMap(\.self).joined(separator: " · ")
    }

    /// "My name for it · Apple calls it Orrin's Kitchen", when the names differ.
    public static func naming(_ place: Place) -> String? {
        guard let apple = place.appleName else { return nil }
        guard let name = place.name else { return "Apple calls it \(apple)" }
        return name == apple ? nil : "My name for it · Apple calls it \(apple)"
    }

    /// A trip's months and length: "Sep · 12 days".
    public static func tripWhen(_ trip: AwayTrip) -> String {
        "\(LifeCalendar.format(trip.from, "MMM")) · \(trip.days == 1 ? "1 day" : "\(trip.days) days")"
    }

    // MARK: - People

    /// When you last saw someone: "This morning · home", "Thursday · his place", "12 Nov",
    /// "Not since August".
    public static func lastSeen(_ seen: LastSeen?, today: String) -> String {
        guard let seen else { return "Not seen yet" }
        let ago = LifeCalendar.distance(from: seen.day, to: today)
        let when: String
        switch ago {
        case ..<1:
            let hour = seen.at.map { LifeCalendar.calendar.component(.hour, from: $0.date) }
            when =
                hour.map { $0 < 12 ? "This morning" : $0 < 18 ? "This afternoon" : "Tonight" }
                ?? "Today"
        case 1: when = "Yesterday"
        case 2...6: when = LifeCalendar.format(seen.day, "EEEE")
        case 7...59: when = LifeCalendar.format(seen.day, "d MMM")
        default: return "Not since \(LifeCalendar.format(seen.day, "MMMM"))"
        }
        guard let what = seen.what, !what.isEmpty else { return when }
        return "\(when) · \(what)"
    }

    /// Whether someone has drifted: not seen in two months.
    public static func drifted(_ seen: LastSeen?, today: String) -> Bool {
        guard let seen else { return false }
        return LifeCalendar.distance(from: seen.day, to: today) >= 60
    }

    /// What's coming up, short: "Birthday · Fri 4", "Run tonight", "Here 19 Dec".
    public static func comingUp(_ item: PersonComingUp, today: String) -> String {
        let days = LifeCalendar.distance(from: today, to: item.day)
        let evening =
            item.at.map { LifeCalendar.calendar.component(.hour, from: $0.date) >= 17 } ?? false
        if item.kind != .birthday, days == 0 || days == 1 {
            return "\(item.title) \(days == 0 ? (evening ? "tonight" : "today") : "tomorrow")"
        }
        let when =
            days == 0
            ? "today"
            : days == 1
                ? "tomorrow"
                : days <= 14
                    ? LifeCalendar.format(item.day, "EEE d")
                    : LifeCalendar.format(item.day, "d MMM")
        switch item.kind {
        case .birthday: return "Birthday · \(when)"
        default: return "\(item.title) · \(when)"
        }
    }

    /// Soon enough to light in amber: within two weeks.
    public static func soon(_ item: PersonComingUp, today: String) -> Bool {
        (0...14).contains(LifeCalendar.distance(from: today, to: item.day))
    }

    /// Someone's circle as a phrase, then what Kumo calls them: "A friend · five-a-side".
    public static func role(_ person: PersonSummary) -> String {
        let circle = person.circle.lowercased()
        let phrase =
            switch circle {
            case "partner": "Your partner"
            case "friends": "A friend"
            case "family": "Family"
            case "work": "Work"
            default: person.circle
            }
        return [phrase, person.gist].compactMap(\.self).joined(separator: " · ")
    }

    /// The bullet lines of what Kumo knows, from its Markdown: list items, or else paragraphs.
    public static func knownLines(_ markdown: String) -> [String] {
        let lines = markdown.split(separator: "\n").map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let bullets = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }.map {
            String($0.dropFirst(2))
        }
        if !bullets.isEmpty { return bullets }
        return lines.filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
}
