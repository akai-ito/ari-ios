import Foundation
import Observation

/// Everything Ari knows from the server, in one place: each kind of thing kept by its id, filled
/// by reads and kept current by the change stream, and kept on the device as the offline copy.
/// Screens read it directly; nothing else holds server state.
///
/// Each collection is its own observed property, so a screen redraws only for the kinds it reads.
/// A conversation's messages live in their thread's ``ThreadLog``, so a reply streaming into one
/// thread redraws only that thread.
@MainActor
@Observable
public final class Store {
    /// The newest change applied; the stream resumes after it.
    public internal(set) var cursor = 0
    /// When Ari last heard from the server, kept across launches: what it shows is as of then.
    public internal(set) var heardAt: Date?

    public internal(set) var settings: Wire.Settings?
    public internal(set) var access: Wire.Access?
    public internal(set) var pause: Wire.Pause?
    public internal(set) var deskLine: Wire.DeskLine?
    /// The weather where you roughly are, as the server last read it.
    public internal(set) var ambient: Wire.Ambient?
    public internal(set) var handledToday = 0
    public internal(set) var comingUp: [Wire.CalendarItem] = []
    public internal(set) var backup: Wire.Backup?
    public internal(set) var onboarding: Wire.Onboarding?
    /// Kumo's browser: idle, working, needing your hand, or taken over.
    public internal(set) var browser: Wire.BrowserState?
    public internal(set) var circleOrder: [String] = []

    public internal(set) var threads: [String: Wire.Thread] = [:] {
        didSet { threadsRevision &+= 1 }
    }
    /// Moves whenever any thread changes, for what's worked out from all of them.
    public private(set) var threadsRevision = 0
    public internal(set) var cards: [String: Wire.Card] = [:]
    public internal(set) var done: [String: Wire.DoneEntry] = [:]
    public internal(set) var wakeUps: [String: Wire.WakeUp] = [:]
    public internal(set) var issues: [String: Wire.Issue] = [:]
    public internal(set) var devices: [String: Wire.Device] = [:]
    public internal(set) var pages: [String: Wire.PageRef] = [:]
    public internal(set) var attachments: [String: Wire.Attachment] = [:]
    public internal(set) var files: [String: Wire.ShownFile] = [:]
    public internal(set) var motions: [String: Wire.Motion] = [:]
    public internal(set) var made: [String: Wire.Made] = [:]
    /// Each thing in motion and page Kumo made that you've opened, with its content, kept so it
    /// reads offline.
    public internal(set) var motionDetails: [String: Wire.MotionDetail] = [:]
    public internal(set) var madeDetails: [String: Wire.MadeDetail] = [:]
    public internal(set) var tracks: [String: Wire.Track] = [:]
    public internal(set) var questions: [String: Wire.Question] = [:]
    public internal(set) var dreams: [String: Wire.Dream] = [:]
    public internal(set) var capabilities: [String: Wire.Capability] = [:]
    public internal(set) var places: [String: Wire.Place] = [:]
    public internal(set) var visits: [String: Wire.Visit] = [:]
    public internal(set) var shares: [String: Wire.Share] = [:]
    /// Moves whenever an event on the calendars changes, for what shows the calendar to read again.
    public internal(set) var calendarRevision = 0
    /// Moves whenever anything changes, for the offline copy to be written again.
    public internal(set) var revision = 0

    @ObservationIgnored private var logs: [String: ThreadLog] = [:]
    /// The cursor each kind was last read at: a change no newer than its read is already in it.
    @ObservationIgnored var readAt: [Kind: Int] = [:]
    /// The kinds read at least once, observed so a screen waiting for one draws when it comes.
    var readKinds: Set<Kind> = []
    /// Says when the stream asked for everything to be read again.
    @ObservationIgnored var onReset: (() -> Void)?
    /// A read stepped the cursor back: the stream starts again from it.
    @ObservationIgnored var rewound = false

    public init() {}

    /// A thread's conversation, made the first time it's asked for.
    public func log(_ thread: String) -> ThreadLog {
        if let log = logs[thread] { return log }
        let log = ThreadLog(thread: thread)
        logs[thread] = log
        return log
    }

