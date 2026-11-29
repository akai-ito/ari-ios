import AriKit
import Foundation
import Testing

/// A golden transcript from ito-core: a header, the server's log when the scenario starts (`given`),
/// then every step in time order. protocol/transcripts/README.md describes the format.
struct Transcript: Sendable, CustomTestStringConvertible {
    /// The file's name without its extension, such as "07-stop".
    let name: String
    let header: Header
    /// The events in the server's log before the first step.
    let given: [LoggedEvent]
    let steps: [Step]

    var testDescription: String { name }

    /// Whether Ari is closed when the scenario starts, opening only later.
    var startsClosed: Bool {
        for step in steps {
            if case .world(let world) = step, world.marker == "app_opened" { return true }
            if case .app(let request) = step, request.route == .events { return false }
        }
        return false
    }

    struct Header: Sendable, Decodable {
        let transcript: String
        let scenario: Int
        let title: String
        let guarantees: [String]
        let app: App

        /// Where the app starts.
        struct App: Sendable, Decodable {
            /// The last event the app applied, if any.
            let cursor: EventID?
            /// The oldest message the app has cached, where that matters.
            let oldestCached: MessageID?

            enum CodingKeys: String, CodingKey {
                case cursor
                case oldestCached = "oldest_cached"
            }
        }
    }

    /// An event as the transcript holds it: its line, its JSON, and what Ari decodes from it.
    struct LoggedEvent: Sendable {
        let line: Int
        let json: JSONValue
        let event: Event
        /// When the app receives it, in milliseconds from the start; `nil` for a given event.
        var at: Int? = nil
    }

    enum Step: Sendable {
        /// The app sends a request.
        case app(Request)
        /// The app receives the answer to its last request, unless it was lost on the way.
        case server(Response)
        /// The app receives an event from `GET /v0/events`.
        case event(LoggedEvent)
        /// Something happens outside the API, such as the network dropping.
        case world(World)
        /// The server pushes a notification to a device: what the phone shows once it decrypts it.
        case push(Push)
        /// A frame on a call's stream, either way, or the server closing it.
        case socket(Socket)

        /// When it happens, in milliseconds from the start.
        var at: Int {
            switch self {
            case .app(let request): request.at
            case .server(let response): response.at
            case .event(let event): event.at ?? 0
            case .world(let world): world.at
            case .push(let push): push.at
            case .socket(let socket): socket.at
            }
        }

        var line: Int {
            switch self {
            case .app(let request): request.line
            case .server(let response): response.line
            case .event(let event): event.line
            case .world(let world): world.line
            case .push(let push): push.line
            case .socket(let socket): socket.line
            }
        }

        /// The step in a few words, such as "POST /v0/turns/t_1/stop" or "message.ended e_9", so a
        /// test can check it stopped where it meant to.
        var summary: String {
            switch self {
            case .app(let request): "\(request.method) \(request.path)"
            case .server(let response): "\(response.status)\(response.lost ? " lost" : "")"
            case .event(let event): "\(event.event.type) \(event.event.id?.rawValue ?? "")"
            case .world(let world): world.marker
            case .push(let push): "push \(push.json["notification"]?["kind"]?.string ?? "")"
            case .socket(let socket): "socket \(socket.fromApp ? "app" : "server")"
            }
        }
    }

    /// A frame on a call's stream: a text frame, the app's audio (a file in files), how much of
    /// Ari's voice arrived, or the server closing the socket.
    struct Socket: Sendable {
        let line: Int
        let at: Int
        let fromApp: Bool
        let frame: JSONValue?
        let audio: String?
        let audioMs: Int?
        let closed: Int?
        let reason: String?
    }

    struct Push: Sendable {
        let line: Int
        let at: Int
        let json: JSONValue
    }

    struct Request: Sendable {
        let line: Int
        let at: Int
        let method: String
        let path: String
        let headers: [String: String]
        let body: JSONValue?
        /// An upload's bytes: a file in protocol/transcripts/files.
        var bodyFile: String? = nil
        /// An upload's bytes, where only their number matters.
        var bodySize: Int? = nil

        var route: Route { Route(method: method, path: path) }

        /// The bytes an upload sends, or `nil` for any other request.
        func uploadBytes() throws -> Data? {
            if let bodyFile {
                return try Data(
                    contentsOf: Fixtures.protocolDirectory().appending(
                        path: "transcripts/files/\(bodyFile)"))
            }
            return bodySize.map { Data(count: $0) }
        }
    }

    struct Response: Sendable {
        let line: Int
        let at: Int
        let status: Int
        let headers: [String: String]
        let body: JSONValue?
        /// The answer never reached the app.
        let lost: Bool
    }

