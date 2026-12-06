import AriKit
import Foundation
import Observation

/// What the screens ask for, in one place, as main's views expect it: the store's conversations as
/// the chat draws them, the Desk as it reads, and what you do (send, stop, answer a card, start a
/// thread), sent through ``Sync``. The store stays what's kept; this only adds what's about this
/// phone: threads you're starting that the server hasn't made yet, and what's on its way.
@MainActor
@Observable
final class Session {
    let sync: Sync
    let intents = ChatIntents()

    var store: Store { sync.store }

    /// Threads you're starting here, before the server has them: the main chat's message each
    /// replies to, or none for a new thread of your own.
    private(set) var drafts: [String: String?] = [:]
    /// Your first message in each draft, which tells which thread the server made of it.
    private(set) var draftMessages: [String: String] = [:]
    /// Drafts that hold your message while the server hasn't made their thread yet, in the order
    /// you started them: the main chat shows a line for each meanwhile.
    private(set) var waitingThreads: [String] = []
    private(set) var isLoadingEarlier = false

    /// Each conversation as last worked out, with what it came from: a reply revealing redraws
    /// the screen every frame, and working it out again each time cost the whole log.
    @ObservationIgnored private var worked: [String: (key: Key, conversation: Conversation)] = [:]
    /// Each card as the Desk reads it, with the card it was read from.
    @ObservationIgnored private var readCards: [String: (wire: Wire.Card, card: DeskCard)] = [:]

    private struct Key: Equatable {
        let revision: Int
        let sending: [String]
        let refused: Int
        let intents: Int
        let thread: Wire.Thread?
        let openThreads: Int
    }

    /// Kumo's dreams, for the moon and the sun on the Desk and their page.
    @ObservationIgnored private(set) lazy var dreams = Dreams(ito: sync.ito, store: store)
    /// What Kumo knows, for the Library, In mind and memory steps on the trail.
    @ObservationIgnored private(set) lazy var memory = Memory(ito: sync.ito, store: store)
    /// Your places and days, for Life and Getting to know you.
    @ObservationIgnored private(set) lazy var places = LifePlaces(ito: sync.ito, store: store)
    /// Your people, by circle, with their pages and photos.
    @ObservationIgnored private(set) lazy var people = LifePeople(ito: sync.ito)
    /// Life's days told, what's going on and what Kumo knows about you.
    @ObservationIgnored private(set) lazy var summaries = LifeSummaries(ito: sync.ito)
    /// The search at the top of Life.
    @ObservationIgnored private(set) lazy var search = LifeSearch(
        source: ServerSearch(ito: sync.ito))
    /// What Kumo can know about and do, for Settings › Capabilities.
    @ObservationIgnored private(set) lazy var capabilities = Capabilities(
        ito: sync.ito, store: store)
    /// The models the engine offers, for Settings' model picker.
    @ObservationIgnored private(set) lazy var models = Models(ito: sync.ito, store: store)
    /// Memory's backup to GitHub, for Settings.
    @ObservationIgnored private(set) lazy var backup = Backup(ito: sync.ito, store: store)
    /// Understanding you, for Getting to know you.
    @ObservationIgnored private(set) lazy var understanding = UnderstandingYou(
        ito: sync.ito, store: store)
    /// Kumo's hands: the browser's live line, the live view of its page, and a takeover.
    @ObservationIgnored private(set) lazy var hands = Hands(backend: sync.ito, store: store)

    init(sync: Sync) {
        self.sync = sync
    }

    // MARK: - Reading

    /// The conversation in a side thread, or the main chat for `nil`.
    func conversation(in place: String?) -> Conversation {
        let thread = resolved(place) ?? "main"
        if drafts[thread] != nil { return draftConversation(thread) }
        let log = store.log(thread)
        // Reading each of these here is also what redraws the chat when one changes.
        let key = Key(
            revision: log.revision, sending: sync.sending.map(\.id), refused: sync.refused.count,
            intents: intents.revision, thread: store.threads[thread],
            openThreads: store.threadsRevision)
        if let kept = worked[thread], kept.key == key { return kept.conversation }
        let conversation = Conversation(
            log: log, store: store, sending: sync.sending, refused: sync.refused,
            intents: intents)
        worked[thread] = (key, conversation)
        return conversation
    }

