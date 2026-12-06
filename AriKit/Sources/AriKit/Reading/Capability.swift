import Foundation

/// A capability as Settings draws it: a domain of your life Kumo knows about, or one of its hands,
/// with what setting it up asks for, read once from the server's capability.
public struct Capability: Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: CapabilityKind
    public let title: String
    public let summary: String
    public let symbol: String?
    public let state: CapabilityState
    public let detail: String?
    public let fields: [SetupField]
    public let hosts: [String]
    public let folders: [String]
    /// Since when it's been as it is.
    public let since: Date?

    public init(
        id: String, kind: CapabilityKind, title: String, summary: String, symbol: String? = nil,
        state: CapabilityState, detail: String? = nil, fields: [SetupField] = [],
        hosts: [String] = [], folders: [String] = [], since: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.summary = summary
        self.symbol = symbol
        self.state = state
        self.detail = detail
        self.fields = fields
        self.hosts = hosts
        self.folders = folders
        self.since = since
    }

    public init(wire capability: Wire.Capability) {
        var fields = capability.fields.map(SetupField.init(wire:))
        if capability.signsIn {
            // Signing in through the provider fills one value of its own, approved with a code.
            fields.insert(
                SetupField(
                    name: "sign_in", label: "Account", kind: .text,
                    set: capability.state == .on || capability.state == .needsYou,
                    connect: SetupField.Connect(kind: .oauthDevice, title: "Sign in")),
                at: 0)
        }
        self.init(
            id: capability.id, kind: CapabilityKind(rawValue: capability.kind.rawValue),
            title: capability.title, summary: capability.summary, symbol: capability.symbol,
            state: CapabilityState(wire: capability.state), detail: capability.detail,
            fields: fields, hosts: capability.hosts, folders: capability.folders,
            since: capability.since)
    }

    /// Whether everything it needs is there.
    public var isSetUp: Bool { fields.allSatisfy { !$0.required || $0.hasValue } }
}

/// Whether a capability is a domain of your life or one of Kumo's hands.
public struct CapabilityKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// A topic of your life, such as Time or Messages, fed by one or more sources.
    public static let domain = CapabilityKind(rawValue: "domain")
    /// A way Kumo acts, such as the Browser.
    public static let hand = CapabilityKind(rawValue: "hand")
    public static let known = [domain, hand]
}

/// Where a capability stands. Ari shows a state it doesn't know as off.
public struct CapabilityState: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let off = CapabilityState(rawValue: "off")
    /// Switched on, but setup is missing something it needs, or it's connecting.
    public static let setup = CapabilityState(rawValue: "setup")
    public static let on = CapabilityState(rawValue: "on")
    /// It stopped working and needs you, with the reason in `detail`.
    public static let needsYou = CapabilityState(rawValue: "needs_you")
    public static let known = [off, setup, on, needsYou]

    init(wire state: Wire.CapabilityState) {
        self = state == .connecting ? .setup : CapabilityState(rawValue: state.rawValue)
    }
}

/// One thing setting up a capability asks for.
public struct SetupField: Sendable, Equatable, Identifiable {
    public let name: String
    public let label: String
    public let kind: SetupFieldKind
    public let help: String?
    public let placeholder: String?
    public let required: Bool
    public let options: [Option]
    public let value: SetupValue?
    /// A value is saved on the server; a password is never sent back.
    public let set: Bool
    public let connect: Connect?

    public var id: String { name }

    public struct Connect: Sendable, Equatable {
        public let kind: ConnectKind
        public let title: String
        public let url: URL?

        public init(kind: ConnectKind, title: String, url: URL? = nil) {
            self.kind = kind
            self.title = title
            self.url = url
        }
    }

    public struct Option: Sendable, Equatable {
        public let value: String
        public let label: String

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    public init(
        name: String, label: String, kind: SetupFieldKind, help: String? = nil,
        placeholder: String? = nil, required: Bool = true, options: [Option] = [],
        value: SetupValue? = nil, set: Bool = false, connect: Connect? = nil
    ) {
        self.name = name
        self.label = label
        self.kind = kind
        self.help = help
        self.placeholder = placeholder
        self.required = required
        self.options = options
        self.value = value
        self.set = set
        self.connect = connect
    }

    init(wire field: Wire.SetupField) {
        self.init(
            name: field.key, label: field.label,
            kind: field.secret ? .secret : SetupFieldKind(rawValue: field.kind.rawValue),
            help: field.help, placeholder: field.placeholder, required: !field.optional,
            options: field.options.map { Option(value: $0.value, label: $0.label) },
            value: field.value.map(SetupValue.text), set: field.set)
    }

    public var hasValue: Bool {
        if kind == .secret || connect?.kind == .oauthDevice { return set }
        switch value {
        case .text(let text): return !text.isEmpty
        case .toggle: return true
        case nil: return kind == .toggle || set
        }
    }
}

public struct ConnectKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let oauthDevice = ConnectKind(rawValue: "oauth_device")
    public static let link = ConnectKind(rawValue: "link")
    public static let known = [oauthDevice, link]
}

public struct SetupFieldKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let text = SetupFieldKind(rawValue: "text")
    /// A password or key: written once, never shown again.
    public static let secret = SetupFieldKind(rawValue: "secret")
    public static let toggle = SetupFieldKind(rawValue: "toggle")
    public static let choice = SetupFieldKind(rawValue: "choice")
    /// A folder on the server it may read.
    public static let folder = SetupFieldKind(rawValue: "folder")
    public static let known = [text, secret, toggle, choice, folder]
}

/// A value you give in setup: words, or on or off.
public enum SetupValue: Sendable, Equatable, Hashable {
    case text(String)
    case toggle(Bool)

    /// As the server takes it: words.
    public var words: String {
        switch self {
        case .text(let text): text
        case .toggle(let on): on ? "true" : "false"
        }
    }
}

/// Signing in through the provider: a code to approve on its page.
public struct CapabilityConnection: Sendable, Equatable {
    public let code: String
    public let url: URL
    public let expiresAt: Date
}

/// What *Test connection* found: the problem, or, when the values work, what they reached.
public struct CheckResult: Sendable, Equatable {
    public let problem: String?
    public let summary: String?

    public init(problem: String? = nil, summary: String? = nil) {
        self.problem = problem
        self.summary = summary
    }

    /// The values work.
    public var ok: Bool { problem == nil }
}
