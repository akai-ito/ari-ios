import Foundation

/// The Ito API, one call per route. Every answer is checked for the protocol version, and every
/// refusal becomes a ``RequestError`` that says whether trying again is safe.
public struct ItoClient: Sendable, CustomStringConvertible {
    public let address: ServerAddress
    /// `nil` only for discovery, which is open.
    public let token: Token?
    let transport: any Transport
    /// Where the answers worth reading without a connection are kept as they arrive; with none,
    /// nothing is kept.
    public let copies: LocalCopy?

    public init(
        address: ServerAddress, token: Token?, transport: any Transport, copies: LocalCopy? = nil
    ) {
        self.address = address
        self.token = token
        self.transport = transport
        self.copies = copies
    }

    public var description: String { "ItoClient(\(address), token \(token?.lastFour ?? "none"))" }

    /// `GET /.well-known/ito`: the protocol versions the server speaks. Open, without a token.
    public func discover() async throws(RequestError) -> Discovery {
        try await call(HTTPRequest(.get, "/.well-known/ito"), authorized: false)
    }

    /// `GET /v0/server`: checks the token and says who answered.
    public func server() async throws(RequestError) -> ServerInfo {
        try await call(HTTPRequest(.get, "/v0/server"))
    }

    /// `POST /v0/messages`. Sending the same id again is always safe.
    public func send(_ message: SendMessage) async throws(RequestError) -> MessageResult {
        try await call(HTTPRequest(.post, "/v0/messages", body: try Self.json(message)))
    }

    // MARK: - Getting started

    /// `GET /v0/onboarding`: where getting started stands.
    public func onboarding() async throws(RequestError) -> Onboarding {
        try await call(HTTPRequest(.get, "/v0/onboarding"))
    }

    /// `POST /v0/onboarding/done`: you've seen what Kumo found, so getting started is over. The
    /// answer is getting started, now done; `onboarding.changed` says the same to every device.
    public func finishOnboarding() async throws(RequestError) -> Onboarding {
        try await call(HTTPRequest(.post, "/v0/onboarding/done"))
    }

    /// `GET /v0/problems`: what's wrong on the server right now, each with how to fix it.
    public func problems() async throws(RequestError) -> ProblemList {
        try await call(HTTPRequest(.get, "/v0/problems"))
    }

    /// `POST /v0/onboarding/replay`: getting started again, once it's done, with nothing wiped.
    /// The answer is getting started, reading again; `onboarding.changed` says the same to every
    /// device.
    public func replayOnboarding() async throws(RequestError) -> Onboarding {
        try await call(HTTPRequest(.post, "/v0/onboarding/replay"))
    }

    /// `POST /v0/onboarding/beliefs/{belief}`: a belief is still true, or here's your correction.
    /// Its answer follows in `onboarding.changed`.
    public func answerBelief(_ belief: BeliefID, answer: BeliefAnswer) async throws(RequestError) {
        try await callWithoutAnswer(
            HTTPRequest(
                .post, "/v0/onboarding/beliefs/\(Self.segment(belief.rawValue))",
                body: try Self.json(answer)))
    }

    // MARK: - The Desk

    /// `GET /v0/desk`: Kumo's line and plans, the weather, what's coming up and what's waiting on
    /// you.
    public func desk() async throws(RequestError) -> Desk {
        try await call(HTTPRequest(.get, Kept.desk), keeping: true)
    }

    /// `POST /v0/desk/cards/{id}/answer`. The card comes back `working` while the box acts on it,
    /// and leaves the Desk once it's done.
    public func answer(_ card: CardID, _ answer: CardAnswer, thread: ThreadID? = nil)
        async throws(RequestError) -> CardResult
    {
        let path = "/v0/desk/cards/\(Self.segment(card.rawValue))/answer"
        return try await call(
            HTTPRequest(
                .post, thread.map { Self.path(path, ["thread": $0.rawValue]) } ?? path,
                body: try Self.json(answer)))
    }

    /// `POST /v0/desk/guesses/{item}/answer`: says one of Kumo's guesses was right, or what it
    /// really was. The answer is the item as it is now, no longer a guess.
    public func answerGuess(_ item: CalendarItemID, _ answer: GuessAnswer)
        async throws(RequestError)
        -> CalendarItem
    {
        let result: CalendarEventResult = try await call(
            HTTPRequest(
                .post, "/v0/desk/guesses/\(Self.segment(item.rawValue))/answer",
                body: try Self.json(answer)))
        return result.event
    }