    /// The threads whose conversations are kept, for the offline copy.
    var keptLogs: [ThreadLog] { Array(logs.values) }

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case settings, thread, message, turn, step, ask, done, card
        case deskLine = "desk_line"
        case wakeUp = "wake_up"
        case issue, access, device, pause, page, attachment, file, motion, made
        case track, question, dream, capability, calendar, place, visit
        case circleOrder = "circle_order"
        case share, backup, onboarding, browser, ambient
    }

    // MARK: - Reads

    /// Whether a kind has been read from the server, or the copy, at least once: before then a
    /// screen shows it's waiting rather than empty.
    public func hasRead(_ kind: Kind) -> Bool { readKinds.contains(kind) }

    /// Takes what a read said, at its cursor. A read older than the stream steps the cursor back
    /// to it, for the stream to replay from there: changes replayed in order always end at the
    /// newest values, and those no newer than a kind's read are skipped.
    func read(_ kinds: [Kind], at cursor: Int, _ fill: () -> Void) {
        for kind in kinds where !readKinds.contains(kind) { readKinds.insert(kind) }
        fill()
        for kind in kinds { readAt[kind] = max(readAt[kind] ?? 0, cursor) }
        if self.cursor == 0 || cursor < self.cursor {
            rewound = self.cursor != 0
            self.cursor = cursor
        }
        revision &+= 1
    }

    public func take(_ read: Wire.SettingsRead) {
        self.read([.settings], at: read.cursor) { settings = read.settings }
    }

    public func take(_ read: Wire.ThreadsRead) {
        self.read([.thread], at: read.cursor) {
            threads = Dictionary(read.threads.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.MessagesRead, in thread: String, older: Bool) {
        self.read([.message, .turn, .step, .ask], at: read.cursor) {
            log(thread).take(read, older: older)
        }
    }

    public func take(_ read: Wire.DeskRead) {
        self.read([.deskLine, .card, .wakeUp, .ambient], at: read.cursor) {
            deskLine = read.line
            ambient = read.ambient
            handledToday = read.handled
            comingUp = read.comingUp
            cards = Dictionary(read.waiting.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            for plan in read.plans { wakeUps[plan.id] = plan }
        }
    }

    public func take(_ read: Wire.WakeUpsRead) {
        self.read([.wakeUp], at: read.cursor) {
            wakeUps = Dictionary(read.wakeUps.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.DoneDay) {
        self.read([.done], at: read.cursor) {
            for entry in read.entries { done[entry.id] = entry }
        }
    }

    public func take(_ read: Wire.IssuesRead) {
        self.read([.issue], at: read.cursor) {
            issues = Dictionary(read.issues.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.MotionsRead) {
        self.read([.motion], at: read.cursor) {
            motions = Dictionary(read.motions.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.MadeRead) {
        self.read([.made], at: read.cursor) {
            made = Dictionary(read.made.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.UnderstandingRead) {
        self.read([.track, .question], at: read.cursor) {
            tracks = Dictionary(read.tracks.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            questions = Dictionary(read.questions.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.DreamRead) {
        self.read([.dream], at: read.cursor) {
            if let dream = read.dream { dreams[dream.id] = dream }
        }
    }

    public func take(_ read: Wire.CapabilitiesRead) {
        self.read([.capability], at: read.cursor) {
            capabilities = Dictionary(
                read.capabilities.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    public func take(_ read: Wire.PlacesRead) {
        self.read([.place], at: read.cursor) {
            for place in read.places { places[place.id] = place }
        }
    }

    public func take(_ read: Wire.PagesRead) {
        self.read([.page], at: read.cursor) {
            for page in read.pages { pages[page.address] = page }
        }
    }

    public func take(_ read: Wire.FilesRead) {
        self.read([.file], at: read.cursor) {
            files = Dictionary(read.files.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        }
    }

    /// One thing in motion as its page read it. It reads one thing, not the whole kind, so the
    /// cursor and what was read when stay as they were; an older version never covers a newer.
    public func take(_ detail: Wire.MotionDetail) {
        let id = detail.motion.id
        guard (motionDetails[id]?.motion.version ?? .min) <= detail.motion.version else { return }
        motionDetails[id] = detail
        if (motions[id]?.version ?? .min) <= detail.motion.version { motions[id] = detail.motion }
        revision &+= 1
    }

    /// One page Kumo made, as its page read it: as for a thing in motion.
    public func take(_ detail: Wire.MadeDetail) {
        let id = detail.made.id
        guard (madeDetails[id]?.made.version ?? .min) <= detail.made.version else { return }
        madeDetails[id] = detail
        if (made[id]?.version ?? .min) <= detail.made.version { made[id] = detail.made }
        revision &+= 1
    }

    /// A card as the server answered your answer to it, before the stream says so too.
    public func take(card: Wire.Card) {
        guard cards[card.id] != card else { return }
        cards[card.id] = card
        revision &+= 1
    }

    /// A card that left the Desk with your answer, before the stream says so too.
    public func drop(card id: String) {
        guard cards.removeValue(forKey: id) != nil else { return }
        revision &+= 1
    }

    /// A dream as the server answered: one started now, or one you've seen.
    public func take(dream: Wire.Dream) {
        guard dreams[dream.id] != dream else { return }
        dreams[dream.id] = dream
        revision &+= 1
    }

    /// A question as the server answered your answer to it, unless what's kept is newer.
    public func take(question: Wire.Question) {
        if let known = questions[question.id], known.changedAt > question.changedAt { return }
        guard questions[question.id] != question else { return }
        questions[question.id] = question
        revision &+= 1
    }

    /// One of Kumo's plans as the server answered a change to it.
    public func take(wakeUp: Wire.WakeUp) {
        guard wakeUps[wakeUp.id] != wakeUp else { return }
        wakeUps[wakeUp.id] = wakeUp
        revision &+= 1
    }

    /// One of Kumo's plans you cancelled, or that's run its course.
    public func drop(wakeUp id: String) {
        guard wakeUps.removeValue(forKey: id) != nil else { return }
        revision &+= 1
    }

    /// One of Coming up's items as it is now, such as a block you moved or a guess you answered.
    public func take(item: Wire.CalendarItem) {
        guard let index = comingUp.firstIndex(where: { $0.uid == item.uid }) else { return }
        comingUp[index] = item
        revision &+= 1
    }

    /// One of Coming up's items you removed.
    public func drop(item uid: String) {
        let before = comingUp.count
        comingUp.removeAll { $0.uid == uid }
        if comingUp.count != before { revision &+= 1 }
    }

    /// One of Kumo's done entries as it is now, such as after an Undo.
    public func take(done entry: Wire.DoneEntry) {
        guard done[entry.id] != entry else { return }
        done[entry.id] = entry
        revision &+= 1
    }

    /// A capability as the server answered a change to it.
    public func take(capability: Wire.Capability) {
        guard capabilities[capability.id] != capability else { return }
        capabilities[capability.id] = capability
        revision &+= 1
    }

    /// A thread as the server answered a change to it, before the stream says so too.
    public func take(thread: Wire.Thread) {
        guard threads[thread.id] != thread else { return }
        threads[thread.id] = thread
        revision &+= 1
    }

    public func take(access: Wire.Access) {
        self.access = access
        revision &+= 1
    }

    public func take(backup: Wire.Backup) {
        self.backup = backup
        revision &+= 1
    }

    public func take(onboarding: Wire.Onboarding) {
        self.onboarding = onboarding
        revision &+= 1
    }

    // MARK: - Changes

    /// Applies one change from the stream. A change no newer than what's applied, or than the read
    /// of its kind, is already in.
    func apply(_ change: Wire.Change) {
        guard let id = change.id, id > cursor else {
            if case .reset = change { onReset?() }
            return
        }
        cursor = id
        guard let kind = change.kind, id > readAt[kind] ?? 0 else { return }
        revision &+= 1
        switch change {
        case .settings(let c): settings = c.value
        case .ambient(let c): ambient = c.value
        case .thread(let c): threads[c.key] = c.value
        case .message(.put(let c)): log(c.value.thread).put(c.value)
        case .message(.append(let c)):
            logContaining(message: c.key)?.append(c.key, c.offset, c.text)
        case .message(.unknown): break
        case .turn(let c): log(c.value.thread).put(c.value)
        case .step(let c): log(c.value.thread).put(c.value)
        case .ask(let c): log(c.value.thread).put(c.value)
        case .done(let c): done[c.key] = c.value
        case .card(.put(let c)): cards[c.key] = c.value
        case .card(.delete(let c)): cards[c.key] = nil
        case .card(.unknown): break
        case .deskLine(let c): deskLine = c.value
        case .wakeUp(.put(let c)): wakeUps[c.key] = c.value
        case .wakeUp(.delete(let c)): wakeUps[c.key] = nil
        case .wakeUp(.unknown): break
        case .issue(.put(let c)): issues[c.key] = c.value
        case .issue(.delete(let c)): issues[c.key] = nil
        case .issue(.unknown): break
        case .access(let c): access = c.value
        case .device(.put(let c)): devices[c.key] = c.value
        case .device(.delete(let c)): devices[c.key] = nil
        case .device(.unknown): break
        case .pause(let c): pause = c.value
        case .page(.put(let c)): pages[c.key] = c.value
        case .page(.delete(let c)): pages[c.key] = nil
        case .page(.unknown): break
        case .attachment(.put(let c)): attachments[c.key] = c.value
        case .attachment(.delete(let c)): attachments[c.key] = nil
        case .attachment(.unknown): break
        case .file(let c): files[c.key] = c.value
        case .motion(.put(let c)): motions[c.key] = c.value
        case .motion(.delete(let c)):
            motions[c.key] = nil
            motionDetails[c.key] = nil
        case .motion(.unknown): break
        case .made(.put(let c)): made[c.key] = c.value
        case .made(.delete(let c)):
            made[c.key] = nil
            madeDetails[c.key] = nil
        case .made(.unknown): break
        case .track(let c): tracks[c.key] = c.value
        case .question(let c): questions[c.key] = c.value
        case .dream(let c): dreams[c.key] = c.value
        case .capability(let c): capabilities[c.key] = c.value
        case .calendar: calendarRevision &+= 1
        case .place(let c): places[c.key] = c.value
        case .visit(let c): visits[c.key] = c.value
        case .circles(let c): circleOrder = c.value.circles
        case .share(let c): shares[c.key] = c.value
        case .backup(let c): backup = c.value
        case .onboarding(let c): onboarding = c.value
        case .browser(let c): browser = c.value
        case .reset, .unknown: break
        }
    }

    /// The thread holding a message, among those whose conversations are open.
    public func thread(holding message: String) -> String? {
        logContaining(message: message)?.thread
    }

    private func logContaining(message id: String) -> ThreadLog? {
        logs.values.first { $0.has(message: id) }
    }
}

extension Wire.Change {
    /// The change's position in the stream; a reset has none.
    var id: Int? {
        switch self {
        case .settings(let c): c.id
        case .ambient(let c): c.id
        case .thread(let c): c.id
        case .message(.put(let c)): c.id
        case .message(.append(let c)): c.id
        case .turn(let c): c.id
        case .step(let c): c.id
        case .ask(let c): c.id
        case .done(let c): c.id
        case .card(.put(let c)): c.id
        case .card(.delete(let c)): c.id
        case .deskLine(let c): c.id
        case .wakeUp(.put(let c)): c.id
        case .wakeUp(.delete(let c)): c.id
        case .issue(.put(let c)): c.id
        case .issue(.delete(let c)): c.id
        case .access(let c): c.id
        case .device(.put(let c)): c.id
        case .device(.delete(let c)): c.id
        case .pause(let c): c.id
        case .page(.put(let c)): c.id
        case .page(.delete(let c)): c.id
        case .attachment(.put(let c)): c.id
        case .attachment(.delete(let c)): c.id
        case .file(let c): c.id
        case .motion(.put(let c)): c.id
        case .motion(.delete(let c)): c.id
        case .made(.put(let c)): c.id
        case .made(.delete(let c)): c.id
        case .track(let c): c.id
        case .question(let c): c.id
        case .dream(let c): c.id
        case .capability(let c): c.id
        case .calendar(let c): c.id
        case .place(let c): c.id
        case .visit(let c): c.id
        case .circles(let c): c.id
        case .share(let c): c.id
        case .backup(let c): c.id
        case .onboarding(let c): c.id
        case .browser(let c): c.id
        case .message(.unknown), .card(.unknown), .wakeUp(.unknown), .issue(.unknown),
            .device(.unknown), .page(.unknown), .attachment(.unknown), .motion(.unknown),
            .made(.unknown), .reset, .unknown:
            nil
        }
    }

    var kind: Store.Kind? {
        switch self {
        case .settings: .settings
        case .ambient: .ambient
        case .thread: .thread
        case .message: .message
        case .turn: .turn
        case .step: .step
        case .ask: .ask
        case .done: .done
        case .card: .card
        case .deskLine: .deskLine
        case .wakeUp: .wakeUp
        case .issue: .issue
        case .access: .access
        case .device: .device
        case .pause: .pause
        case .page: .page
        case .attachment: .attachment
        case .file: .file
        case .motion: .motion
        case .made: .made
        case .track: .track
        case .question: .question
        case .dream: .dream
        case .capability: .capability
        case .calendar: .calendar
        case .place: .place
        case .visit: .visit
        case .circles: .circleOrder
        case .share: .share
        case .backup: .backup
        case .onboarding: .onboarding
        case .browser: .browser
        case .reset, .unknown: nil
        }
    }
}

extension Store {
    public func take(browser: Wire.BrowserState) {
        self.browser = browser
        revision &+= 1
    }
}