    struct World: Sendable {
        let line: Int
        let at: Int
        let marker: String
        /// The rest of the line, such as the code `ito pair` showed.
        var json: JSONValue? = nil
    }

    init(contentsOf url: URL) throws {
        name = url.deletingPathExtension().lastPathComponent
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        guard let first = lines.first else {
            throw TranscriptError("\(url.lastPathComponent) is empty")
        }
        header = try Self.reading(url, line: 1) {
            try JSONValue(json: String(first)).decode(Header.self)
        }

        var given: [LoggedEvent] = []
        var steps: [Step] = []
        for (index, text) in lines.enumerated().dropFirst() {
            let line = index + 1
            try Self.reading(url, line: line) {
                let json = try JSONValue(json: String(text))
                if let event = json["given"] {
                    let logged = LoggedEvent(
                        line: line, json: event, event: try event.decode(Event.self))
                    given.append(logged)
                } else if let event = json["event"] {
                    let logged = LoggedEvent(
                        line: line, json: event, event: try event.decode(Event.self),
                        at: json["at"]?.int ?? 0)
                    steps.append(.event(logged))
                } else if let request = json["app"] {
                    let sent = Request(
                        line: line, at: json["at"]?.int ?? 0,
                        method: request["method"]?.string ?? "",
                        path: request["path"]?.string ?? "",
                        headers: Self.headers(request["headers"]),
                        body: request["body"], bodyFile: request["body_file"]?.string,
                        bodySize: request["body_size"]?.int)
                    steps.append(.app(sent))
                } else if let response = json["server"] {
                    let answer = Response(
                        line: line, at: json["at"]?.int ?? 0, status: response["status"]?.int ?? 0,
                        headers: Self.headers(response["headers"]), body: response["body"],
                        lost: json["lost"] == .bool(true))
                    steps.append(.server(answer))
                } else if let socket = json["socket"] {
                    steps.append(
                        .socket(
                            Socket(
                                line: line, at: json["at"]?.int ?? 0,
                                fromApp: socket["from"]?.string == "app", frame: socket["frame"],
                                audio: socket["audio"]?.string, audioMs: socket["audio_ms"]?.int,
                                closed: socket["closed"]?.int, reason: socket["reason"]?.string)))
                } else if let push = json["push"] {
                    steps.append(.push(Push(line: line, at: json["at"]?.int ?? 0, json: push)))
                } else if let marker = json["world"]?.string {
                    steps.append(
                        .world(
                            World(
                                line: line, at: json["at"]?.int ?? 0, marker: marker, json: json)))
                } else {
                    throw TranscriptError("no given, event, app, server, world, push or socket")
                }
            }
        }
        self.given = given
        self.steps = steps
    }

    private init(name: String, header: Header, given: [LoggedEvent], steps: [Step]) {
        self.name = name
        self.header = header
        self.given = given
        self.steps = steps
    }

    /// The same transcript with each step replaced by what `transform` returns for it.
    func replacingSteps(_ transform: (Step) throws -> [Step]) rethrows -> Transcript {
        Transcript(name: name, header: header, given: given, steps: try steps.flatMap(transform))
    }

    /// Every event the transcript holds, given or received, in order.
    var events: [LoggedEvent] {
        given
            + steps.compactMap { step in
                if case .event(let event) = step { event } else { nil }
            }
    }

    private static func headers(_ json: JSONValue?) -> [String: String] {
        json?.object?.compactMapValues(\.string) ?? [:]
    }

    @discardableResult
    private static func reading<T>(_ url: URL, line: Int, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch {
            throw TranscriptError("\(url.lastPathComponent) line \(line): \(error)")
        }
    }
}

