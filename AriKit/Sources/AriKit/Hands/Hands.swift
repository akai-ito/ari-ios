import Foundation
import Observation

/// Where Kumo's hands reach the server: taking the page, handing it back, and the live view. The
/// app uses ``Ito``; tests stand in for it.
public protocol HandsBackend: Sendable {
    func takeOver() async throws(ItoProblem) -> Wire.BrowserState
    func handBack() async throws(ItoProblem) -> Wire.BrowserState
    func stopTask() async throws(ItoProblem) -> Wire.BrowserState
    func openStream() -> any WebSocketChannel
}

extension Ito: HandsBackend {
    public func takeOver() async throws(ItoProblem) -> Wire.BrowserState {
        try await takeOverBrowser()
    }

    public func handBack() async throws(ItoProblem) -> Wire.BrowserState {
        try await handBackBrowser()
    }

    public func stopTask() async throws(ItoProblem) -> Wire.BrowserState {
        try await stopBrowserTask()
    }

    public func openStream() -> any WebSocketChannel { browserStream() }
}

/// What a browsing task's line says, at the end of the thread it lives in, as one live step whose
/// words change in place.
public struct LiveLine: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Kumo at work: tap to watch.
        case browsing
        /// Kumo needs your hand: tap to take over.
        case needsYou
        /// You hold the page: tap to go back to it.
        case yours
    }

    public let kind: Kind
    /// The line's words: "On tablewise.example · choosing Sat 19:30".
    public let text: String
    /// What a tap does, under the words: "Tap to watch".
    public let hint: String

    /// The line for `browser`; `nil` while it's idle. `resumed` once Kumo has the page back after
    /// you had it, so it reads "Back on it".
    public init?(_ browser: Wire.BrowserState, resumed: Bool = false) {
        let site = Self.site(browser.site)
        switch BrowserPhase(browser) {
        case .browsing:
            kind = .browsing
            let lead = resumed ? "Back on it" : site.map { "On \($0)" }
            text = [lead ?? "Browsing", browser.step].compactMap(\.self).joined(separator: " · ")
            hint = "Tap to watch"
        case .needsYou:
            kind = .needsYou
            text = browser.why ?? "Needs your hand" + (site.map { " on \($0)" } ?? "")
            hint = "Tap to take over"
        case .yours:
            kind = .yours
            text = "You have the page" + (site.map { " on \($0)" } ?? "")
            hint = "Tap to go back to it"
        case .idle:
            return nil
        }
    }

    /// The site as a line says it: the server gives the page's address, and the line wants
    /// "tablewise.example".
    public static func site(_ address: String?) -> String? {
        guard let address, !address.isEmpty else { return nil }
        guard let host = URL(string: address)?.host(), !host.isEmpty else { return address }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// Kumo's hands, as Ari follows them: what the browser is doing, its line where its task lives,
/// the live view while something shows it, and a takeover while you hold the page. It follows the
/// browser's state in the store, as the change stream keeps it.
@MainActor
@Observable
public final class Hands {
    /// What Kumo's browser is doing, as the store last had it.
    public private(set) var browser = Wire.BrowserState(state: "idle")
    /// Whether Kumo has the page back after you had it, for "Back on it".
    public private(set) var resumed = false
    /// The takeover, while you hold the page or are asking for it.
    public private(set) var takeover: Takeover?
    /// Whether the takeover's screen is up. Leaving it with you hides it and keeps the page.
    public private(set) var showsTakeover = false
    /// The live view, while anything on screen watches it.
    public private(set) var stream: BrowserStream?

    public var phase: BrowserPhase { BrowserPhase(browser) }

    @ObservationIgnored private let backend: any HandsBackend
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let makeStream: (any HandsBackend) -> BrowserStream
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var closing: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    /// The thread you last handed the page back in: the server goes idle until Kumo acts again,
    /// so its next step there is it back on it.
    @ObservationIgnored private var handedBackIn: String?
    /// You stopped the task: Kumo isn't woken, so its next step isn't it back on this one.
    @ObservationIgnored private var stopped = false

    public init(
        backend: any HandsBackend, store: Store,
        makeStream: ((any HandsBackend) -> BrowserStream)? = nil
    ) {
        self.backend = backend
        self.store = store
        self.makeStream =
            makeStream ?? { backend in BrowserStream(connect: { backend.openStream() }) }
        following = Task { [weak self, store] in
            for await browser in Observations({ @MainActor in store.browser }) {
                guard let self else { return }
                self.follow(browser ?? Wire.BrowserState(state: "idle"))
            }
        }
    }

    // MARK: - Following

    /// The browser's state, as the store has it.
    func follow(_ next: Wire.BrowserState) {
        let before = phase
        let after = BrowserPhase(next)
        if before == .yours, after != .yours {
            // Handed back, here or from another device; Kumo carries on in its thread.
            handedBackIn = stopped ? nil : browser.thread
            resumed = after == .browsing
            stream?.forgetFocus()
        } else if after == .browsing, handedBackIn != nil {
            resumed = next.thread == handedBackIn
            handedBackIn = nil
        } else if after == .needsYou || (before == .browsing && after == .idle) {
            resumed = false
            handedBackIn = nil
        }
        if after == .idle { stopped = false }
        browser = next
        takeover?.observed(next)
    }

    /// The task's line in `thread`, or in the main chat with "main".
    public func line(in thread: String) -> LiveLine? {
        guard browser.thread == thread else { return nil }
        return LiveLine(browser, resumed: resumed)
    }

    // MARK: - The live view

    /// Something on screen shows the page: the live view opens, shared by all that show it.
    @discardableResult
    public func watch() -> BrowserStream {
        watchers += 1
        closing?.cancel()
        closing = nil
        if let stream { return stream }
        let stream = makeStream(backend)
        stream.start()
        self.stream = stream
        return stream
    }

    /// It's gone from the screen; the live view closes a moment after the last one goes, so
    /// moving from the line to the takeover keeps the picture.
    public func unwatch() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        closing?.cancel()
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self, self.watchers == 0 else { return }
            self.stream?.close()
            self.stream = nil
        }
    }

    // MARK: - Taking over

    /// You take the page: the takeover's screen comes up, and the server is asked. Coming back to
    /// a page you already hold shows it again.
    public func takeOver() async {
        showsTakeover = true
        if let takeover, !takeover.isOver { return }
        takeover = Takeover(
            need: browser.need.map(BrowserNeedKind.init(rawValue:)), why: browser.why,
            thread: browser.thread)
        // Already yours, such as from another device: there's nothing to ask the server for.
        guard phase != .yours else {
            self.takeover?.observed(browser)
            return
        }
        do throws(ItoProblem) {
            let answer = try await backend.takeOver()
            self.takeover?.took(answer)
            // An answer that isn't yours yet is older than the change on its way.
            if BrowserPhase(answer) == .yours { store.take(browser: answer) }
        } catch {
            self.takeover?.couldNotTake(error.title)
        }
    }

    /// Hand back to Kumo, who carries on in the thread that asked you.
    public func handBack() async {
        guard takeover?.handBack() == true else {
            if takeover?.isOver == true { close() }
            return
        }
        do throws(ItoProblem) {
            let answer = try await backend.handBack()
            takeover?.handedBack()
            // An answer that isn't idle yet is older than the change on its way.
            if BrowserPhase(answer) == .idle { store.take(browser: answer) }
            close()
        } catch {
            takeover?.couldNotHandBack(error.title)
        }
    }

    /// Stop the task: nothing more of it is done, the takeover ends without waking Kumo, and the
    /// page stays as it is, unpressed.
    public func stopTask() async {
        _ = takeover?.stop()
        stopped = true
        do throws(ItoProblem) {
            let answer = try await backend.stopTask()
            if BrowserPhase(answer) == .idle { store.take(browser: answer) }
            close()
        } catch {
            stopped = false
            takeover?.couldNotStop(error.title)
        }
    }

    /// Leave it with you for now: the screen goes, and the page stays yours until you come back
    /// or hand it back.
    public func leave() {
        showsTakeover = false
        if takeover?.isOver == true { takeover = nil }
    }

    /// Closes the screen once the takeover is over.
    public func close() {
        showsTakeover = false
        takeover = nil
    }

    /// What you did to the page; it goes only while you hold it.
    public func send(_ input: BrowserInput) {
        guard takeover?.acceptsInput == true else { return }
        stream?.send(input)
    }
}
