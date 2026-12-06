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
    /// Each attachment's upload, by id, for the composer to show.
    public private(set) var uploads: [String: Upload] = [:]

    public enum Upload: Sendable, Equatable {
        case uploading
        case uploaded(Wire.Attachment)
        /// The server refused it, such as for being too large; says why.
        case refused(String)
    }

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
    /// Photos and files kept on the device, so what you've seen shows offline.
    @ObservationIgnored public var attachmentCache: AttachmentCache?
    /// Attachments still to upload, in the order you attached them.
    @ObservationIgnored private var uploadQueue: [PendingAttachment] = []
    @ObservationIgnored private var fetches: [String: Task<Data?, Never>] = [:]
    @ObservationIgnored public lazy var motionPages = MotionPages(ito: ito, store: store)

    /// Silence on the stream for this long means the connection is gone: the server sends a
    /// comment every 15 seconds.
    static let silence: Duration = .seconds(45)
    static let longestWait: Duration = .seconds(30)
    /// The longest the server may take to answer the stream with headers.
    static let headersDeadline: Duration = .seconds(20)
    /// A stream up this long counts as working, even if nothing changed meanwhile.
    static let sustained: Duration = .seconds(30)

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
            let opened = ContinuousClock.now
            var progressed = false
            do throws(ItoProblem) {
                let stream = try await open(after: store.cursor)
                link = .live
                store.heardAt = .now
                Task { await retryUploads() }
                await flushOutbox()
                progressed = try await read(stream)
            } catch {
                if error.isTokenRejected || error.status == 401 {
                    link = .needsPairing
                    following = nil
                    return
                }
                link = .offline(error.title)
            }
            if Task.isCancelled { break }
            // Why: headers alone aren't progress. A stream that opens and drops at once backs off
            // like any failure; one that brought changes or stayed up a while starts over (#136).
            if progressed || ContinuousClock.now - opened > Self.sustained {
                failures = 0
            } else {
                failures += 1
            }
            try? await Task.sleep(for: Self.wait(after: failures))
        }
    }

    /// How long to wait before trying again: doubling with each failure in a row, up to half a
    /// minute, and spread a little so phones don't all come back at once.
    static func wait(after failures: Int) -> Duration {
        guard failures > 0 else { return .milliseconds(250) }
        let base = min(Duration.seconds(1 << min(failures - 1, 5)), longestWait)
        return base * Double.random(in: 0.8...1.2)
    }

    /// Opens the stream, or fails once the server hasn't answered with headers in time: a server
    /// that takes the connection and then says nothing reads as not answering, not as no network
    /// (#137).
    private func open(after cursor: Int) async throws(ItoProblem) -> HTTPStream {
        let ito = ito
        let result = await withTaskGroup(of: Result<HTTPStream, ItoProblem>?.self) { group in
            group.addTask {
                do throws(ItoProblem) {
                    return .success(try await ito.followChanges(after: cursor))
                } catch {
                    return .failure(error)
                }
            }
            group.addTask {
                try? await Task.sleep(for: Self.headersDeadline)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        switch result {
        case .success(let stream): return stream
        case .failure(let problem): throw problem
        case nil: throw .network(.timedOut)
        }
    }

    /// Reads the stream until it ends, goes quiet, or a read rewinds the cursor. Answers whether
    /// it brought any changes. Silence cancels the read, so a stalled connection never hangs.
    private func read(_ stream: HTTPStream) async throws(ItoProblem) -> Bool {
        let heard = Heard()
        let reader = Task { @MainActor [weak self] () throws -> Bool in
            try await self?.consume(stream, heard: heard) ?? false
        }
        let watchdog = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.silence / 3)
                if await heard.quietFor() > Self.silence {
                    reader.cancel()
                    return true
                }
            }
            return false
        }
        let result = await reader.result
        watchdog.cancel()
        if await watchdog.value { throw .network(.timedOut) }
        switch result {
        case .success(let progressed): return progressed
        case .failure(let error): throw ItoProblem(error)
        }
    }

    /// Applies each change the stream brings, and answers whether there were any.
    private func consume(_ stream: HTTPStream, heard: Heard) async throws -> Bool {
        var parser = EventStreamParser()
        var progressed = false
        for try await chunk in stream.body {
            await heard.now()
            let events = parser.feed(chunk).compactMap { item -> String? in
                if case .event(let event) = item { event.data } else { nil }
            }
            if !events.isEmpty {
                progressed = true
                let changes = await Self.decode(events)
                for change in changes { store.apply(change) }
                store.heardAt = .now
                keepCopySoon()
                if store.rewound {
                    store.rewound = false
                    return progressed
                }
            }
            if Task.isCancelled { return progressed }
        }
        return progressed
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
        // A message waits for its attachments: it goes once the last is up.
        guard
            !(message.attachments ?? []).contains(where: { uploads[$0] == .uploading })
        else { return }
        if let refusal = (message.attachments ?? []).lazy.compactMap({ id -> String? in
            if case .refused(let why) = self.uploads[id] { why } else { nil }
        }).first {
            refused[message.id] = refusal
            return
        }
        do throws(ItoProblem) {
            let taken = try await ito.sendMessage(message)
            store.log(taken.thread).put(taken)
            sending.removeAll { $0.id == message.id }
            keepOutbox()
        } catch {
            if !error.isTemporary { refused[message.id] = error.title }
        }
    }

    // MARK: - Attachments

    /// You attached a photo or file: it starts uploading at once, while you write, and is kept
    /// on the device so it shows before the server has it.
    public func attach(_ attachment: PendingAttachment) {
        guard uploads[attachment.id] == nil else { return }
        uploads[attachment.id] = .uploading
        uploadQueue.append(attachment)
        let cache = attachmentCache
        Task { await cache?.keep(attachment.bytes, for: attachment.id) }
        Task { await upload(attachment) }
    }

    /// You took an attachment off before sending. It may already be on the server, unused.
    public func detach(_ attachment: String) {
        uploadQueue.removeAll { $0.id == attachment }
        uploads[attachment] = nil
    }

    private func upload(_ attachment: PendingAttachment) async {
        do throws(ItoProblem) {
            let read = try await ito.putAttachment(
                attachment.bytes, type: attachment.mediaType, attachment: attachment.id,
                name: attachment.name)
            guard uploads[attachment.id] != nil else { return }
            uploads[attachment.id] = .uploaded(read.attachment)
            uploadQueue.removeAll { $0.id == attachment.id }
        } catch {
            guard uploads[attachment.id] != nil else { return }
            // A dropped connection tries again when the stream is back.
            uploads[attachment.id] = error.isTemporary ? .uploading : .refused(error.title)
            if error.isTemporary { return }
        }
        await flushOutbox()
    }

    /// Uploads that a dropped connection held up, tried again.
    private func retryUploads() async {
        for attachment in uploadQueue where uploads[attachment.id] == .uploading {
            await upload(attachment)
        }
    }

    /// An attachment's bytes, for showing it: kept on this device, or fetched once and kept.
    public func bytes(of attachment: String) async -> Data? {
        if let waiting = uploadQueue.first(where: { $0.id == attachment }) { return waiting.bytes }
        if let fetching = fetches[attachment] { return await fetching.value }
        let cache = attachmentCache
        let ito = ito
        let fetching = Task<Data?, Never> {
            if let kept = await cache?.bytes(of: attachment) { return kept }
            guard let bytes = try? await ito.getAttachment(attachment: attachment) else {
                return nil
            }
            await cache?.keep(bytes, for: attachment)
            return bytes
        }
        fetches[attachment] = fetching
        let bytes = await fetching.value
        fetches[attachment] = nil
        return bytes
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
