import AriKit
import Foundation
import Testing

/// The Desk's small readings: what each card in For you asks, whose word a calendar item is, the
/// greeting before Kumo has a line, when the weather may ask for location on its own, and the
/// server's address as it shows while reconnecting.
@Suite("Desk readings")
struct DeskReadingTests {
    private func card(
        _ kind: CardKind, title: String, question: String? = nil, options: [String] = [],
        state: CardState? = nil
    ) -> DeskCard {
        DeskCard(
            id: "c_1", kind: kind, at: Timestamp("2026-11-29T09:20:00.000Z")!, title: title,
            options: options.map { Ask.Option(label: $0) }, state: state,
            question: question.map(QuestionCard.init))
    }

    // MARK: What waits on you

    @Test("a question's row shows its ask, so it reads as a question")
    func questionAsks() {
        let binned = card(
            .question, title: "Binned a mail from Northwind",
            question: "I binned “Your account update” from Northwind. Right?",
            options: ["Right", "No, keep it"])
        #expect(DeskReading.ask(binned) == "Right?")

        let short = card(
            .question, title: "Tuesday class", question: "Is Tuesday's class still on?")
        #expect(DeskReading.ask(short) == "Is Tuesday's class still on?")

        let long = card(
            .question, title: "The Halcyon thread",
            question:
                "Shall I keep following the Halcyon thread for you, or leave it until they write?",
            options: ["Keep following", "Leave it"])
        #expect(DeskReading.ask(long) == "Keep following?", "too long: its first option, asked")

        let bare = card(.question, title: "A small one", question: "Have a look.")
        #expect(DeskReading.ask(bare) == "Your call?")
    }

    @Test("a title that already asks needs nothing more; each kind says what it needs")
    func kindsAsk() {
        #expect(DeskReading.ask(card(.question, title: "Ceramics on Thursday?")) == nil)
        #expect(DeskReading.ask(card(.draft, title: "Draft to Clara Voss")) == "Yours to send")
        #expect(DeskReading.ask(card(.invite, title: "Invite: Northwind")) == "Going?")
        #expect(DeskReading.ask(card(.times, title: "Times for Halcyon")) == "Which are free?")
        #expect(DeskReading.ask(card(.offer, title: "Watch your Outlook too")) == "Switch it on?")
        #expect(DeskReading.ask(card(.commit, title: "Book Quillfield Dental")) == "Needs your tap")
        #expect(DeskReading.ask(card(CardKind(rawValue: "parcel"), title: "A parcel")) == nil)
        #expect(
            DeskReading.ask(card(.draft, title: "Draft to Mira", state: .working))
                == "Working on it")
    }

    // MARK: Whose word it is

    @Test("your events are facts; Kumo's blocks are its plan, and its guesses only guesses")
    func standing() {
        func item(calendar: CalendarName, status: CalendarStatus? = nil, guess: Guess? = nil)
            -> CalendarItem
        {
            CalendarItem(
                id: "e_1", uid: "e_1", title: "Working",
                start: When("2026-11-29T15:00:00.000Z")!, end: When("2026-11-29T17:00:00.000Z")!,
                calendar: calendar, status: status, guess: guess)
        }
        let home = CalendarName(name: "Home")
        let kumo = CalendarName(name: "Kumo", kumo: true)
        let guess = Guess(activity: .working, why: "Your usual weekday at the desk.")
        #expect(item(calendar: home).standing == .yours)
        #expect(item(calendar: home, status: .hold).standing == .plan)
        #expect(item(calendar: kumo).standing == .plan)
        #expect(item(calendar: kumo, guess: guess).standing == .guess)
        #expect(
            [CalendarItem.Standing.guess, .yours, .plan].min() == .yours,
            "a fact comes before a plan or a guess")
    }

    // MARK: Before Kumo has a line

    private static let london: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }()

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        Self.london.date(
            from: DateComponents(year: 2026, month: 11, day: 29, hour: hour, minute: minute))!
    }

    @Test("with no line yet, a greeting for the hour, sleepy once Kumo winds down")
    func greeting() {
        let calendar = Self.london
        #expect(
            DeskReading.greeting(now: at(8), calendar: calendar)
                == "Good morning. I'm here when you need me.")
        #expect(
            DeskReading.greeting(now: at(14), calendar: calendar)
                == "Afternoon. I'm around if you need anything.")
        #expect(
            DeskReading.greeting(now: at(20), calendar: calendar)
                == "Evening. I'm here if you want to talk.")
        let late = at(22, 30)
        #expect(
            DeskReading.greeting(
                now: late, mood: DreamReading.mood(nil, now: late, calendar: calendar),
                calendar: calendar) == "Getting late. I'm winding down too.")
        #expect(
            DeskReading.greeting(now: at(2), asleep: true, calendar: calendar)
                == "Goodnight. See you in the morning.")
    }

    // MARK: The weather's own ask

    @Test("the weather asks for location on its own only once places was declined")
    func weatherOffer() {
        func offers(
            _ ask: DeskReading.PlacesAsk, asked: Bool = false, declined: Bool = false,
            deskUp: Bool = true
        ) -> Bool {
            DeskReading.offersWeather(
                deskUp: deskUp, placesAsk: ask, locationAsked: asked, declined: declined)
        }
        #expect(!offers(.notYet), "places' ask comes first")
        #expect(!offers(.showing), "never behind places' ask")
        #expect(!offers(.answered, asked: true), "places allowed: the weather follows its fixes")
        #expect(offers(.answered), "places declined: the weather may ask on its own")
        #expect(!offers(.answered, declined: true), "closed for good")
        #expect(!offers(.answered, deskUp: false))
    }

    // MARK: The address

    @Test("the server's address shows quietly, without its scheme")
    func shownAddress() throws {
        #expect(
            try ServerAddress("studio.example.ts.net:8443").shown == "studio.example.ts.net:8443")
        #expect(try ServerAddress("http://127.0.0.1:8787").shown == "127.0.0.1:8787")
        #expect(try ServerAddress("https://example.com/ito/").shown == "example.com/ito")
        #expect(try ServerAddress("http://[::1]:8787").shown == "[::1]:8787")
    }
}
