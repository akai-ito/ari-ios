import Foundation
import Observation

/// Keeps the ``Store`` current: puts back the offline copy at launch, reads what's on screen
/// first and the rest after, then follows the change stream from the store's cursor. Reconnects
/// with backoff when the connection drops, stops while Ari is in the background, and sends what
/// you wrote offline once it can.
@MainActor
@Observable
public final class Sync {
    public enum Link: Equatable, Sendable {
        /// Opening, or reading for the first time.
        case connecting
        /// Following the server: what's shown is current.
        case live
        /// No connection; what's shown is the offline copy, with why.
        case offline(String)
        /// The server turned the token away: pair again.
        case needsPairing
    }

    public private(set) var link: Link = .connecting
    /// Messages sent but not taken by the server yet, oldest first.
    public private(set) var sending: [Wire.NewMessage] = []
    /// Messages the server refused, by id, with why.
    public private(set) var refused: [String: String] = [:]

    public let store: Store
    public let ito: Ito

    @ObservationIgnored private let copy: StoreCopy?
    @ObservationIgnored private let outbox: Outbox?
    @ObservationIgnored private let network: any NetworkPath
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var lastSaved = 0
    @ObservationIgnored private var flushing = false

    /// Silence on the stream for this long means the connection is gone: the server sends a
    /// comment every 15 seconds.
    static let silence: Duration = .seconds(45)
    static let longestWait: Duration = .seconds(30)

    public init(
        ito: Ito, store: Store = Store(), copy: StoreCopy?, outbox: Outbox?,
        network: any NetworkPath = SystemNetworkPath()
    ) {
        self.ito = ito
        self.store = store
        self.copy = copy
        self.outbox = outbox
        self.network = network
        store.onReset = { [weak self] in self?.startAgain() }
    }

    // MARK: - Running

    /// Puts back the copy, reads what's on screen and starts following. Calling it again resumes.
    public func start() {
        if !started {
            started = true
            Task {
                if let kept = await copy?.load() { store.restore(kept) }
                sending = await outbox?.load() ?? []
                await readFirst()
                resume()
                await readTheRest()
            }
            watching = Task { [weak self, network] in
                for await reachable in network.updates() where reachable {
                    guard let self else { return }
                    if case .offline = self.link { self.restartStream() }
                }
            }
        } else {
            resume()
        }
    }

    /// Back in the foreground: follow again.
    public func resume() {
        guard following == nil, link != .needsPairing else { return }
        following = Task { [weak self] in await self?.follow() }
    }

    /// In the background: stop following and keep the copy.
    public func pause() {
        following?.cancel()
        following = nil
        keepCopyNow()
    }

    public func close() {
        pause()
        watching?.cancel()
        watching = nil
    }

    func restartStream() {
        following?.cancel()
        following = nil
        resume()
    }

    private func startAgain() {
        store.clear()
        Task {
            await readFirst()
            restartStream()
            await readTheRest()
        }
    }

    // MARK: - Reading

    /// What the first screens show: the conversation, the Desk, and what's wrong.
    func readFirst() async {
        async let settings = try? ito.getSettings()
        async let threads = try? ito.listThreads()
        async let chat = try? ito.readMessages(thread: "main")
        async let desk = try? ito.readDesk()
        async let issues = try? ito.listIssues()
        async let onboarding = try? ito.readOnboarding()
        let read = await (settings, threads, chat, desk, issues, onboarding)
        if let value = read.0 { store.take(value) }
        if let value = read.1 { store.take(value) }
        if let value = read.2 { store.take(value, in: "main", older: false) }
        if let value = read.3 { store.take(value) }
        if let value = read.4 { store.take(value) }
        if let value = read.5 { store.take(onboarding: value) }
        keepCopySoon()
    }

    /// The rest, one at a time once the first screens are drawn.
    func readTheRest() async {
        if let value = try? await ito.getAccess() { store.take(access: value) }
        if let value = try? await ito.listCapabilities() { store.take(value) }
        if let value = try? await ito.listWakeUps() { store.take(value) }
        if let value = try? await ito.listMotion() { store.take(value) }
        if let value = try? await ito.listMade() { store.take(value) }
        if let value = try? await ito.readUnderstanding() { store.take(value) }
        if let value = try? await ito.readDream() { store.take(value) }
        if let value = try? await ito.readDone() { store.take(value) }
        if let value = try? await ito.readBackup() { store.take(backup: value) }
        restartIfRewound()
        keepCopySoon()
    }

    /// A thread's conversation, read the first time it opens.
    public func open(thread: String) async {
        guard !store.log(thread).loaded else { return }
        if let read = try? await ito.readMessages(thread: thread) {
            store.take(read, in: thread, older: false)
            restartIfRewound()
        }
    }