    /// `GET /v0/work`: Kumo's work today, or on another local day, what it handled and what it
    /// cleared, with the areas it's learning.
    public func work(day: String? = nil) async throws(RequestError) -> KumoWork {
        try await call(
            HTTPRequest(.get, day.map { Self.path("/v0/work", ["day": $0]) } ?? "/v0/work"),
            keeping: true)
    }

    /// `POST /v0/done/{entry}/wrong`: "That was wrong". Kumo undoes it where it can, keeps a
    /// preference and steps its track back. The answer is the entry, corrected.
    public func correct(_ entry: DoneID, text: String? = nil) async throws(RequestError)
        -> DoneEntry
    {
        let answer: DoneResult = try await call(
            HTTPRequest(
                .post, "/v0/done/\(Self.segment(entry.rawValue))/wrong",
                body: try Self.json(CorrectDone(text: text))))
        return answer.entry
    }

    /// `GET /v0/done?before=…&limit=…`: what Kumo did without you, newest first.
    public func done(before entry: DoneID?, limit: Int) async throws(RequestError) -> DonePage {
        var query = ["limit": String(limit)]
        query["before"] = entry?.rawValue
        return try await call(HTTPRequest(.get, Self.path("/v0/done", query)), keeping: true)
    }

    /// `POST /v0/done/{entry}/undo`: takes back one thing Kumo did. The answer is the entry, marked
    /// undone in its text.
    public func undo(_ entry: DoneID) async throws(RequestError) -> DoneEntry {
        let answer: DoneResult = try await call(
            HTTPRequest(.post, "/v0/done/\(Self.segment(entry.rawValue))/undo"))
        return answer.entry
    }

    // MARK: - Kumo's plans

    /// `GET /v0/wakeups`: every wake-up Kumo set, soonest first.
    public func wakeUps() async throws(RequestError) -> [WakeUp] {
        let answer: WakeUpList = try await call(HTTPRequest(.get, "/v0/wakeups"))
        return answer.wakeUps
    }

    /// `PATCH /v0/wakeups/{wake_up}`: moves a wake-up, changes how it repeats or rewords it. The
    /// answer is the wake-up as it is now; a time that has passed is refused.
    public func changeWakeUp(_ id: WakeUpID, _ change: WakeUpChange) async throws(RequestError)
        -> WakeUp
    {
        let answer: WakeUpResult = try await call(
            HTTPRequest(
                .patch, "/v0/wakeups/\(Self.segment(id.rawValue))", body: try Self.json(change)))
        return answer.wakeUp
    }

    /// `POST /v0/wakeups/{wake_up}/skip`: skips a repeating wake-up's next time. The answer is the
    /// wake-up at the time after, or `nil` when that was its last and it ended. A one-off is
    /// refused: cancel it instead.
    public func skipWakeUp(_ id: WakeUpID) async throws(RequestError) -> WakeUp? {
        let answer: WakeUpSkipped = try await call(
            HTTPRequest(.post, "/v0/wakeups/\(Self.segment(id.rawValue))/skip"))
        return answer.wakeUp
    }

    /// `DELETE /v0/wakeups/{wake_up}`: cancels a wake-up, a repeating one with every time still to
    /// come (Stop). Kumo sees it's gone and doesn't set it again unasked.
    public func cancelWakeUp(_ id: WakeUpID) async throws(RequestError) {
        try await callWithoutAnswer(
            HTTPRequest(.delete, "/v0/wakeups/\(Self.segment(id.rawValue))"))
    }

    /// `POST /v0/calendar/events`: the box writes the event into your calendar, and answers with
    /// it as the calendar holds it.
    public func addEvent(_ event: NewCalendarEvent) async throws(RequestError) -> CalendarItem {
        let answer: CalendarEventResult = try await call(
            HTTPRequest(.post, "/v0/calendar/events", body: try Self.json(event)))
        return answer.event
    }

    /// `PATCH /v0/calendar/events/{item}`: moves one of Kumo's own blocks, such as its plan for an
    /// hour of your day, within 12 hours. Done keeps the move with an undo. The answer is the block
    /// as the calendar now holds it.
    public func moveEvent(_ item: CalendarItemID, to times: EventMove) async throws(RequestError)
        -> CalendarItem
    {
        let answer: CalendarEventResult = try await call(
            HTTPRequest(
                .patch, "/v0/calendar/events/\(Self.segment(item.rawValue))",
                body: try Self.json(times)))
        return answer.event
    }

