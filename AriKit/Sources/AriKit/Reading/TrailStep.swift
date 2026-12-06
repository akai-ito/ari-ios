import Foundation

/// One thing the agent did while working on a turn: thinking, a web search, a command, an edit, a
/// tool, a plan, a wait. Its title is plain words written by the server, safe to show as it is; the
/// other fields carry the specifics exactly as the agent used them, and a step has those of its kind.
/// Every step event carries the whole step as it now stands.
public struct TrailStep: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    /// The turn it belongs to.
    public var turn: String
    public var kind: Wire.StepKind
    /// Present tense while it runs ("Reading notes.md"), past tense once it has ended.
    public var title: String
    /// When it began.
    public var at: Date
    /// Where it sits in the conversation, in one order with the messages.
    public var position: Int
    public var endedAt: Date?
    /// How it ended; `nil` while it runs.
    public var outcome: Wire.Outcome?
    public var durationMs: Int?
    /// When it failed, what went wrong, in the tool's or command's own words.
    public var detail: String?

    // thinking
    /// The heading the model gave its reasoning.
    public var heading: String?
    /// The model's summary of its reasoning, in Markdown, as far as it has been written.
    public var summary: String?
    // web_search
    public var query: String?
    public var queries: [String]?
    /// The page opened, or searched within.
    public var url: String?
    /// The words looked for on a page.
    public var pattern: String?
    public var results: [SearchResult]?
    // command
    /// The command line, exactly as run.
    public var command: String?
    public var cwd: String?
    public var actions: [Action]?
    public var exitCode: Int?
    /// The end of what it printed, at most the last 2 KB, once it has ended.
    public var output: String?
    // file_change
    public var files: [FileChange]?
    // tool
    /// The capability the tool belongs to, such as a server's name.
    public var capability: String?
    public var operation: String?
    /// The arguments it was called with, as JSON text. Ito's own tools leave them out: their title
    /// and mails say what they did.
    public var arguments: String?
    /// What it did in a word or two, counted in a run of steps like it ("binned").
    public var tally: String?
    /// How a run of steps of the same operation reads as one line, with `{count}` for how many.
    public var runTitle: RunTitle?
    /// The mails it read, found or moved, so it opens onto them rather than their ids.
    public var mails: [Mail]?
    // plan
    public var explanation: String?
    public var items: [PlanItem]?
    // wait
    public var waitMs: Int?
    // image_view
    /// The image looked at.
    public var path: String?
    // memory
    /// What memory did: the pages used in this reply, a page updated, or the journal added to.
    public var memoryAction: MemoryAction?
    /// The pages it used or updated, without their words.
    public var pages: [PageSummary]?
    /// For an update, the change to fetch when you open it.
    public var change: String?
    // motion
    /// The thing in motion Ari started or changed, for `memoryAction` started, updated or finished.
    public var motion: String?
    /// The thing's version after the change.
    public var version: Int?
    /// Ari's note on the change, such as "Booked the Uffizi, 8:15 Saturday"; for a tool, why, such
    /// as the reason a mail was binned.
    public var note: String?
    // handoff
    /// A time Kumo's browser needed your hand, and how the page came back once it did.
    public var handoff: HandoffFacts?
    // commit
    /// How a one-tap card you answered went, and the site's reference once Kumo read it.
    public var commit: CommitFacts?

    /// A time Kumo's browser needed your hand, as the trail keeps it.
    public struct HandoffFacts: Hashable, Sendable, Decodable {
        /// What Kumo asked your hand for; `nil` when you took the page over unasked.
        public var need: BrowserNeedKind?
        public var why: String?
        public var site: String
        /// How the page came back: `handed_back`, `lapsed` or `stopped`; `nil` while it hasn't.
        public var answer: String?
        public var answeredAt: Date?

        public init(
            need: BrowserNeedKind? = nil, why: String? = nil, site: String, answer: String? = nil,
            answeredAt: Date? = nil
        ) {
            self.need = need
            self.why = why
            self.site = site
            self.answer = answer
            self.answeredAt = answeredAt
        }

        enum CodingKeys: String, CodingKey {
            case need, why, site, answer
            case answeredAt = "answered_at"
        }
    }

    /// How a one-tap card settled: `done`, `uncertain`, `failed`, `changed`, `declined` or
    /// `refused`, with the site's reference once Kumo read it on the confirmation.
    public struct CommitFacts: Hashable, Sendable, Decodable {
        public var card: String
        public var title: String
        public var verb: String
        public var outcome: String
        public var answer: String?
        public var reference: String?

        public init(
            card: String, title: String, verb: String, outcome: String, answer: String? = nil,
            reference: String? = nil
        ) {
            self.card = card
            self.title = title
            self.verb = verb
            self.outcome = outcome
            self.answer = answer
            self.reference = reference
        }
    }

    /// A run's line, with `{count}` for how many: present while one runs, past once they're over.
    public struct RunTitle: Hashable, Sendable, Codable {
        public var present: String
        public var past: String

        /// The line for this many steps, in the tense they're in.
        public func line(count: Int, running: Bool) -> String {
            (running ? present : past).replacingOccurrences(of: "{count}", with: String(count))
        }
    }

    /// A mail a step was about: who sent it, its subject and date, and for one it read, its words.
    public struct Mail: Hashable, Sendable, Codable {
        public var from: String
        public var subject: String
        public var date: Date
        /// The mail as plain text, for a mail the step read.
        public var text: String?
        /// The text stops short of the whole mail.
        public var cut: Bool?
    }

    public struct SearchResult: Hashable, Sendable, Codable {
        public var title: String?
        public var url: String
    }

    public struct Action: Hashable, Sendable, Codable {
        public var type: ActionType
        public var path: String?
        public var query: String?
    }

    public struct FileChange: Hashable, Sendable, Codable {
        public var path: String
        public var change: FileChangeKind
        /// For a moved file, where it was.
        public var from: String?
        public var linesAdded: Int?
        public var linesRemoved: Int?

        enum CodingKeys: String, CodingKey {
            case path, change, from
            case linesAdded = "lines_added"
            case linesRemoved = "lines_removed"
        }
    }

    public struct PlanItem: Hashable, Sendable, Codable {
        public var text: String
        public var state: PlanItemState
    }

    /// A step as it begins, for tests and previews; set the kind's fields afterwards.
    public init(
        id: String, turn: String, kind: Wire.StepKind, title: String, at: Date, position: Int
    ) {
        self.id = id
        self.turn = turn
        self.kind = kind
        self.title = title
        self.at = at
        self.position = position
    }

    enum CodingKeys: String, CodingKey {
        case id, turn, kind, title, at, position, outcome, detail
        case heading, summary, query, queries, url, pattern, results
        case command, cwd, actions, output, files, capability, operation, arguments
        case explanation, items, path, pages, change, motion, version, note, tally, mails
        case handoff, commit
        case runTitle = "run_title"
        case memoryAction = "action"
        case endedAt = "ended_at"
        case durationMs = "duration_ms"
        case exitCode = "exit_code"
        case waitMs = "wait_ms"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        turn = try c.decode(String.self, forKey: .turn)
        kind = try c.decode(Wire.StepKind.self, forKey: .kind)
        title = try c.decode(String.self, forKey: .title)
        at = try c.decode(Date.self, forKey: .at)
        position = try c.decode(Int.self, forKey: .position)
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        outcome = try c.decodeIfPresent(Wire.Outcome.self, forKey: .outcome)
        durationMs = try c.decodeIfPresent(Int.self, forKey: .durationMs)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        heading = try c.decodeIfPresent(String.self, forKey: .heading)
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        query = try c.decodeIfPresent(String.self, forKey: .query)
        queries = try c.decodeIfPresent([String].self, forKey: .queries)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        pattern = try c.decodeIfPresent(String.self, forKey: .pattern)
        results = try c.decodeIfPresent([SearchResult].self, forKey: .results)
        command = try c.decodeIfPresent(String.self, forKey: .command)
        cwd = try c.decodeIfPresent(String.self, forKey: .cwd)
        actions = try c.decodeIfPresent([Action].self, forKey: .actions)
        exitCode = try c.decodeIfPresent(Int.self, forKey: .exitCode)
        output = try c.decodeIfPresent(String.self, forKey: .output)
        files = try c.decodeIfPresent([FileChange].self, forKey: .files)
        capability = try c.decodeIfPresent(String.self, forKey: .capability)
        operation = try c.decodeIfPresent(String.self, forKey: .operation)
        arguments = try c.decodeIfPresent(AnyJSON.self, forKey: .arguments)?.text
        explanation = try c.decodeIfPresent(String.self, forKey: .explanation)
        items = try c.decodeIfPresent([PlanItem].self, forKey: .items)
        waitMs = try c.decodeIfPresent(Int.self, forKey: .waitMs)
        path = try c.decodeIfPresent(String.self, forKey: .path)
        memoryAction = try c.decodeIfPresent(MemoryAction.self, forKey: .memoryAction)
        pages = try c.decodeIfPresent([PageSummary].self, forKey: .pages)
        change = try c.decodeIfPresent(String.self, forKey: .change)
        motion = try c.decodeIfPresent(String.self, forKey: .motion)
        version = try c.decodeIfPresent(Int.self, forKey: .version)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        handoff = try c.decodeIfPresent(HandoffFacts.self, forKey: .handoff)
        commit = try c.decodeIfPresent(CommitFacts.self, forKey: .commit)
        tally = try c.decodeIfPresent(String.self, forKey: .tally)
        runTitle = try c.decodeIfPresent(RunTitle.self, forKey: .runTitle)
        mails = try c.decodeIfPresent([Mail].self, forKey: .mails)
    }
}

