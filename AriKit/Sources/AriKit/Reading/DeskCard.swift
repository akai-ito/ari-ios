import Foundation

/// Something waiting on you, as the Desk draws it: the server's card with what its kind is about
/// read out of it once (a draft's mail, an invite's event, the times to check), so a view never
/// digs through the card's open `detail`. A kind Ari doesn't know shows its title and options.
public struct DeskCard: Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: Wire.CardKind
    /// The thing in motion it's about, such as the job search.
    public let motion: String?
    /// When it began waiting, for "since Wed".
    public let at: Date
    /// When Kumo last changed it while it waited, such as rewriting a draft.
    public let changedAt: Date?
    /// When it leaves by itself.
    public let until: Date?
    /// One line, such as "Draft to Tess".
    public let title: String
    /// The buttons to draw, in order. Answering with one sends its label.
    public let options: [Wire.CardOption]
    /// Whether words work as an answer too; for a draft, they ask for a change.
    public let allowsText: Bool
    /// `working` while the box acts on your answer, such as rewriting a draft.
    public let state: Wire.CardState
    /// While it's `working`: the answer you gave, as you gave it.
    public let answer: Wire.CardAnswer?
    public let draft: DraftCard?
    public let invite: InviteCard?
    public let times: TimesCard?
    public let question: QuestionCard?
    public let offer: OfferCard?
    public let commit: CommitCard?

    public init(wire card: Wire.Card) {
        id = card.id
        kind = card.kind
        motion = card.motion
        at = card.at
        changedAt = card.changedAt
        until = card.until
        title = card.title
        options = card.options
        allowsText = card.allowsText
        state = card.state
        answer = card.answer
        let detail = card.detail.map(JSONValue.object)
        draft = card.kind == .draft ? detail.flatMap(DraftCard.init(detail:)) : nil
        invite = card.kind == .invite ? detail.flatMap(InviteCard.init(detail:)) : nil
        commit = card.kind == .commit ? detail.flatMap(CommitCard.init(detail:)) : nil
        times =
            card.kind == .times
            ? TimesCard(purpose: card.purpose ?? card.title, slots: card.slots) : nil
        question = card.kind == .question ? QuestionCard(text: card.text ?? card.title) : nil
        offer =
            card.kind == .offer
            ? OfferCard(text: card.text ?? card.title, capability: detail?["capability"]?.text)
            : nil
    }

    /// A card as given, for samples and tests.
    public init(
        id: String, kind: Wire.CardKind, motion: String? = nil, at: Date, changedAt: Date? = nil,
        until: Date? = nil, title: String, options: [Wire.CardOption] = [],
        allowsText: Bool = false, state: Wire.CardState = .waiting,
        answer: Wire.CardAnswer? = nil, draft: DraftCard? = nil, invite: InviteCard? = nil,
        times: TimesCard? = nil, question: QuestionCard? = nil, offer: OfferCard? = nil,
        commit: CommitCard? = nil
    ) {
        self.id = id
        self.kind = kind
        self.motion = motion
        self.at = at
        self.changedAt = changedAt
        self.until = until
        self.title = title
        self.options = options
        self.allowsText = allowsText
        self.state = state
        self.answer = answer
        self.draft = draft
        self.invite = invite
        self.times = times
        self.question = question
        self.offer = offer
        self.commit = commit
    }

    /// Waiting on you, rather than being acted on.
    public var isWaiting: Bool { state != .working }
}

/// A reply Kumo wrote into your Drafts folder. Kumo never sends it: you open it in Mail and send it
/// yourself, or tell Kumo to.
public struct DraftCard: Sendable, Equatable {
    /// The mail account it's in.
    public let account: String
    public let from: String
    public let to: [String]
    public let cc: [String]?
    public let subject: String
    /// The mail's words in light Markdown, as it is in Drafts.
    public let body: String
    /// Your own signature as plain text, added at the end; absent when there's none.
    public let signature: String?
    /// The files attached, in order.
    public let attachments: [DraftAttachment]?
    /// The draft's own Message-ID, without angle brackets, for opening it in Mail.
    public let messageID: String
    /// The Message-ID of the mail it answers.
    public let inReplyTo: String?

    public init(
        account: String, from: String, to: [String], cc: [String]? = nil, subject: String,
        body: String, signature: String? = nil, attachments: [DraftAttachment]? = nil,
        messageID: String, inReplyTo: String? = nil
    ) {
        self.account = account
        self.from = from
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
        self.signature = signature
        self.attachments = attachments
        self.messageID = messageID
        self.inReplyTo = inReplyTo
    }

