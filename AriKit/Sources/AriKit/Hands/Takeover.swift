import Foundation

/// Where Kumo's browser stands, read from the server's state: `working`, `needs_you` and
/// `taken`; `idle`, `off` and any Ari doesn't know have nothing to show.
public enum BrowserPhase: Sendable, Equatable {
    case idle
    /// Kumo at work on a page.
    case browsing
    /// Kumo needs your hand.
    case needsYou
    /// You hold the page.
    case yours

    public init(_ browser: Wire.BrowserState?) {
        self =
            switch browser?.state {
            case "working": .browsing
            case "needs_you": .needsYou
            case "taken": .yours
            default: .idle
            }
    }
}

/// A takeover, from asking for the page to handing it back. Only while you hold it does what you do
/// reach the page; the server's state has the last word on whether you do, since the page can be
/// handed back from another of your devices.
public struct Takeover: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Asked the server for the page.
        case taking
        /// The page is yours: taps, keys and text reach it.
        case holding
        case handingBack
        /// Asked the server to stop the task.
        case stopping
        /// Back with Kumo, who carries on in the thread that asked you.
        case handedBack
        /// The page went back to Kumo without you handing it back here, such as from another
        /// device, or the browser stopped.
        case lost(String)
        /// The server wouldn't give you the page.
        case failed(String)
    }

    public private(set) var phase = Phase.taking
    /// What Kumo asked your hand for, when it did.
    public private(set) var need: BrowserNeedKind?
    /// Kumo's line saying what for.
    public private(set) var why: String?
    /// The thread the task lives in.
    public private(set) var thread: String?
    /// Hand back didn't go through, with why; you still hold the page.
    public private(set) var problem: String?

    public init(need: BrowserNeedKind? = nil, why: String? = nil, thread: String? = nil) {
        self.need = need
        self.why = why
        self.thread = thread
    }

    /// Whether what you do reaches the page.
    public var acceptsInput: Bool { phase == .holding }

    /// Whether the takeover is over, one way or another.
    public var isOver: Bool {
        switch phase {
        case .handedBack, .lost, .failed: true
        default: false
        }
    }

    /// The server's answer to taking over. One that doesn't say the page is yours yet stays
    /// taking: the server says so in a change that can land just after its answer.
    public mutating func took(_ browser: Wire.BrowserState) {
        guard phase == .taking, BrowserPhase(browser) == .yours else { return }
        phase = .holding
        keep(browser)
    }

    public mutating func couldNotTake(_ message: String) {
        guard phase == .taking else { return }
        phase = .failed(message)
    }

    /// The browser's state, as the store has it.
    public mutating func observed(_ browser: Wire.BrowserState) {
        switch (phase, BrowserPhase(browser)) {
        case (.taking, .yours), (.holding, .yours):
            phase = .holding
            keep(browser)
        case (.holding, _) where browser.state == "off":
            phase = .lost("\(LeadName.current)'s browser stopped.")
        case (.holding, _):
            phase = .lost("The page went back to \(LeadName.current).")
        default:
            break
        }
    }

    /// You handed it back; returns whether to tell the server.
    public mutating func handBack() -> Bool {
        guard phase == .holding else { return false }
        phase = .handingBack
        problem = nil
        return true
    }

    public mutating func handedBack() {
        guard phase == .handingBack else { return }
        phase = .handedBack
    }

    /// Hand back didn't reach the server: you still hold the page.
    public mutating func couldNotHandBack(_ message: String) {
        guard phase == .handingBack else { return }
        phase = .holding
        problem = message
    }

    /// You stopped the task; returns whether to tell the server.
    public mutating func stop() -> Bool {
        guard phase == .holding else { return false }
        phase = .stopping
        problem = nil
        return true
    }

    /// Stop the task didn't reach the server: you still hold the page.
    public mutating func couldNotStop(_ message: String) {
        if phase == .stopping { phase = .holding }
        problem = message
    }

    private mutating func keep(_ browser: Wire.BrowserState) {
        if let need = browser.need { self.need = BrowserNeedKind(rawValue: need) }
        if let why = browser.why { self.why = why }
        if let thread = browser.thread { self.thread = thread }
    }
}
