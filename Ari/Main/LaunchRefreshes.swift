import AriKit
import Foundation

/// What Ito asks the server as it opens, by what's on screen: the parts the open place shows ask
/// at once, and the rest follow one at a time. Opening used to start seven refreshes together, with
/// the event stream and the first frames, so what you were looking at waited behind what you
/// weren't. Each part asks once per launch; a place you open early asks for its parts then. What
/// follows the event stream asks for itself on the stream's snapshot, so once a snapshot has come
/// it isn't asked twice.
@MainActor
final class LaunchRefreshes {
    enum Part: CaseIterable {
        case dreams, motions, made, voices, memory, places
    }

    private var asked: Set<Part> = []
    /// The parts whose asking is over, answered or not.
    private var answered: Set<Part> = []
    private var work: [Part: @MainActor () async -> Void] = [:]
    /// Whether the event stream has been live since Ito opened.
    private var hasBeenLive = false
    private weak var session: Session?
    /// The session's snapshots when the models began to follow it.
    private var snapshotsBefore = 0

    /// The parts whose models ask again on each of the stream's snapshots.
    static let followStream: Set<Part> = [.dreams, .motions, .made]

    /// What each place shows from the parts. The Desk's moon and sun come from the dream; Chat
    /// has the pinned line, Kumo's made pages and Talk; Life has places, the Library, what's going
    /// on and what Kumo made.
    static func parts(for place: MainView.Place) -> [Part] {
        switch place {
        case .desk: [.dreams]
        case .chat: [.motions, .made, .voices]
        case .life: [.places, .memory, .motions, .made]
        }
    }

    /// The models follow `session` from now on: a snapshot after this has them ask for themselves.
    func follow(_ session: Session) {
        guard self.session !== session else { return }
        self.session = session
        snapshotsBefore = session.snapshots
    }

    /// What asking for each part does, once the models are made.
    func prepare(_ part: Part, _ refresh: @escaping @MainActor () async -> Void) {
        work[part] = refresh
    }

    /// Asks for what `place` shows, together, then for everything else, one part at a time.
    func start(showing place: MainView.Place) async {
        await show(place)
        for part in Part.allCases {
            await ask([part])
        }
    }

    /// `place` came on screen: what it shows and hasn't asked for yet asks now, together.
    func show(_ place: MainView.Place) async {
        await ask(Self.parts(for: place))
    }

    /// Whether the voice needs asking again now the stream is live. The first time, opening asks
    /// already, unless that asking is over and Talk still doesn't know whether the server can
    /// talk; after that, the voice may have changed while the stream was down.
    func voicesAgainOnLive(knowsVoice: Bool) -> Bool {
        defer { hasBeenLive = true }
        return hasBeenLive || (!knowsVoice && answered.contains(.voices))
    }

    private func ask(_ parts: [Part]) async {
        var fresh = parts.filter { !asked.contains($0) && work[$0] != nil }
        asked.formUnion(fresh)
        if let session, session.snapshots > snapshotsBefore {
            fresh.removeAll { Self.followStream.contains($0) }
        }
        await withTaskGroup(of: Part.self) { group in
            for part in fresh {
                guard let refresh = work[part] else { continue }
                // Started here, on the main thread, as far as its request: a task of its own would
                // wait for the main thread, busiest with the first frames.
                group.addImmediateTask {
                    await refresh()
                    return part
                }
            }
            for await part in group { answered.insert(part) }
        }
    }
}