    /// A thread you're starting, before the server has it: only what you've sent there.
    private func draftConversation(_ draft: String) -> Conversation {
        var conversation = Conversation(place: draft)
        let mine = draftMessages[draft]
        conversation.entries = sync.sending.filter { $0.id == mine }
            .map { Conversation.Entry(sending: $0, refused: sync.refused[$0.id]) }
        conversation.revision = conversation.entries.count &+ sync.refused.count
        return conversation
    }

    /// The thread a place is now: a thread you started here becomes the one the server made.
    func resolved(_ place: String?) -> String? {
        guard let place else { return nil }
        guard let message = draftMessages[place], let thread = store.thread(holding: message),
            thread != "main"
        else { return place }
        return thread
    }

    /// While Kumo's browser works in a thread (or the main chat, for "main"), what it's doing
    /// there, for that thread's line.
    func browsing(in thread: String) -> String? {
        guard let browser = store.browser, browser.thread == thread,
            browser.state != "idle", browser.state != "off"
        else { return nil }
        return browser.step ?? LiveLine.site(browser.site).map { "On \($0)" } ?? "Browsing"
    }

    var link: Sync.Link { sync.link }
    var isOffline: Bool {
        if case .offline = sync.link { true } else { false }
    }
    var updatedAt: Date? { store.heardAt }
    /// The server as you'd type it: `studio.example.ts.net:8443`.
    var address: String {
        let url = sync.ito.address.url
        guard let host = url.host() else { return sync.ito.address.description }
        return url.port.map { "\(host):\($0)" } ?? host
    }
    var refusedMessages: [String: String] { sync.refused }
    var uploads: [String: Sync.Upload] { sync.uploads }

    /// What needs you before Ari can carry on.
    enum Problem: Equatable {
        /// The server turned this phone's token away.
        case tokenRejected
    }

    var problem: Problem? {
        sync.link == .needsPairing ? .tokenRejected : nil
    }

    /// A card as the Desk reads it, read again only when the card changed.
    func deskCard(_ card: Wire.Card) -> DeskCard {
        if let kept = readCards[card.id], kept.wire == card { return kept.card }
        let read = DeskCard(wire: card)
        readCards[card.id] = (card, read)
        return read
    }

    // MARK: - Sending

    /// Sends a message in a place, replying to one of its messages if you chose one. Returns its
    /// id, or `nil` when there's nothing to send.
    @discardableResult
    func send(
        _ text: String, attachments: [String] = [], in place: String?, replyingTo: String? = nil
    ) -> String? {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty || !attachments.isEmpty else { return nil }
        let id = "msg-\(UUID().uuidString.lowercased())"
        let files = attachments.isEmpty ? nil : attachments
        let thread = resolved(place) ?? "main"
        let message: Wire.NewMessage
        if let anchor = drafts[thread] {
            // Your first message in a thread you're starting: the server makes the thread,
            // under the message it replies to or as one of your own.
            draftMessages[thread] = id
            if !waitingThreads.contains(thread) { waitingThreads.append(thread) }
            message = Wire.NewMessage(
                id: id, thread: "main", text: words, attachments: files, replyTo: anchor,
                newThread: anchor == nil)
        } else {
            message = Wire.NewMessage(
                id: id, thread: thread, text: words, attachments: files, replyTo: replyingTo,
                newThread: false)
        }
        sync.send(message)
        return id
    }

    /// The draft holding your message, if one does.
    func draft(holding id: String) -> String? {
        draftMessages.first { $0.value == id }?.key
    }

    /// Replying to `message` in the main chat opens the thread under it, or starts one; with no
    /// message, a new thread of your own. Returns where to show it.
    func startThread(replyingTo message: String?) -> String {
        if let message,
            let existing = store.threads.values.first(where: { $0.anchor == message })
        {
            return existing.id
        }
        let draft = "draft-\(UUID().uuidString.lowercased())"
        drafts[draft] = .some(message)
        return draft
    }

    /// The server made a draft's thread: it stops waiting in the main chat.
    func settleDrafts() {
        for (draft, message) in draftMessages where store.thread(holding: message) != nil {
            waitingThreads.removeAll { $0 == draft }
        }
    }

    // MARK: - Turns and asks

