import Foundation

/// The store as it's kept on the device: what Ari shows before the server answers, and all it shows
/// while there's no connection. Written a little after things change, off the main thread, and read
/// back at launch, never over newer answers.
struct StoreSnapshot: Codable, Sendable {
    static let version = 1

    var version = StoreSnapshot.version
    var cursor: Int
    /// When Ari last heard from the server, for "Offline · updated 14:02".
    var heardAt: Date?
    var readAt: [String: Int]
    var settings: Wire.Settings?
    var access: Wire.Access?
    var pause: Wire.Pause?
    var deskLine: Wire.DeskLine?
    var ambient: Wire.Ambient?
    var handledToday: Int
    var comingUp: [Wire.CalendarItem]
    var backup: Wire.Backup?
    var onboarding: Wire.Onboarding?
    var circleOrder: [String]
    var threads: [Wire.Thread]
    var cards: [Wire.Card]
    var done: [Wire.DoneEntry]
    var wakeUps: [Wire.WakeUp]
    var issues: [Wire.Issue]
    var pages: [Wire.PageRef]
    var attachments: [Wire.Attachment]
    var files: [Wire.ShownFile]
    var motions: [Wire.Motion]
    var made: [Wire.Made]
    /// Absent in a copy kept before pages were.
    var motionDetails: [Wire.MotionDetail]?
    var madeDetails: [Wire.MadeDetail]?
    var tracks: [Wire.Track]
    var questions: [Wire.Question]
    var dreams: [Wire.Dream]
    var capabilities: [Wire.Capability]
    var places: [Wire.Place]
    var shares: [Wire.Share]
    var logs: [Log]

    struct Log: Codable, Sendable {
        var thread: String
        var messages: [Wire.Message]
        var turns: [Wire.Turn]
        var steps: [Wire.Step]
        var asks: [Wire.Ask]
        var more: Bool
    }
}

/// Where a server's offline copy lives: in Application Support, by server, kept out of backups.
public struct StoreCopy: Sendable {
    let file: URL

    public init(directory: URL) {
        file = directory.appending(path: "store.json")
    }

    /// The copy for a server, beside its other kept files.
    public static func forServer(_ address: ServerAddress) -> StoreCopy? {
        (try? LocalCopy.applicationSupport(for: address)).map { StoreCopy(directory: $0.directory) }
    }

    @concurrent
    func load() async -> StoreSnapshot? {
        guard let data = try? Data(contentsOf: file),
            let snapshot = try? Wire.decodeNow(StoreSnapshot.self, from: data),
            snapshot.version == StoreSnapshot.version
        else { return nil }
        return snapshot
    }

    @concurrent
    func save(_ snapshot: StoreSnapshot) async {
        guard let data = try? Wire.encode(snapshot) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
            try? data.write(
                to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
            try? data.write(to: file, options: .atomic)
        #endif
    }

    func clear() {
        try? FileManager.default.removeItem(at: file)
    }
}

extension Store {
    /// How many of each thread's newest messages the copy keeps.
    static let keptMessages = 200

    func snapshot() -> StoreSnapshot {
        StoreSnapshot(
            cursor: cursor, heardAt: heardAt,
            readAt: Dictionary(
                readAt.map { ($0.key.rawValue, $0.value) }, uniquingKeysWith: { $1 }),
            settings: settings, access: access, pause: pause, deskLine: deskLine, ambient: ambient,
            handledToday: handledToday, comingUp: comingUp, backup: backup, onboarding: onboarding,
            circleOrder: circleOrder, threads: Array(threads.values), cards: Array(cards.values),
            done: Array(done.values), wakeUps: Array(wakeUps.values), issues: Array(issues.values),
            pages: Array(pages.values), attachments: Array(attachments.values),
            files: Array(files.values), motions: Array(motions.values), made: Array(made.values),
            motionDetails: Array(motionDetails.values), madeDetails: Array(madeDetails.values),
            tracks: Array(tracks.values), questions: Array(questions.values),
            dreams: Array(dreams.values), capabilities: Array(capabilities.values),
            places: Array(places.values), shares: Array(shares.values),
            logs: keptLogs.filter(\.loaded).map { log in
                let messages = log.trimmed(to: Self.keptMessages)
                let turnIDs = Set(messages.compactMap(\.turn))
                return StoreSnapshot.Log(
                    thread: log.thread, messages: messages,
                    turns: log.turns.values.filter { turnIDs.contains($0.id) },
                    steps: turnIDs.flatMap { log.steps[$0] ?? [] },
                    asks: Array(log.asks.values),
                    more: log.more || messages.count < log.messages.count)
            })
    }

    /// Puts back a copy, unless the store already holds something newer.
    func restore(_ copy: StoreSnapshot) {
        guard cursor == 0 else { return }
        cursor = copy.cursor
        heardAt = copy.heardAt
        readAt = Dictionary(
            copy.readAt.compactMap { key, value in Kind(rawValue: key).map { ($0, value) } },
            uniquingKeysWith: { $1 })
        readKinds = Set(readAt.keys)
        settings = copy.settings
        access = copy.access
        pause = copy.pause
        deskLine = copy.deskLine
        ambient = copy.ambient
        handledToday = copy.handledToday
        comingUp = copy.comingUp
        backup = copy.backup
        onboarding = copy.onboarding
        circleOrder = copy.circleOrder
        threads = Self.keyed(copy.threads, \.id)
        cards = Self.keyed(copy.cards, \.id)
        done = Self.keyed(copy.done, \.id)
        wakeUps = Self.keyed(copy.wakeUps, \.id)
        issues = Self.keyed(copy.issues, \.id)
        pages = Self.keyed(copy.pages, \.address)
        attachments = Self.keyed(copy.attachments, \.id)
        files = Self.keyed(copy.files, \.id)
        motions = Self.keyed(copy.motions, \.id)
        made = Self.keyed(copy.made, \.id)
        motionDetails = Self.keyed(copy.motionDetails ?? [], \.motion.id)
        madeDetails = Self.keyed(copy.madeDetails ?? [], \.made.id)
        tracks = Self.keyed(copy.tracks, \.id)
        questions = Self.keyed(copy.questions, \.id)
        dreams = Self.keyed(copy.dreams, \.id)
        capabilities = Self.keyed(copy.capabilities, \.id)
        places = Self.keyed(copy.places, \.id)
        shares = Self.keyed(copy.shares, \.id)
        for kept in copy.logs {
            log(kept.thread).take(
                Wire.MessagesRead(
                    messages: kept.messages, turns: kept.turns, steps: kept.steps, more: kept.more,
                    cursor: copy.cursor),
                older: false)
            for ask in kept.asks { log(kept.thread).put(ask) }
        }
        revision &+= 1
    }

    /// Forgets everything, for a stream that asked for a fresh start.
    func clear() {
        cursor = 0
        readAt = [:]
        readKinds = []
        cards = [:]
        wakeUps = [:]
        issues = [:]
        threads = [:]
        revision &+= 1
    }

    static func keyed<Value>(_ values: [Value], _ key: KeyPath<Value, String>) -> [String: Value] {
        Dictionary(values.map { ($0[keyPath: key], $0) }, uniquingKeysWith: { $1 })
    }
}