/// What a request asks for, read from its method and path.
enum Route: Equatable {
    case discover
    case server
    case events
    case send
    case earlierMessages(before: MessageID, limit: Int?)
    case done
    case wakeUps
    case changeWakeUp(WakeUpID)
    case cancelWakeUp(WakeUpID)
    case undo(DoneID)
    case correct(DoneID)
    case desk
    case answerCard(CardID)
    case answerGuess(CalendarItemID)
    case work
    case addEvent
    case lead
    case onboarding
    case answerBelief(BeliefID)
    case finishOnboarding
    case replayOnboarding
    case problems
    case stop(TurnID)
    case retry(TurnID)
    case cancelAsk(AskID)
    /// Registering a device for notifications, or forgetting it.
    case device
    /// Where the phone roughly is.
    case whereabouts
    /// Uploading a photo or file's bytes.
    case upload(AttachmentID, name: String)
    /// Fetching an attachment's bytes.
    case attachment(AttachmentID)
    case pair
    case capabilities
    case switchCapability(CapabilityID)
    case setUpCapability(CapabilityID)
    case checkCapability(CapabilityID)
    case connectCapability(CapabilityID)
    case memoryInMind
    case memoryShelves
    case memoryPages
    case memoryRecent
    case memoryChapters
    case memoryLearnt
    case memoryPage
    case memoryChange(String)
    case models
    case chooseModel
    case startCall(CallID)
    case endCall(CallID)
    case deleteCallAudio(CallID)
    case voices
    case chooseVoice
    case forgetVoiceprint
    case speech
    case callStream(CallID)
    case motions
    case motion(MotionID)
    case motionState(MotionID)
    case threads
    case thread(ThreadID)
    case changeThread(ThreadID)
    case seeThread(ThreadID)
    case moveMessage(MessageID)
    case madePages
    case madePage(MadeID)
    case madeState(MadeID)
    /// Full access, from Settings (protocol 0.20).
    case access
    case giveFullAccess
    case endFullAccess
    /// A share from the share sheet (protocol 0.20).
    case share
    case dream
    case dreamNow
    case dreamTime
    case seeDream(DreamID)
    case understanding
    case answerQuestion(QuestionID)
    case notNowQuestion(QuestionID)
    /// The phone's trail and photo seeds going up, and forgetting (protocol 0.21).
    case locationBatches
    case locationPhotos
    case location
    case forgetLocation
    /// What Life reads of your places and days (protocol 0.21).
    case places
    case place(PlaceID)
    case changePlace(PlaceID)
    case guessPlace(PlaceID)
    case heat
    case placeDay(String)
    case dayTrail(String)
    case trips
    /// People (protocol 0.21).
    case people
    case person(PersonID)
    case circles
    case changeCircles
    case personPhoto(PhotoName)
    /// Life's own answers (protocol 0.21).
    case lifeSearch
    case lifeDays
    case goingOn
    case aboutYou
    case other