extension TrailStep {
    /// The step as the server sends it, for the copy of the conversation Ari keeps on the device.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(turn, forKey: .turn)
        try c.encode(kind, forKey: .kind)
        try c.encode(title, forKey: .title)
        try c.encode(at, forKey: .at)
        try c.encode(position, forKey: .position)
        try c.encodeIfPresent(endedAt, forKey: .endedAt)
        try c.encodeIfPresent(outcome, forKey: .outcome)
        try c.encodeIfPresent(durationMs, forKey: .durationMs)
        try c.encodeIfPresent(detail, forKey: .detail)
        try c.encodeIfPresent(heading, forKey: .heading)
        try c.encodeIfPresent(summary, forKey: .summary)
        try c.encodeIfPresent(query, forKey: .query)
        try c.encodeIfPresent(queries, forKey: .queries)
        try c.encodeIfPresent(url, forKey: .url)
        try c.encodeIfPresent(pattern, forKey: .pattern)
        try c.encodeIfPresent(results, forKey: .results)
        try c.encodeIfPresent(command, forKey: .command)
        try c.encodeIfPresent(cwd, forKey: .cwd)
        try c.encodeIfPresent(actions, forKey: .actions)
        try c.encodeIfPresent(exitCode, forKey: .exitCode)
        try c.encodeIfPresent(output, forKey: .output)
        try c.encodeIfPresent(files, forKey: .files)
        try c.encodeIfPresent(capability, forKey: .capability)
        try c.encodeIfPresent(operation, forKey: .operation)
        // The arguments came as JSON and are kept as its text: they go back as the JSON.
        if let arguments {
            try c.encode(
                (try? JSONDecoder().decode(AnyJSON.self, from: Data(arguments.utf8)))
                    ?? .string(arguments), forKey: .arguments)
        }
        try c.encodeIfPresent(explanation, forKey: .explanation)
        try c.encodeIfPresent(items, forKey: .items)
        try c.encodeIfPresent(waitMs, forKey: .waitMs)
        try c.encodeIfPresent(path, forKey: .path)
        try c.encodeIfPresent(memoryAction, forKey: .memoryAction)
        try c.encodeIfPresent(pages, forKey: .pages)
        try c.encodeIfPresent(change, forKey: .change)
        try c.encodeIfPresent(motion, forKey: .motion)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(tally, forKey: .tally)
        try c.encodeIfPresent(runTitle, forKey: .runTitle)
        try c.encodeIfPresent(mails, forKey: .mails)
    }
}