    /// The page of messages before the first shown.
    public func loadEarlier(in thread: String) async {
        let log = store.log(thread)
        guard log.more, let first = log.messages.first else { return }
        if let read = try? await ito.readMessages(thread: thread, before: first.position) {
            store.take(read, in: thread, older: true)
            restartIfRewound()
        }
    }

    /// Reads one kind again, as a screen that shows it opens.
    public func refresh(_ read: @escaping @Sendable (Ito) async throws(ItoProblem) -> Void) async {
        try? await read(ito)
        restartIfRewound()
    }

    func restartIfRewound() {
        if store.rewound {
            store.rewound = false
            restartStream()
        }
    }

    // MARK: - Following

    private func follow() async {
        var failures = 0
        while !Task.isCancelled {
            do throws(ItoProblem) {
                let stream = try await ito.followChanges(after: store.cursor)
                failures = 0
                link = .live
                await flushOutbox()
                try await read(stream)
            } catch {
                if error.isTokenRejected || error.status == 401 {
                    link = .needsPairing
                    following = nil
                    return
                }
                link = .offline(error.title)
            }
            if Task.isCancelled { break }
            failures += 1
            let wait = min(Duration.seconds(1 << min(failures - 1, 5)), Self.longestWait)
            try? await Task.sleep(for: wait)
        }
    }

    /// Reads the stream until it ends, goes quiet, or a read rewinds the cursor.
    private func read(_ stream: HTTPStream) async throws(ItoProblem) {
        let heard = Heard()
        let watchdog = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.silence / 3)
                if await heard.quietFor() > Self.silence { return true }
            }
            return false
        }
        defer { watchdog.cancel() }
        var parser = EventStreamParser()
        do {
            for try await chunk in stream.body {
                await heard.now()
                let events = parser.feed(chunk).compactMap { item -> String? in
                    if case .event(let event) = item { event.data } else { nil }
                }
                if !events.isEmpty {
                    let changes = await Self.decode(events)
                    for change in changes { store.apply(change) }
                    keepCopySoon()
                    if store.rewound {
                        store.rewound = false
                        return
                    }
                }
                if watchdog.isCancelled || Task.isCancelled { return }
            }
        } catch {
            throw ItoProblem(error)
        }
        if await watchdog.value { throw .network(.timedOut) }
    }

    @concurrent
    private static func decode(_ events: [String]) async -> [Wire.Change] {
        events.compactMap { try? Wire.decodeNow(Wire.Change.self, from: Data($0.utf8)) }
    }

    // MARK: - Sending

    /// Sends a message, keeping it on the device until the server has it.
    public func send(_ message: Wire.NewMessage) {
        refused[message.id] = nil
        if !sending.contains(where: { $0.id == message.id }) { sending.append(message) }
        keepOutbox()
        Task { await deliver(message) }
    }

    /// Tries a refused message again.
    public func resend(_ id: String) {
        guard let message = sending.first(where: { $0.id == id }) else { return }
        refused[id] = nil
        Task { await deliver(message) }
    }

    /// Gives up on a message that wasn't sent.
    public func discard(_ id: String) {
        sending.removeAll { $0.id == id }
        refused[id] = nil
        keepOutbox()
    }

    private func deliver(_ message: Wire.NewMessage) async {
        do throws(ItoProblem) {
            let taken = try await ito.sendMessage(message)
            store.log(taken.thread).put(taken)
            sending.removeAll { $0.id == message.id }
            keepOutbox()
        } catch {
            if !error.isTemporary { refused[message.id] = error.title }
        }
    }

    private func flushOutbox() async {
        guard !flushing else { return }
        flushing = true
        defer { flushing = false }
        for message in sending where refused[message.id] == nil {
            await deliver(message)
        }
    }

    private func keepOutbox() {
        let waiting = sending
        let outbox = outbox
        Task { await outbox?.save(waiting) }
    }

    // MARK: - The copy

    /// Writes the copy a moment after things settle, off the main thread.
    func keepCopySoon() {
        guard saving == nil, copy != nil else { return }
        saving = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.keepCopyNow()
        }
    }

    func keepCopyNow() {
        saving?.cancel()
        saving = nil
        guard let copy, store.revision != lastSaved else { return }
        lastSaved = store.revision
        let snapshot = store.snapshot()
        Task { await copy.save(snapshot) }
    }
}

/// When the stream last said anything.
private actor Heard {
    private var last = ContinuousClock.now

    func now() { last = .now }

    func quietFor() -> Duration { ContinuousClock.now - last }
}