    /// `DELETE /v0/calendar/events/{item}`: takes one of Kumo's own blocks off its calendar. Done
    /// keeps the removal with an undo that puts it back.
    public func removeEvent(_ item: CalendarItemID) async throws(RequestError) {
        try await callWithoutAnswer(
            HTTPRequest(.delete, "/v0/calendar/events/\(Self.segment(item.rawValue))"))
    }

    /// `POST /v0/turns/{turn}/stop`: the reply keeps what Ari had written.
    public func stop(_ turn: TurnID) async throws(RequestError) -> StopResult {
        try await call(HTTPRequest(.post, "/v0/turns/\(Self.segment(turn.rawValue))/stop"))
    }

    /// `POST /v0/turns/{turn}/retry`: the failed turn's id is the retry key.
    public func retry(_ turn: TurnID) async throws(RequestError) -> RetryResult {
        try await call(HTTPRequest(.post, "/v0/turns/\(Self.segment(turn.rawValue))/retry"))
    }

    /// `POST /v0/asks/{ask}/cancel`: what Stop does while an ask waits. Repeating it is safe.
    public func cancelAsk(_ ask: AskID) async throws(RequestError) -> AskResult {
        try await call(HTTPRequest(.post, "/v0/asks/\(Self.segment(ask.rawValue))/cancel"))
    }

    /// `PUT /v0/attachments/{attachment}`: upload a photo or file's bytes. Repeating it with the
    /// same id and bytes is safe.
    public func upload(
        _ attachment: AttachmentID, name: String, mediaType: String, bytes: Data
    ) async throws(RequestError) -> AttachmentResult {
        var query = URLComponents()
        query.queryItems = [URLQueryItem(name: "name", value: name)]
        // A query's + reads as a space on the server, so it's sent encoded.
        let encoded = query.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let path =
            "/v0/attachments/\(Self.segment(attachment.rawValue))"
            + (encoded.map { "?" + $0 } ?? "")
        return try await call(
            HTTPRequest(.put, path, headers: ["Content-Type": mediaType], body: bytes),
            contentType: mediaType)
    }

    /// `GET /v0/attachments/{attachment}`: an attachment's bytes, which never change.
    public func attachmentBytes(_ attachment: AttachmentID) async throws(RequestError) -> Data {
        try await raw(HTTPRequest(.get, "/v0/attachments/\(Self.segment(attachment.rawValue))"))
    }

    /// `POST /v0/pair`, without a token: exchange the code `ito pair` showed for a token of this
    /// device's own.
    public func pair(_ request: PairDevice) async throws(RequestError) -> PairResult {
        try await call(
            HTTPRequest(.post, "/v0/pair", body: try Self.json(request)), authorized: false)
    }

    /// `PUT /v0/devices/{device}`: register this device for notifications, or register it again
    /// with a new push token or key. Repeating it is safe.
    public func registerDevice(_ device: String, _ registration: RegisterDevice)
        async throws(RequestError) -> DeviceResult
    {
        let body = try Self.json(registration)
        return try await call(
            HTTPRequest(.put, "/v0/devices/\(Self.segment(device))", body: body))
    }

    /// `DELETE /v0/devices/{device}`: stop notifying this device.
    public func removeDevice(_ device: String) async throws(RequestError) {
        try await callWithoutAnswer(HTTPRequest(.delete, "/v0/devices/\(Self.segment(device))"))
    }

    /// `PUT /v0/devices/{device}/whereabouts`: the phone's time zone, and roughly where it is when
    /// you allow it. The box keeps only the latest, rounded to about 10 km.
    public func setWhereabouts(_ device: String, _ whereabouts: Whereabouts)
        async throws(RequestError)
    {
        try await callWithoutAnswer(
            HTTPRequest(
                .put, "/v0/devices/\(Self.segment(device))/whereabouts",
                body: try Self.json(whereabouts)))
    }

    /// `GET /v0/capabilities`: every capability, with its state and setup.
    public func capabilities() async throws(RequestError) -> CapabilityList {
        try await call(HTTPRequest(.get, "/v0/capabilities"))
    }

    /// `PUT /v0/capabilities/{id}`: switch a capability on or off. Off keeps its data.
    public func switchCapability(_ id: CapabilityID, on: Bool) async throws(RequestError)
        -> Capability
    {
        let body = try Self.json(SwitchCapability(on: on))
        return try await call(
            HTTPRequest(.put, "/v0/capabilities/\(Self.segment(id.rawValue))", body: body))
    }