/// Any JSON value, read only to be shown again as text.
private enum AnyJSON: Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([AnyJSON])
    case object([String: AnyJSON])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([AnyJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: AnyJSON].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value):
            if value == value.rounded(), abs(value) < 1e15 {
                try container.encode(Int64(value))
            } else {
                try container.encode(value)
            }
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// Pretty-printed, keys sorted, slashes left alone.
    var text: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

/// What Kumo needs your hand for. A kind Ari doesn't know counts as `other`.
public struct BrowserNeedKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// To sign in.
    public static let login = BrowserNeedKind(rawValue: "login")
    /// A two-factor code.
    public static let code = BrowserNeedKind(rawValue: "code")
    public static let captcha = BrowserNeedKind(rawValue: "captcha")
    /// To press the site's own pay button yourself.
    public static let payment = BrowserNeedKind(rawValue: "payment")
    public static let other = BrowserNeedKind(rawValue: "other")
    public static let known = [login, code, captcha, payment, other]

    public var shown: BrowserNeedKind { isKnown ? self : .other }
}

/// A page named without its words: a row in a list, or a page on a memory step, where
/// `changedAt` is absent.
public struct PageSummary: Sendable, Hashable, Identifiable, Codable {
    public let address: String
    public let title: String
    /// What the page is now, in a line: a journal day's headline, who someone is to you.
    public let gist: String?
    /// People pages only: who they are to you, in Ari's words, such as `family` or `work`, the
    /// same words across people, so they group.
    public let circle: String?
    public let changedAt: Date?

