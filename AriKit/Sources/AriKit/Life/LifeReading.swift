import Foundation

/// How Life puts places, days and people into words: plain, short, in your own time.
public enum LifeReading {
    // MARK: - Durations and distances

    /// The space inside a duration or a distance, so "2 h 30" never breaks across lines.
    public static let hardSpace = "\u{00A0}"

    /// Minutes as the thread says them: "50 min", "4 h 05", "2 h", with hard spaces.
    public static func duration(minutes: Int) -> String {
        if minutes < 60 { return "\(max(minutes, 1))\(hardSpace)min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0
            ? "\(hours)\(hardSpace)h"
            : "\(hours)\(hardSpace)h\(hardSpace)\(String(format: "%02d", rest))"
    }

    /// Hours in a ranked list: "160 h", "22 h", "45 min", with hard spaces.
    public static func hours(_ hours: Double) -> String {
        hours < 1
            ? "\(Int((hours * 60).rounded()))\(hardSpace)min"
            : "\(Int(hours.rounded()))\(hardSpace)h"
    }

    public static func distance(metres: Int) -> String {
        metres < 1000
            ? "\(metres)\(hardSpace)m"
            : metres < 10_000
                ? String(format: "%.1f", Double(metres) / 1000) + "\(hardSpace)km"
                : "\(metres / 1000)\(hardSpace)km"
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

    /// The way between two stops, as the server has it: "36 min via Haymarket · 8.2 km", or
    /// "15 min walk · 1.2 km". A mode word only when the server is sure: walking or a flight.
    public static func move(_ move: PlaceMove) -> String {
        var how = duration(minutes: move.minutes)
        switch move.mode {
        case .walk?: how += " walk"
        case .flight?: how += " flight"
        default: break
        }
        if !move.via.isEmpty {
            let names = move.via.map(\.title)
            let joined =
                names.count <= 2
                ? names.joined(separator: " and ")
                : "\(names[0]), \(names[1]) and \(names.count - 2) more"
            how += " via \(joined)"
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
        let first = page.place.firstVisit ?? page.visits.compactMap(\.arrivedAt).min()
        var line: String
        if let first {
            let since = LifeCalendar.format(first, "MMMM")
            line = count == 1 ? "1 visit, in \(since)" : "\(count) visits since \(since)"
        } else {
            line = count == 1 ? "1 visit" : "\(count) visits"
        }
        let timed = page.visits.compactMap { visit in visit.arrivedAt.map { ($0, visit.minutes) } }
        let weekdays = Dictionary(grouping: timed) {
            LifeCalendar.calendar.component(.weekday, from: $0.0)
        }
        if count >= 3, let usual = weekdays.max(by: { $0.value.count < $1.value.count }),
            Double(usual.value.count) >= Double(timed.count) * 0.6
        {
            let name = LifeCalendar.calendar.weekdaySymbols[usual.key - 1]
            let minutes = usual.value.map(\.1).reduce(0, +) / max(usual.value.count, 1)
            line += " · \(name)s, about\(hardSpace)\(duration(minutes: minutes))"
        } else if count >= 2 {
            let minutes = page.visits.map(\.minutes).reduce(0, +) / max(count, 1)
            line += " · about\(hardSpace)\(duration(minutes: minutes)) each"
        }
        return line
    }

    /// Who you went with: "Omar twice, Leo once · Mira tonight", or `nil` when no one's known.
    public static func companions(_ page: PlacePage, today: String) -> String? {
        let together = page.companions.filter { $0.visits > 0 }.prefix(3).map {
            "\($0.name) \(times($0.visits))"
        }
        let next = page.companions.compactMap { companion in
            companion.next.map { (companion.name, $0) }
        }
        .sorted { $0.1.day < $1.1.day }
        .first.map { name, next in "\(name) \(soonWords(next.day, at: next.at, today: today))" }
        let parts = [together.isEmpty ? nil : together.joined(separator: ", "), next]
            .compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "once", "twice", "3 times".
    public static func times(_ count: Int) -> String {
        count == 1 ? "once" : count == 2 ? "twice" : "\(count) times"
    }

    /// When something soon is: "tonight", "today", "tomorrow", "on Thursday", "on 3 Dec".
    static func soonWords(_ day: String, at: Date?, today: String) -> String {
        let days = LifeCalendar.distance(from: today, to: day)
        let evening =
            at.map { LifeCalendar.calendar.component(.hour, from: $0) >= 17 } ?? false
        switch days {
        case ...0: return evening ? "tonight" : "today"
        case 1: return "tomorrow"
        case 2...6: return "on \(LifeCalendar.format(day, "EEEE"))"
        default: return "on \(LifeCalendar.format(day, "d MMM"))"
        }
    }

    /// Under a place's name in a list: the phone's guess at it, its street or Apple's name, and
    /// the town, leaving out what the title already says.
    public static func placeDetail(_ place: Place) -> String {
        let guess = place.name == nil ? place.guess.map { "Could be \($0.name)" } : nil
        let first = place.name == nil ? place.street : (place.appleName ?? place.street)
        return [guess, first, place.locality]
            .compactMap(\.self)
            .filter { !$0.isEmpty && !place.title.contains($0) }
            .joined(separator: " · ")
    }

    /// "My name for it · Apple calls it Orrin's Kitchen" when the names differ, or who named it.
    public static func naming(_ place: Place, kumo: String = "Kumo") -> String? {
        let byKumo = place.name != nil && place.namedBy == .kumo
        guard let apple = place.appleName else { return byKumo ? "\(kumo) named it" : nil }
        guard let name = place.name else { return "Apple calls it \(apple)" }
        if name == apple { return byKumo ? "\(kumo) named it" : nil }
        return "\(byKumo ? "\(kumo)'s" : "My") name for it · Apple calls it \(apple)"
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
            let hour = seen.at.map { LifeCalendar.calendar.component(.hour, from: $0) }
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

    /// What's coming up, in two parts so the date is never the part cut short: the title, without
    /// the person's own name when it's theirs ("Run with Leo" on Leo's row is "Run"), and when,
    /// with what goes between them.
    public struct ComingUpWords: Sendable, Equatable {
        public let title: String
        public let when: String
        /// " " before "tonight", "today" and "tomorrow"; " · " before a date.
        public let separator: String

        public var text: String { title + separator + when }
    }

    public static func comingUpWords(_ item: PersonComingUp, today: String, name: String? = nil)
        -> ComingUpWords
    {
        let days = LifeCalendar.distance(from: today, to: item.day)
        let evening =
            item.at.map { LifeCalendar.calendar.component(.hour, from: $0) >= 17 } ?? false
        let title =
            item.kind == .birthday
            ? "Birthday" : name.map { without(name: $0, in: item.title) } ?? item.title
        if item.kind != .birthday, days == 0 || days == 1 {
            return ComingUpWords(
                title: title, when: days == 0 ? (evening ? "tonight" : "today") : "tomorrow",
                separator: " ")
        }
        let when =
            days == 0
            ? "today"
            : days == 1
                ? "tomorrow"
                : days <= 14
                    ? LifeCalendar.format(item.day, "EEE d")
                    : LifeCalendar.format(item.day, "d MMM")
        return ComingUpWords(title: title, when: when, separator: " · ")
    }

    /// What's coming up, short: "Birthday · Fri 4", "Run tonight", "Here for Christmas · 23 Dec".
    public static func comingUp(_ item: PersonComingUp, today: String, name: String? = nil)
        -> String
    {
        comingUpWords(item, today: today, name: name).text
    }

    /// A title without someone's own name, for their row: "Run with Leo" is "Run", "Tilly's back
    /// in town" is "Back in town", "Dinner with Omar and Leo" on Omar's row is "Dinner with Leo".
    /// A title that's nothing but their name stays as it is.
    public static func without(name: String, in title: String) -> String {
        let first = name.split(separator: " ").first.map(String.init)
        let names = [name, first].compactMap(\.self).filter { $0.count >= 2 }
        var text = title
        for name in Set(names).sorted(by: { $0.count > $1.count }) {
            let n = NSRegularExpression.escapedPattern(for: name)
            for pattern in [
                #"\b\#(n)['’]s\s+(?:and|&)\s+"#, #"\b\#(n)\s+(?:and|&)\s+"#,
                #"\s*(?:,|\band\b|&)\s*\b\#(n)(?:['’]s)?\b"#,
                #"\s*\b(?:with|for|to|and|at)\s+\#(n)(?:['’]s)?\b"#, #"\b\#(n)['’]s\s*"#,
                #"\b\#(n)\b\s*"#,
            ] {
                text = text.replacingOccurrences(
                    of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
            }
        }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:·-–—"))
        guard let head = text.first else { return title }
        return head.uppercased() + text.dropFirst()
    }

    /// Kumo's line about who's drifting, from when you last saw them and what's next: "Tilly's
    /// drifted: not since August. Back in town on Mon 7." `nil` when no one has.
    public static func drift(_ people: [PersonSummary], today: String) -> String? {
        let drifting = people.filter { drifted($0.lastSeen, today: today) }
        guard let first = drifting.first, let seen = first.lastSeen else { return nil }
        var line = "\(first.name)'s drifted: not since \(LifeCalendar.format(seen.day, "MMMM"))."
        if let next = first.comingUp.first {
            let words = comingUpWords(next, today: today, name: first.name)
            let on = words.separator == " " || words.when == "today" || words.when == "tomorrow"
            line += " \(words.title)\(on ? " " : " on ")\(words.when)."
        }
        if drifting.count > 1, let other = drifting.dropFirst().first, let since = other.lastSeen {
            line += " \(other.name) too, not since \(LifeCalendar.format(since.day, "MMMM"))."
        }
        return line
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