    /// `PUT /v0/capabilities/{id}/setup`: save what setup asks for. A password left out keeps the
    /// one saved; one sent is never sent back.
    public func setUp(_ id: CapabilityID, values: [String: SetupValue]) async throws(RequestError)
        -> Capability
    {
        let body = try Self.json(CapabilitySetup(values: values))
        return try await call(
            HTTPRequest(.put, "/v0/capabilities/\(Self.segment(id.rawValue))/setup", body: body))
    }

    /// `POST /v0/capabilities/{id}/check`: *Test connection* with values not saved yet.
    public func check(_ id: CapabilityID, values: [String: SetupValue]) async throws(RequestError)
        -> CheckResult
    {
        let body = try Self.json(CapabilitySetup(values: values))
        return try await call(
            HTTPRequest(.post, "/v0/capabilities/\(Self.segment(id.rawValue))/check", body: body))
    }

    /// `POST /v0/capabilities/{id}/connect`: a code to approve at the provider. Once you do, the
    /// server saves what the provider gives it, as setup would.
    public func connect(_ id: CapabilityID) async throws(RequestError) -> CapabilityConnection {
        try await call(HTTPRequest(.post, "/v0/capabilities/\(Self.segment(id.rawValue))/connect"))
    }

    // MARK: - The agent's model

    /// `GET /v0/models`: the models the engine offers, and the current choice.
    public func models() async throws(RequestError) -> ModelList {
        try await call(HTTPRequest(.get, "/v0/models"))
    }

    /// `PUT /v0/agent`: choose the model and how hard it thinks, for the whole server, from the next
    /// message.
    public func choose(_ choice: ModelChoice) async throws(RequestError) -> ModelChoice {
        try await call(HTTPRequest(.put, "/v0/agent", body: try Self.json(choice)))
    }

    // MARK: - Memory: read it, and back it up

    /// `GET /v0/memory/in-mind`: Portrait, Now and How to help you, in full.
    public func inMind() async throws(RequestError) -> MemoryPages {
        try await call(HTTPRequest(.get, Kept.inMind), keeping: true)
    }

    /// `GET /v0/memory/shelves`: each shelf and how many pages it holds.
    public func shelves() async throws(RequestError) -> ShelfList {
        try await call(HTTPRequest(.get, Kept.shelves), keeping: true)
    }

    /// `GET /v0/memory/recent`: what Ari changed lately, newest first, with its notes.
    public func recentChanges() async throws(RequestError) -> RecentChanges {
        try await call(HTTPRequest(.get, "/v0/memory/recent"))
    }

    /// `GET /v0/memory/chapters`: the chapters of your life Kumo noticed, those still going first.
    public func chapters() async throws(RequestError) -> ChapterList {
        try await call(HTTPRequest(.get, Kept.chapters), keeping: true)
    }

    /// `GET /v0/memory/learnt`: what Kumo learnt about you lately, newest first.
    public func learnt() async throws(RequestError) -> LearntLines {
        try await call(HTTPRequest(.get, Kept.learnt), keeping: true)
    }

    /// `GET /v0/memory/pages?shelf=…`: the pages on a shelf.
    public func pages(on shelf: String) async throws(RequestError) -> PageList {
        try await call(HTTPRequest(.get, Kept.pages(on: shelf)), keeping: true)
    }

    /// `GET /v0/memory/page?address=…`: one page, its Markdown without front matter. A day of the
    /// journal is a page too, such as `memory:journal/2026-10-25`.
    public func page(_ address: PageAddress) async throws(RequestError) -> MemoryPage {
        try await call(HTTPRequest(.get, Kept.page(address)), keeping: true)
    }

    /// `GET /v0/memory/media/{media}`: a photo a page keeps, by its name in `photos`. Its bytes
    /// never change.
    public func memoryPhoto(_ name: String) async throws(RequestError) -> Data {
        try await raw(HTTPRequest(.get, Kept.photo(name)), keeping: true)
    }

    /// `GET /v0/memory/changes/{change}`: what one update did to a page.
    public func change(_ change: String) async throws(RequestError) -> PageChange {
        try await call(
            HTTPRequest(.get, "/v0/memory/changes/\(Self.segment(change))"), keeping: true)
    }

    /// `GET /v0/memory/backup`: where memory is backed up, and how that's going.
    public func memoryBackup() async throws(RequestError) -> MemoryBackup {
        try await call(HTTPRequest(.get, "/v0/memory/backup"))
    }

