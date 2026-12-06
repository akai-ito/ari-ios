import Foundation

/// Small readings for the Desk: what each card waiting on you asks, whose word an item on the
/// calendar is, the greeting before Kumo has a line, and when the weather may ask for location on
/// its own.
public enum DeskReading {
    // MARK: What waits on you

    /// What a card waiting on you asks, in a few words for its row in For you, so it's clear an
    /// answer is needed without opening it: a question's own ask ("Right?"), or what each kind
    /// needs from you. None when the title already asks, or for a kind Ari doesn't know.
    public static func ask(_ card: DeskCard) -> String? {
        if card.state == .working { return "Working on it" }
        if card.title.trimmingCharacters(in: .whitespaces).hasSuffix("?") { return nil }
        switch card.kind {
        case .question: return question(card)
        case .draft: return "Yours to send"
        case .invite: return "Going?"
        case .times: return "Which are free?"
        case .offer: return "Switch it on?"
        case .commit: return "Needs your tap"
        default: return nil
        }
    }

    /// The longest a question's own last sentence may be and still fit on its row.
    static let shortAsk = 40

    /// A question's ask: the last sentence of its words when it's a short question, such as
    /// "Right?" from "I binned “Your account update”. Right?"; else its first option, asked.
    private static func question(_ card: DeskCard) -> String {
        if let text = card.question?.text.trimmingCharacters(in: .whitespacesAndNewlines),
            text.hasSuffix("?")
        {
            let body = text.dropLast()
            let start =
                body.range(
                    of: #"[.!?…]\s"#,
                    options: [String.CompareOptions.regularExpression, .backwards])?
                .upperBound ?? body.startIndex
            let last = text[start...].trimmingCharacters(in: .whitespaces)
            if !last.isEmpty, last.count <= shortAsk { return last }
        }
        if let first = card.options.first?.label, !first.isEmpty { return "\(first)?" }
        return "Your call?"
    }

    // MARK: Before Kumo has a line

    /// The greeting before Kumo has a line of its own, as on a fresh install or before its first
    /// dream: a gentle word for the hour, and sleepy once Kumo is drowsy or asleep.
    public static func greeting(
        now: Date, mood: KumoMood? = nil, asleep: Bool = false, calendar: Calendar = .current
    ) -> String {
        if asleep { return "Goodnight. See you in the morning." }
        if mood?.shown == .drowsy { return "Getting late. I'm winding down too." }
        switch calendar.component(.hour, from: now) {
        case 5..<12: return "Good morning. I'm here when you need me."
        case 12..<17: return "Afternoon. I'm around if you need anything."
        case 17..<DreamReading.windsDown: return "Evening. I'm here if you want to talk."
        default: return "Getting late. I'm winding down too."
        }
    }

    // MARK: The weather's own ask

    /// Where places' first-run ask stands.
    public enum PlacesAsk: Sendable, Equatable {
        /// It hasn't shown yet: it will, after getting started.
        case notYet
        /// It's up now.
        case showing
        /// You answered it, either way.
        case answered
    }

    /// Whether the Desk offers to show the weather, which asks for location on its own. Places'
    /// ask comes first and covers location, and the weather follows its fixes, so the offer only
    /// shows once you said Not now to places and location still hasn't been asked: never beside
    /// places' ask or behind it, and never once you closed it.
    public static func offersWeather(
        deskUp: Bool, placesAsk: PlacesAsk, locationAsked: Bool, declined: Bool
    ) -> Bool {
        deskUp && placesAsk == .answered && !locationAsked && !declined
    }
}

extension CalendarItem {
    /// Whose word an item is: an event on your calendar is a fact; Kumo's own blocks are its plan
    /// and its guesses at your time only a guess, and each shows as what it is.
    public enum Standing: Int, Sendable, Comparable {
        case yours, plan, guess

        public static func < (a: Standing, b: Standing) -> Bool { a.rawValue < b.rawValue }
    }

    public var standing: Standing {
        if guess != nil { return .guess }
        if calendar.kumo || block == .hold || block == .plan { return .plan }
        return .yours
    }
}

extension ServerAddress {
    /// The address as Ari shows it quietly, without the scheme, such as
    /// `studio.your-tailnet.ts.net:8443`: enough to see which server it is.
    public var shown: String {
        guard var text = url.host(percentEncoded: false) else { return url.absoluteString }
        if text.contains(":") { text = "[\(text)]" }
        if let port = url.port { text += ":\(port)" }
        let path = url.path(percentEncoded: false)
        if !path.isEmpty, path != "/" { text += path }
        return text
    }
}

/// Kumo's mood, in its line on the Desk: how its face looks.
public struct KumoMood: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let bright = KumoMood(rawValue: "bright")
    public static let calm = KumoMood(rawValue: "calm")
    public static let cosy = KumoMood(rawValue: "cosy")
    public static let focused = KumoMood(rawValue: "focused")
    public static let drowsy = KumoMood(rawValue: "drowsy")
    public static let proud = KumoMood(rawValue: "proud")
    public static let concerned = KumoMood(rawValue: "concerned")
    public static let known = [bright, calm, cosy, focused, drowsy, proud, concerned]

    /// The mood to draw: this one, or calm for one Ari doesn't know.
    public var shown: KumoMood { Self.known.contains(self) ? self : .calm }
}

extension Wire.DeskLine {
    public var kumoMood: KumoMood { KumoMood(rawValue: mood) }
}

extension Wire.Issue {
    /// Kumo's paused by its model's usage limit, until the reset its title gives: nothing for you
    /// to fix, so it reads as news rather than as something wrong.
    public var isPause: Bool { id == "kumo:paused" }
}

extension Wire.DoneEntry {
    /// You said it was wrong.
    public var isCorrected: Bool { wrongAt != nil }
}

extension Wire.Stage {
    /// Where it stands, from 0 for Learning to 2 for Trusted.
    public var rung: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

extension DreamState {
    /// When Kumo dreams next: the dream time, today if it's still to come, else tomorrow.
    public func nextAt(after now: Date = .now, calendar: Calendar = .current) -> Date {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        let hour = parts.first ?? 4
        let minute = parts.count > 1 ? parts[1] : 0
        let today =
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }
}