    /// Stop ends the turn running in a place.
    func stop(in place: String?) {
        guard let turn = conversation(in: place).turn?.id else { return }
        intents.stopping.insert(turn)
        Task {
            _ = try? await sync.ito.stopTurn(turn: turn)
            intents.stopping.remove(turn)
        }
    }

    func tryAgain(_ turn: String) {
        intents.retried.insert(turn)
        Task {
            if (try? await sync.ito.retryTurn(turn: turn)) == nil { intents.retried.remove(turn) }
        }
    }

    /// Never mind what Kumo asked: its turn ends.
    func cancel(_ ask: Wire.Ask) {
        intents.settling[ask.id] = .cancelling
        Task {
            _ = try? await sync.ito.stopTurn(turn: ask.turn)
            intents.settling[ask.id] = nil
        }
    }

    // MARK: - Threads

    func openThread(_ place: String) async {
        guard let thread = resolved(place), drafts[thread] == nil else { return }
        await sync.open(thread: thread)
    }

    func loadEarlier(in place: String?) async {
        guard !isLoadingEarlier, let thread = resolved(place) ?? .some("main") else { return }
        isLoadingEarlier = true
        await sync.loadEarlier(in: thread)
        isLoadingEarlier = false
    }

    /// You've seen what's new in a thread, on every app.
    func see(_ place: String) async {
        guard let thread = resolved(place), drafts[thread] == nil,
            store.threads[thread]?.news != nil,
            let seen = try? await sync.ito.seeThread(thread: thread)
        else { return }
        store.take(thread: seen)
    }

    /// Names a thread yourself.
    func rename(_ place: String, to title: String) async {
        guard let thread = resolved(place), drafts[thread] == nil,
            let renamed = try? await sync.ito.editThread(
                Wire.ThreadEdit(title: title), thread: thread)
        else { return }
        store.take(thread: renamed)
    }

    /// Moves a message into a thread, or back to the main chat with `nil`. The stream brings it
    /// where it went.
    func move(_ message: String, to place: String?) async {
        let thread = resolved(place)
        guard thread.map({ drafts[$0] == nil }) ?? true else { return }
        _ = try? await sync.ito.moveMessage(Wire.MoveMessage(thread: thread), message: message)
    }

    /// Marks a thread done or open again.
    func setDone(_ place: String, _ done: Bool) async {
        guard let thread = resolved(place), drafts[thread] == nil,
            let changed = try? await sync.ito.editThread(
                Wire.ThreadEdit(state: done ? .done : .open), thread: thread)
        else { return }
        store.take(thread: changed)
    }

    /// Threads by day, as the server lists them: open ones, then done ones newest first.
    struct ThreadList: Equatable {
        var open: [Wire.Thread]
        var threads: [Wire.Thread]
        var hasMore: Bool
    }

    /// Every thread holding all of `query`'s words, a page at a time; offline, the threads the
    /// store knows.
    func threads(matching query: String = "", before: String? = nil) async throws(ItoProblem)
        -> ThreadList
    {
        let read: Wire.ThreadsRead
        do throws(ItoProblem) {
            read = try await sync.ito.listThreads(
                query: query.isEmpty ? nil : query, before: before)
        } catch {
            guard error.isTemporary, before == nil else { throw error }
            return knownThreads(matching: query)
        }
        for thread in read.threads { store.take(thread: thread) }
        let shown = read.threads.filter { $0.id != "main" }
        return ThreadList(
            open: shown.filter(\.isOpen), threads: shown.filter { !$0.isOpen }, hasMore: read.more)
    }

    /// The threads the store knows, holding all of `query`'s words, listed as the server lists
    /// them.
    private func knownThreads(matching query: String) -> ThreadList {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        let known = store.threads.values.filter { thread in
            guard thread.id != "main" else { return false }
            let text = [thread.title, thread.result ?? ""].joined(separator: " ").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
        let newestFirst = known.sorted { ($0.lastAt, $0.id) > ($1.lastAt, $1.id) }
        return ThreadList(
            open: newestFirst.filter(\.isOpen), threads: newestFirst.filter { !$0.isOpen },
            hasMore: false)
    }

    // MARK: - Attachments

    func attach(_ attachment: PendingAttachment) { sync.attach(attachment) }
    func detach(_ attachment: String) { sync.detach(attachment) }
    func bytes(of attachment: String) async -> Data? { await sync.bytes(of: attachment) }
}