    /// `POST /v0/memory/backup`: starts backing up to GitHub, with a code to enter there. The
    /// server takes it from there; read the backup to follow along.
    public func backUpMemory() async throws(RequestError) -> MemoryBackup {
        try await call(HTTPRequest(.post, "/v0/memory/backup"))
    }

    /// `DELETE /v0/memory/backup`: the server forgets its GitHub tokens. The repository stays.
    public func stopMemoryBackup() async throws(RequestError) -> MemoryBackup {
        try await call(HTTPRequest(.delete, "/v0/memory/backup"))
    }

    // MARK: - In motion

    /// `GET /v0/motion`: everything going on, then what's done, each newest first.
    public func motions() async throws(RequestError) -> MotionList {
        try await call(HTTPRequest(.get, Kept.motions), keeping: true)
    }

    /// `GET /v0/motion/{id}`: one thing, with its content, your ticks and what changed.
    public func motion(_ id: MotionID) async throws(RequestError) -> MotionDetail {
        try await call(HTTPRequest(.get, Kept.motion(id)), keeping: true)
    }

    /// `PATCH /v0/motion/{id}/state`: ticks or unticks an item in one of a thing's lists. Every
    /// device hears it as `motion.state`, and a few seconds later Ari keeps the thing up with it, as
    /// an ordinary `motion.changed`. The answer is all of the thing's ticks.
    public func tick(_ motion: MotionID, list: String, item: String, done: Bool)
        async throws(RequestError) -> MotionState
    {
        let patch: MotionState = [list: [item: MotionTick(done: done)]]
        let answer: MotionStateBody = try await call(
            HTTPRequest(
                .patch, "/v0/motion/\(Self.segment(motion.rawValue))/state",
                body: try Self.json(patch)))
        return answer.state
    }

    /// `PATCH /v0/motion/{id}/state` with your choice for a trip's place: an idea, in the plan, or
    /// not for you; `nil` takes it back, to how Ari wrote it.
    public func choose(_ motion: MotionID, place: String, status: PlaceStatus?)
        async throws(RequestError) -> MotionState
    {
        let patch = PlaceChoicePatch(places: [place: status.map(MotionTick.init(status:))])
        let answer: MotionStateBody = try await call(
            HTTPRequest(
                .patch, "/v0/motion/\(Self.segment(motion.rawValue))/state",
                body: try Self.json(patch)))
        return answer.state
    }

    // MARK: - Made

    /// `GET /v0/made`: the Made shelf, most recently changed first.
    public func madePages() async throws(RequestError) -> MadeList {
        try await call(HTTPRequest(.get, Kept.made), keeping: true)
    }

    /// `GET /v0/made/{id}`: one page, with its content, your ticks and what changed.
    public func madePage(_ id: MadeID) async throws(RequestError) -> MadeDetail {
        try await call(HTTPRequest(.get, Kept.made(id)), keeping: true)
    }

    /// `PATCH /v0/made/{id}/state`: ticks an item off at a time, or takes the tick back with
    /// `nil`. Every device hears it as `made.state`. The answer is all of the page's ticks.
    public func tick(_ made: MadeID, item: String, at time: Timestamp?)
        async throws(RequestError) -> MadeState
    {
        let answer: MadeStateBody = try await call(
            HTTPRequest(
                .patch, "/v0/made/\(Self.segment(made.rawValue))/state",
                body: try Self.json(MadeTickPatch(item: item, at: time))))
        return answer.state
    }

    // MARK: - Talk

    /// `PUT /v0/calls/{call}`: start a call under the id Ari chose, so starting it again is safe.
    /// Starting one ends any call left on.
    public func startCall(_ call: CallID) async throws(RequestError) -> CallResult {
        try await self.call(HTTPRequest(.put, "/v0/calls/\(Self.segment(call.rawValue))"))
    }

    /// `POST /v0/calls/{call}/end`, with its length. Ending it again changes nothing.
    public func endCall(_ call: CallID) async throws(RequestError) -> CallResult {
        try await self.call(HTTPRequest(.post, "/v0/calls/\(Self.segment(call.rawValue))/end"))
    }

    /// `DELETE /v0/calls/{call}/audio`: the recordings of the call's spoken messages go; their
    /// words stay.
    public func deleteAudio(of call: CallID) async throws(RequestError) -> CallResult {
        try await self.call(
            HTTPRequest(.delete, "/v0/calls/\(Self.segment(call.rawValue))/audio"))
    }