    init?(detail: JSONValue) {
        guard let subject = detail["subject"]?.text, let body = detail["body"]?.text else {
            return nil
        }
        let cc = Self.addresses(detail["cc"])
        self.init(
            account: detail["account"]?.text ?? "", from: detail["from"]?.text ?? "",
            to: Self.addresses(detail["to"]), cc: cc.isEmpty ? nil : cc, subject: subject,
            body: body, signature: detail["signature"]?.text,
            attachments: detail["attachments"]?.items.compactMap(DraftAttachment.init(detail:)),
            messageID: (detail["message_id"]?.text ?? "").trimmingCharacters(
                in: CharacterSet(charactersIn: "<>")),
            inReplyTo: detail["in_reply_to"]?.text)
    }

    /// Addresses as a list, or as one header line separated by commas.
    static func addresses(_ value: JSONValue?) -> [String] {
        if let line = value?.text {
            return line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        return value?.items.compactMap(\.text) ?? []
    }
}

/// A picture or file in a draft: its name, and whether it shows in the words or rides along.
public struct DraftAttachment: Sendable, Equatable {
    public let name: String
    public let isImage: Bool
    public let inline: Bool

    public init(name: String, isImage: Bool, inline: Bool) {
        self.name = name
        self.isImage = isImage
        self.inline = inline
    }

    /// A name alone, or the name with its kind and whether it's in the words.
    init?(detail: JSONValue) {
        if let name = detail.text {
            self.init(name: name, isImage: Self.looksLikeImage(name), inline: false)
            return
        }
        guard let name = detail["name"]?.text else { return nil }
        let kind = detail["kind"]?.text
        self.init(
            name: name, isImage: kind.map { $0 == "image" } ?? Self.looksLikeImage(name),
            inline: detail["inline"] == .bool(true))
    }

    static func looksLikeImage(_ name: String) -> Bool {
        let ending = name.split(separator: ".").last?.lowercased() ?? ""
        return ["jpg", "jpeg", "png", "gif", "heic", "webp"].contains(ending)
    }
}

/// An invitation, held on Kumo's calendar until you answer.
public struct InviteCard: Sendable, Equatable {
    public let event: Wire.CalendarItem
    /// Something already at that time.
    public let clash: Wire.CalendarItem?

    public init(event: Wire.CalendarItem, clash: Wire.CalendarItem? = nil) {
        self.event = event
        self.clash = clash
    }

    init?(detail: JSONValue) {
        guard let event = detail["event"].flatMap(Self.item) else { return nil }
        self.init(event: event, clash: detail["clash"].flatMap(Self.item))
    }

    private static func item(_ value: JSONValue) -> Wire.CalendarItem? {
        guard case .object = value, let data = try? Wire.encode(value) else { return nil }
        return try? Wire.decodeNow(Wire.CalendarItem.self, from: data)
    }
}

/// Times to check against your work calendar, which Kumo can't see. You answer with the ones that
/// are clear.
public struct TimesCard: Sendable, Equatable {
    /// What the times are for, such as "A call with Tess".
    public let purpose: String
    public let slots: [Wire.Slot]

    public init(purpose: String, slots: [Wire.Slot]) {
        self.purpose = purpose
        self.slots = slots
    }
}

/// Something Kumo isn't sure about. Its buttons are the card's options.
public struct QuestionCard: Sendable, Equatable {
    public let text: String

    public init(text: String) { self.text = text }
}

/// A capability Kumo offers to switch on, for a need that keeps coming up.
public struct OfferCard: Sendable, Equatable {
    public let text: String
    /// The capability it would switch on.
    public let capability: String?

    public init(text: String, capability: String? = nil) {
        self.text = text
        self.capability = capability
    }
}

/// A free booking or form Kumo has ready on a site, for your one tap: what it would press, and a
/// picture of the page as it stands.
public struct CommitCard: Sendable, Equatable {
    public let site: String
    public let url: String
    public let button: String
    public let summary: String
    public let details: [Detail]?
    public let screenshot: String?
    public let thread: String?

    public struct Detail: Sendable, Equatable {
        public let label: String
        public let value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public init(
        site: String, url: String, button: String, summary: String, details: [Detail]? = nil,
        screenshot: String? = nil, thread: String? = nil
    ) {
        self.site = site
        self.url = url
        self.button = button
        self.summary = summary
        self.details = details
        self.screenshot = screenshot
        self.thread = thread
    }

    init?(detail: JSONValue) {
        guard let site = detail["site"]?.text, let button = detail["button"]?.text else {
            return nil
        }
        self.init(
            site: site, url: detail["url"]?.text ?? "", button: button,
            summary: detail["summary"]?.text ?? "",
            details: detail["details"]?.items.compactMap { item in
                guard let label = item["label"]?.text, let value = item["value"]?.text else {
                    return nil
                }
                return Detail(label: label, value: value)
            },
            screenshot: detail["screenshot"]?.text, thread: detail["thread"]?.text)
    }
}