    init(method: String, path: String) {
        let components = URLComponents(string: path)
        let parts = (components?.path ?? path).split(separator: "/").map(String.init)
        let query = Dictionary(
            (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { $1 })
        switch (method, parts.count) {
        case ("GET", 2) where parts == [".well-known", "ito"]: self = .discover
        case ("GET", 2) where parts == ["v0", "server"]: self = .server
        case ("GET", 2) where parts == ["v0", "events"]: self = .events
        case ("POST", 2) where parts == ["v0", "messages"]: self = .send
        case ("GET", 2) where parts == ["v0", "messages"]:
            self = .earlierMessages(
                before: MessageID(query["before"] ?? ""), limit: query["limit"].flatMap { Int($0) })
        case ("GET", 2) where parts == ["v0", "done"]: self = .done
        case ("GET", 2) where parts == ["v0", "threads"]: self = .threads
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "threads":
            self = .thread(ThreadID(parts[2]))
        case ("PATCH", 3) where parts[0] == "v0" && parts[1] == "threads":
            self = .changeThread(ThreadID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "threads" && parts[3] == "seen":
            self = .seeThread(ThreadID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "messages" && parts[3] == "move":
            self = .moveMessage(MessageID(parts[2]))
        case ("GET", 2) where parts == ["v0", "wakeups"]: self = .wakeUps
        case ("PATCH", 3) where parts[0] == "v0" && parts[1] == "wakeups":
            self = .changeWakeUp(WakeUpID(parts[2]))
        case ("DELETE", 3) where parts[0] == "v0" && parts[1] == "wakeups":
            self = .cancelWakeUp(WakeUpID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "done" && parts[3] == "undo":
            self = .undo(DoneID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "done" && parts[3] == "wrong":
            self = .correct(DoneID(parts[2]))
        case ("GET", 2) where parts == ["v0", "desk"]: self = .desk
        case ("POST", 5)
        where parts[0] == "v0" && parts[1] == "desk" && parts[2] == "cards" && parts[4] == "answer":
            self = .answerCard(CardID(parts[3]))
        case ("POST", 5)
        where parts[0] == "v0" && parts[1] == "desk" && parts[2] == "guesses"
            && parts[4] == "answer":
            self = .answerGuess(CalendarItemID(parts[3]))
        case ("GET", 2) where parts == ["v0", "work"]: self = .work
        case ("POST", 3) where parts == ["v0", "calendar", "events"]: self = .addEvent
        case ("PUT", 2) where parts == ["v0", "lead"]: self = .lead
        case ("GET", 2) where parts == ["v0", "onboarding"]: self = .onboarding
        case ("POST", 4)
        where parts[0] == "v0" && parts[1] == "onboarding" && parts[2] == "beliefs":
            self = .answerBelief(BeliefID(parts[3]))
        case ("POST", 3) where parts == ["v0", "onboarding", "done"]: self = .finishOnboarding
        case ("POST", 3) where parts == ["v0", "onboarding", "replay"]: self = .replayOnboarding
        case ("GET", 2) where parts == ["v0", "problems"]: self = .problems
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "turns" && parts[3] == "stop":
            self = .stop(TurnID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "turns" && parts[3] == "retry":
            self = .retry(TurnID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "asks" && parts[3] == "cancel":
            self = .cancelAsk(AskID(parts[2]))
        case ("PUT", 3) where parts[0] == "v0" && parts[1] == "devices",
            ("DELETE", 3) where parts[0] == "v0" && parts[1] == "devices":
            self = .device
        case ("PUT", 3) where parts[0] == "v0" && parts[1] == "attachments":
            self = .upload(AttachmentID(parts[2]), name: query["name"] ?? "")
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "attachments":
            self = .attachment(AttachmentID(parts[2]))
        case ("POST", 2) where parts == ["v0", "pair"]: self = .pair
        case ("PUT", 4)
        where parts[0] == "v0" && parts[1] == "devices" && parts[3] == "whereabouts":
            self = .whereabouts
        case ("GET", 2) where parts == ["v0", "capabilities"]: self = .capabilities
        case ("PUT", 3) where parts[0] == "v0" && parts[1] == "capabilities":
            self = .switchCapability(CapabilityID(parts[2]))
        case ("PUT", 4) where parts[0] == "v0" && parts[1] == "capabilities" && parts[3] == "setup":
            self = .setUpCapability(CapabilityID(parts[2]))
        case ("POST", 4)
        where parts[0] == "v0" && parts[1] == "capabilities" && parts[3] == "check":
            self = .checkCapability(CapabilityID(parts[2]))
        case ("POST", 4)
        where parts[0] == "v0" && parts[1] == "capabilities" && parts[3] == "connect":
            self = .connectCapability(CapabilityID(parts[2]))
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "memory":
            switch parts[2] {
            case "in-mind": self = .memoryInMind
            case "shelves": self = .memoryShelves
            case "pages": self = .memoryPages
            case "recent": self = .memoryRecent
            case "chapters": self = .memoryChapters
            case "learnt": self = .memoryLearnt
            case "page": self = .memoryPage
            default: self = .other
            }
        case ("GET", 4) where parts[0] == "v0" && parts[1] == "memory" && parts[2] == "changes":
            self = .memoryChange(parts[3])
        case ("GET", 2) where parts == ["v0", "models"]: self = .models
        case ("PUT", 2) where parts == ["v0", "agent"]: self = .chooseModel
        case ("PUT", 3) where parts[0] == "v0" && parts[1] == "calls":
            self = .startCall(CallID(parts[2]))
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "calls" && parts[3] == "end":
            self = .endCall(CallID(parts[2]))
        case ("DELETE", 4) where parts[0] == "v0" && parts[1] == "calls" && parts[3] == "audio":
            self = .deleteCallAudio(CallID(parts[2]))
        case ("GET", 4) where parts[0] == "v0" && parts[1] == "calls" && parts[3] == "stream":
            self = .callStream(CallID(parts[2]))
        case ("GET", 2) where parts == ["v0", "voices"]: self = .voices
        case ("PUT", 2) where parts == ["v0", "voice"]: self = .chooseVoice
        case ("DELETE", 3) where parts == ["v0", "voice", "voiceprint"]: self = .forgetVoiceprint
        case ("POST", 2) where parts == ["v0", "speech"]: self = .speech
        case ("GET", 2) where parts == ["v0", "motion"]: self = .motions
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "motion":
            self = .motion(MotionID(parts[2]))
        case ("PATCH", 4) where parts[0] == "v0" && parts[1] == "motion" && parts[3] == "state":
            self = .motionState(MotionID(parts[2]))
        case ("GET", 2) where parts == ["v0", "made"]: self = .madePages
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "made":
            self = .madePage(MadeID(parts[2]))
        case ("PATCH", 4) where parts[0] == "v0" && parts[1] == "made" && parts[3] == "state":
            self = .madeState(MadeID(parts[2]))
        case ("GET", 2) where parts == ["v0", "access"]: self = .access
        case ("POST", 3) where parts == ["v0", "access", "full"]: self = .giveFullAccess
        case ("DELETE", 3) where parts == ["v0", "access", "full"]: self = .endFullAccess
        case ("POST", 2) where parts == ["v0", "shares"]: self = .share
        case ("GET", 2) where parts == ["v0", "dream"]: self = .dream
        case ("POST", 2) where parts == ["v0", "dream"]: self = .dreamNow
        case ("PUT", 3) where parts == ["v0", "dream", "time"]: self = .dreamTime
        case ("POST", 4) where parts[0] == "v0" && parts[1] == "dreams" && parts[3] == "seen":
            self = .seeDream(DreamID(parts[2]))
        case ("GET", 2) where parts == ["v0", "understanding"]: self = .understanding
        case ("POST", 3) where parts == ["v0", "location", "batches"]: self = .locationBatches
        case ("POST", 3) where parts == ["v0", "location", "photos"]: self = .locationPhotos
        case ("GET", 2) where parts == ["v0", "location"]: self = .location
        case ("POST", 3) where parts == ["v0", "location", "forget"]: self = .forgetLocation
        case ("GET", 3) where parts == ["v0", "location", "heat"]: self = .heat
        case ("GET", 3) where parts == ["v0", "location", "trips"]: self = .trips
        case ("GET", 4) where parts[0] == "v0" && parts[1] == "location" && parts[2] == "days":
            self = .placeDay(parts[3])
        case ("GET", 5)
        where parts[0] == "v0" && parts[1] == "location" && parts[2] == "days"
            && parts[4] == "trail":
            self = .dayTrail(parts[3])
        case ("GET", 2) where parts == ["v0", "places"]: self = .places
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "places":
            self = .place(PlaceID(parts[2]))
        case ("PATCH", 3) where parts[0] == "v0" && parts[1] == "places":
            self = .changePlace(PlaceID(parts[2]))
        case ("PUT", 4) where parts[0] == "v0" && parts[1] == "places" && parts[3] == "guess":
            self = .guessPlace(PlaceID(parts[2]))
        case ("GET", 3) where parts == ["v0", "life", "search"]: self = .lifeSearch
        case ("GET", 3) where parts == ["v0", "life", "days"]: self = .lifeDays
        case ("GET", 3) where parts == ["v0", "life", "going-on"]: self = .goingOn
        case ("GET", 3) where parts == ["v0", "life", "about-you"]: self = .aboutYou
        case ("GET", 2) where parts == ["v0", "people"]: self = .people
        case ("GET", 3) where parts == ["v0", "people", "circles"]: self = .circles
        case ("PUT", 3) where parts == ["v0", "people", "circles"]: self = .changeCircles
        case ("GET", 4) where parts[0] == "v0" && parts[1] == "people" && parts[2] == "photos":
            self = .personPhoto(PhotoName(parts[3]))
        case ("GET", 3) where parts[0] == "v0" && parts[1] == "people":
            self = .person(PersonID(parts[2]))
        case ("POST", 5)
        where parts[0] == "v0" && parts[1] == "understanding" && parts[2] == "questions":
            switch parts[4] {
            case "answer": self = .answerQuestion(QuestionID(parts[3]))
            case "not-now": self = .notNowQuestion(QuestionID(parts[3]))
            default: self = .other
            }
        default: self = .other
        }
    }

    /// Settings, the Library and a call ask for these, not the session.
    var isOutsideSession: Bool {
        switch self {
        case .lead, .server:
            true
        case .capabilities, .switchCapability, .setUpCapability, .checkCapability,
            .connectCapability,
            .memoryInMind,
            .memoryShelves, .memoryPages, .memoryRecent, .memoryChapters, .memoryLearnt,
            .memoryPage, .memoryChange, .models,
            .chooseModel, .voices, .chooseVoice, .forgetVoiceprint, .speech,
            .callStream, .motions, .motion, .motionState, .madePages, .madePage, .madeState,
            .access, .giveFullAccess, .endFullAccess, .share:
            true
        // The Desk's dream and Understanding you have stores of their own, beside the session.
        case .dream, .dreamNow, .dreamTime, .seeDream, .understanding, .answerQuestion,
            .notNowQuestion:
            true
        // The trail goes up from the collector, and Life reads places and people for itself.
        case .locationBatches, .locationPhotos, .location, .forgetLocation, .places, .place,
            .changePlace, .guessPlace, .heat, .placeDay, .dayTrail, .trips, .people, .person,
            .circles,
            .changeCircles, .personPhoto, .lifeSearch, .lifeDays, .goingOn, .aboutYou:
            true
        default: false
        }
    }
}

struct TranscriptError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