    /// `GET /v0/voices`: Ari's voices, the one chosen, and whether the server can talk.
    public func voices() async throws(RequestError) -> VoiceList {
        try await call(HTTPRequest(.get, "/v0/voices"))
    }

    /// `DELETE /v0/voice/voiceprint`: forgets your voice, so the server learns it again from your
    /// next calls. The answer is the voice list, now `learning`.
    public func forgetVoiceprint() async throws(RequestError) -> VoiceList {
        try await call(HTTPRequest(.delete, "/v0/voice/voiceprint"))
    }

    /// `PUT /v0/voice`: Ari's voice for the whole server, from the next sentence.
    public func choose(voice: VoiceChoice) async throws(RequestError) -> VoiceChoice {
        try await call(HTTPRequest(.put, "/v0/voice", body: try Self.json(voice)))
    }

    /// `POST /v0/speech`: a line in Ari's voice, as a WAV (24 kHz, mono, 16-bit PCM).
    public func speak(_ request: SpeechRequest) async throws(RequestError) -> Data {
        try await raw(HTTPRequest(.post, "/v0/speech", body: try Self.json(request)))
    }

    /// `GET /v0/messages?before=…&limit=…`: older messages, oldest first.
    public func messages(before oldest: MessageID, limit: Int) async throws(RequestError)
        -> MessagePage
    {
        try await call(
            HTTPRequest(
                .get,
                Self.path("/v0/messages", ["before": oldest.rawValue, "limit": String(limit)])))
    }

    // MARK: - Threads

    /// `GET /v0/threads`: every open thread, then done ones newest first; with words, only the
    /// threads that hold them all.
    public func threads(matching query: String = "", before: ThreadID? = nil, limit: Int = 50)
        async throws(RequestError) -> ThreadList
    {
        var parameters: [String: String] = [:]
        if limit != 50 { parameters["limit"] = String(limit) }
        if !query.isEmpty { parameters["query"] = query }
        if let before { parameters["before"] = before.rawValue }
        let path = parameters.isEmpty ? "/v0/threads" : Self.path("/v0/threads", parameters)
        return try await call(HTTPRequest(.get, path))
    }

    /// `GET /v0/threads/{thread}`: the thread with its latest messages.
    public func thread(_ id: ThreadID) async throws(RequestError) -> ThreadPage {
        try await call(HTTPRequest(.get, "/v0/threads/\(Self.segment(id.rawValue))"))
    }

    /// `PATCH /v0/threads/{thread}`: renames it, or marks it done or open.
    public func change(_ thread: ThreadID, _ change: ThreadChange) async throws(RequestError)
        -> SideThread
    {
        let answer: ThreadResult = try await call(
            HTTPRequest(
                .patch, "/v0/threads/\(Self.segment(thread.rawValue))", body: try Self.json(change))
        )
        return answer.thread
    }

    /// `POST /v0/threads/{thread}/seen`: its news is seen, on every app.
    public func see(_ thread: ThreadID) async throws(RequestError) -> SideThread {
        let answer: ThreadResult = try await call(
            HTTPRequest(.post, "/v0/threads/\(Self.segment(thread.rawValue))/seen"))
        return answer.thread
    }

    /// `POST /v0/messages/{message}/move`: into a thread, or back to the main chat.
    public func move(_ message: MessageID, to thread: ThreadID?) async throws(RequestError)
        -> MessageResult
    {
        try await call(
            HTTPRequest(
                .post, "/v0/messages/\(Self.segment(message.rawValue))/move",
                body: try Self.json(MoveMessage(thread: thread))))
    }

    /// `GET /v0/events`, resuming after `cursor` or, without one, from a snapshot.
    public func events(after cursor: EventID?) async throws(RequestError) -> HTTPStream {
        var request = authorize(
            HTTPRequest(.get, "/v0/events", headers: ["Accept": "text/event-stream"]))
        if let cursor { request.headers["Last-Event-ID"] = cursor.rawValue }
        let stream: HTTPStream
        do {
            stream = try await transport.open(request, to: address.url)
        } catch {
            throw RequestError(error)
        }
        try Self.checkVersion(stream.headers)
        guard stream.status == 200 else {
            var body = Data()
            do {
                for try await chunk in stream.body {
                    body.append(chunk)
                    if body.count > 64 * 1024 { break }
                }
            } catch {}
            throw Self.refusal(
                HTTPResponse(status: stream.status, headers: stream.headers, body: body))
        }
        return stream
    }

    // MARK: - Plumbing, which the routes in other files share