    public var id: String { address }

    public init(
        address: String, title: String, gist: String? = nil, circle: String? = nil,
        changedAt: Date? = nil
    ) {
        self.address = address
        self.title = title
        self.gist = gist
        self.circle = circle
        self.changedAt = changedAt
    }

    enum CodingKeys: String, CodingKey {
        case address, title, gist, circle
        case changedAt = "changed_at"
    }
}

/// What a memory step did. Ari shows one it doesn't know by its title alone.
public struct MemoryAction: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// The pages Ari pulled into this reply, other than the three always in mind.
    public static let used = MemoryAction(rawValue: "used")
    /// A page Ari wrote, rewrote or deleted.
    public static let updated = MemoryAction(rawValue: "updated")
    /// Something added to today's journal.
    public static let journaled = MemoryAction(rawValue: "journaled")
    /// A thing in motion Ari started.
    public static let started = MemoryAction(rawValue: "started")
    /// A thing in motion Ari finished.
    public static let finished = MemoryAction(rawValue: "finished")
    /// An earlier version of a thing in motion, brought back.
    public static let restored = MemoryAction(rawValue: "restored")
    /// A thing in motion you let Ari forget.
    public static let forgotten = MemoryAction(rawValue: "forgotten")
    public static let known = [used, updated, journaled, started, finished, restored, forgotten]
}

/// What a command did, as far as the engine could tell. For one Ari doesn't know, treat it as run.
public struct ActionType: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let read = ActionType(rawValue: "read")
    public static let search = ActionType(rawValue: "search")
    public static let list = ActionType(rawValue: "list")
    public static let run = ActionType(rawValue: "run")
    public static let known = [read, search, list, run]
}

/// How a file changed. For one Ari doesn't know, treat it as modified.
public struct FileChangeKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let added = FileChangeKind(rawValue: "added")
    public static let modified = FileChangeKind(rawValue: "modified")
    public static let deleted = FileChangeKind(rawValue: "deleted")
    public static let moved = FileChangeKind(rawValue: "moved")
    public static let known = [added, modified, deleted, moved]
}

/// Where a plan's item stands. For one Ari doesn't know, treat it as pending.
public struct PlanItemState: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let pending = PlanItemState(rawValue: "pending")
    public static let inProgress = PlanItemState(rawValue: "in_progress")
    public static let done = PlanItemState(rawValue: "done")
    public static let known = [pending, inProgress, done]
}

extension TrailStep {
    /// A step as the server sends it, with whatever it knows of it in `facts` read by main's
    /// names: the command and its actions, a search's query, the files changed, and the rest.
    public init(wire step: Wire.Step) {
        var fields: [String: JSONValue] = step.facts
        fields["id"] = .string(step.id)
        fields["turn"] = .string(step.turn)
        fields["kind"] = .string(step.kind.rawValue)
        fields["title"] = .string(step.title)
        fields["at"] = .string(Wire.moment(step.at))
        fields["position"] = .number(Double(step.position))
        if let detail = step.detail { fields["detail"] = .string(detail) }
        if step.state != .running {
            fields["outcome"] = .string(step.state == .failed ? "failed" : "completed")
        }
        let data = (try? Wire.encode(JSONValue.object(fields))) ?? Data()
        self =
            (try? Wire.decodeNow(TrailStep.self, from: data))
            ?? TrailStep(
                id: step.id, turn: step.turn, kind: step.kind, title: step.title, at: step.at,
                position: step.position)
    }
}

extension Wire.StepKind {
    /// Kumo read or changed pages of memory.
    public static let memory = Wire.StepKind(rawValue: "memory")
    /// Kumo started or moved a thing in motion.
    public static let motion = Wire.StepKind(rawValue: "motion")
}