    /// The answer is decoded, and kept, away from the main thread: the models that ask are on the
    /// main actor, and a year of places or a whole Library decoded there held up drawing.
    ///
    /// - Parameter keeping: For something worth reading without a connection: its answer is kept
    ///   on the device, and when the server can't be reached, the answer kept last time stands in.
    func call<Answer: Decodable & Sendable>(
        _ request: HTTPRequest, authorized: Bool = true, contentType: String = "application/json",
        keeping: Bool = false
    ) async throws(RequestError) -> Answer {
        let body: Data
        do throws(RequestError) {
            body = try await fetch(request, authorized: authorized, contentType: contentType)
        } catch {
            guard keeping, error.isTemporary, let kept: Answer = await kept(request.path) else {
                throw error
            }
            return kept
        }
        return try await Self.decode(body, keepingAs: keeping ? request.path : nil, in: copies)
    }

    @concurrent
    private static func decode<Answer: Decodable & Sendable>(
        _ body: Data, keepingAs path: String?, in copies: LocalCopy?
    ) async throws(RequestError) -> Answer {
        let answer: Answer
        do {
            answer = try JSONDecoder().decode(Answer.self, from: body)
        } catch {
            throw .unreadable(String(describing: error))
        }
        if let path { copies?.keep(body, as: path) }
        return answer
    }

    /// A request whose answer is bytes, not JSON.
    ///
    /// - Parameter keeping: As for ``call(_:authorized:contentType:keeping:)``.
    func raw(_ request: HTTPRequest, keeping: Bool = false) async throws(RequestError) -> Data {
        do throws(RequestError) {
            let body = try await fetch(request, authorized: true, contentType: "application/json")
            if keeping, let copies { await Self.keep(body, as: request.path, in: copies) }
            return body
        } catch {
            guard keeping, error.isTemporary, let copies,
                let kept = await Self.data(request.path, in: copies)
            else {
                throw error
            }
            return kept
        }
    }

    @concurrent
    private static func keep(_ body: Data, as path: String, in copies: LocalCopy) async {
        copies.keep(body, as: path)
    }

    @concurrent
    private static func data(_ path: String, in copies: LocalCopy) async -> Data? {
        copies.data(path)
    }

    /// The answer kept from the last time `path` was read, if there is one: what to show at once,
    /// before asking again. Read and decoded away from the main thread.
    func kept<Answer: Decodable & Sendable>(_ path: String) async -> Answer? {
        guard let copies else { return nil }
        return await Self.kept(path, in: copies)
    }

    @concurrent
    private static func kept<Answer: Decodable & Sendable>(_ path: String, in copies: LocalCopy)
        async -> Answer?
    {
        copies.value(Answer.self, path)
    }

    /// A photo kept on the device, read away from the main thread.
    public func keptBytes(_ path: String) async -> Data? {
        guard let copies else { return nil }
        return await Self.data(path, in: copies)
    }

    /// The body of a request's answer, once the server has accepted it.
    private func fetch(_ request: HTTPRequest, authorized: Bool, contentType: String)
        async throws(RequestError) -> Data
    {
        var request = authorized ? authorize(request) : request
        if request.body != nil { request.headers["Content-Type"] = contentType }
        let response: HTTPResponse
        do {
            response = try await transport.send(request, to: address.url)
        } catch {
            throw RequestError(error)
        }
        try Self.checkVersion(response.headers)
        guard (200..<300).contains(response.status) else { throw Self.refusal(response) }
        return response.body
    }

    /// A command whose answer has no body, such as a 204.
    func callWithoutAnswer(_ request: HTTPRequest) async throws(RequestError) {
        var request = authorize(request)
        if request.body != nil { request.headers["Content-Type"] = "application/json" }
        let response: HTTPResponse
        do {
            response = try await transport.send(request, to: address.url)
        } catch {
            throw RequestError(error)
        }
        try Self.checkVersion(response.headers)
        guard (200..<300).contains(response.status) else { throw Self.refusal(response) }
    }

    func authorize(_ request: HTTPRequest) -> HTTPRequest {
        var request = request
        if let token { request.headers["Authorization"] = "Bearer \(token.secret)" }
        return request
    }

    /// Every answer carries `Ito-Protocol`. Until 1.0 the minor version must match exactly.
    static func checkVersion(_ headers: [String: String]) throws(RequestError) {
        guard let header = headers["ito-protocol"], let version = ProtocolVersion(header),
            version != .supported
        else { return }
        throw .protocolMismatch(server: version)
    }

    static func refusal(_ response: HTTPResponse) -> RequestError {
        let error = try? JSONDecoder().decode(ErrorResult.self, from: response.body).error
        let retryAfter = response.headers["retry-after"].flatMap(Double.init).map {
            Duration.milliseconds(Int(($0 * 1000).rounded()))
        }
        return .refused(status: response.status, error: error, retryAfter: retryAfter)
    }

    static func json(_ value: some Encodable) throws(RequestError) -> Data {
        do {
            return try JSONEncoder().encode(value)
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    /// A path with a query, its values percent-encoded (a `+` too, which servers read as a space).
    static func path(_ path: String, _ query: [String: String]) -> String {
        var components = URLComponents()
        components.path = path
        components.queryItems = query.sorted { $0.key < $1.key }.map {
            URLQueryItem(name: $0.key, value: $0.value)
        }
        let encoded = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return path + (encoded.map { "?" + $0 } ?? "")
    }

    static func segment(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(["/"])) ?? id
    }
}

extension ItoClient {
    /// The paths of the answers Ari keeps a copy of and shows at once, before asking again.
    enum Kept {
        static let desk = "/v0/desk"
        static let motions = "/v0/motion"
        static let made = "/v0/made"
        static let files = "/v0/files"
        static let inMind = "/v0/memory/in-mind"
        static let shelves = "/v0/memory/shelves"
        static let chapters = "/v0/memory/chapters"
        static let learnt = "/v0/memory/learnt"

        static func motion(_ id: MotionID) -> String {
            "/v0/motion/\(ItoClient.segment(id.rawValue))"
        }

        static func made(_ id: MadeID) -> String {
            "/v0/made/\(ItoClient.segment(id.rawValue))"
        }

        static func pages(on shelf: String) -> String {
            ItoClient.path("/v0/memory/pages", ["shelf": shelf])
        }

        static func page(_ address: PageAddress) -> String {
            ItoClient.path("/v0/memory/page", ["address": address.rawValue])
        }

        static func photo(_ name: String) -> String {
            "/v0/memory/media/\(ItoClient.segment(name))"
        }
    }
}

/// Why a request failed.
public enum RequestError: Error, Equatable, Sendable {
    /// It, or its answer, was lost on the way: the device is offline, the server is unreachable, or
    /// the connection dropped. Trying again is safe.
    case network(URLError.Code)
    /// The server refused it, with its reason when it gave one.
    case refused(status: Int, error: ServerError?, retryAfter: Duration?)
    /// The server speaks a protocol version this Ari doesn't.
    case protocolMismatch(server: ProtocolVersion)
    /// The answer couldn't be read.
    case unreadable(String)

    init(_ error: any Error) {
        if let error = error as? RequestError {
            self = error
        } else if let error = error as? URLError {
            self = .network(error.code)
        } else {
            self = .network(.unknown)
        }
    }

    /// Whether the same request may simply be sent again later: a lost request, a busy server
    /// (`429`) or a server-side failure (`5xx`). Every Ito command is safe to repeat.
    public var isTemporary: Bool {
        switch self {
        case .network: true
        case .refused(let status, _, _): status == 429 || status >= 500
        case .protocolMismatch, .unreadable: false
        }
    }

    /// How long the server asked Ari to wait, if it did.
    public var retryAfter: Duration? {
        if case .refused(_, _, let retryAfter) = self { retryAfter } else { nil }
    }

    /// The server's status code, if it answered.
    public var status: Int? {
        if case .refused(let status, _, _) = self { status } else { nil }
    }

    /// The server's reason, in its own words, if it gave one.
    public var serverError: ServerError? {
        if case .refused(_, let error, _) = self { error } else { nil }
    }
}

/// One tick on a made page, or `null` to take it back.
private struct MadeTickPatch: Encodable {
    let item: String
    let at: Timestamp?

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        var ticks = c.nestedContainer(keyedBy: Key.self, forKey: Key("ticks"))
        if let at {
            try ticks.encode(at, forKey: Key(item))
        } else {
            try ticks.encodeNil(forKey: Key(item))
        }
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

/// A choice for a place, as a merge patch: `null` takes the choice back.
private struct PlaceChoicePatch: Encodable {
    let places: [String: MotionTick?]

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        var items = c.nestedContainer(keyedBy: Key.self, forKey: Key("places"))
        for (place, choice) in places {
            if let choice {
                try items.encode(choice, forKey: Key(place))
            } else {
                try items.encodeNil(forKey: Key(place))
            }
        }
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}
