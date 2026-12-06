import Foundation
import Observation

/// What Settings' model picker shows: the models the engine offers and the current choice, kept up
/// to date as you choose. A refresh that fails keeps what was shown before.
@MainActor
@Observable
public final class Models {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var offered: [ModelOption] = []
    public private(set) var load = Load.loading
    /// A choice on its way to the server, so the picker can wait for it.
    public private(set) var choosing: ModelChoice?

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
    }

    /// Every model and the current choice: the settings', or the engine's default until one is
    /// made.
    public var list: ModelList? {
        guard load == .loaded else { return nil }
        let fallback = offered.first(where: \.isDefault) ?? offered.first
        let model = store.settings?.model ?? fallback?.id ?? ""
        let chosenModel = offered.first { $0.id == model } ?? fallback
        let effort = store.settings?.effort?.rawValue ?? chosenModel?.defaultEffort ?? ""
        return ModelList(models: offered, chosen: ModelChoice(model: model, effort: effort))
    }

    /// The chosen model, if the engine still offers it.
    public var chosenModel: ModelOption? {
        guard let list else { return nil }
        return list.models.first { $0.id == list.chosen.model }
    }

    public func refresh() async {
        do throws(ItoProblem) {
            offered = try await ito.listModels().models.map(ModelOption.init(wire:))
            load = .loaded
        } catch {
            if offered.isEmpty { load = .failed(error.title) }
        }
    }

    /// Chooses a model and effort for the whole server.
    public func choose(_ choice: ModelChoice) async throws(ItoProblem) {
        guard var settings = store.settings else { return }
        choosing = choice
        defer { choosing = nil }
        settings.model = choice.model
        settings.effort = Wire.Effort(rawValue: choice.effort)
        let kept = try await ito.putSettings(settings)
        store.take(Wire.SettingsRead(settings: kept, cursor: store.cursor))
    }

    /// The effort to keep when switching to `model`: the same step if it has one, else its default.
    public func effort(keepingStepFor model: ModelOption) -> String {
        guard let list, let current = list.models.first(where: { $0.id == list.chosen.model }),
            let step = ThinkingStep.of(list.chosen.effort, among: current.efforts.map(\.id))
        else { return model.defaultEffort }
        let ids = model.efforts.map(\.id)
        return ids.first { ThinkingStep.of($0, among: ids) == step } ?? model.defaultEffort
    }
}

/// Memory's backup to GitHub, for Settings: as the store has it, and starting, stopping and
/// following a backup under way.
@MainActor
@Observable
public final class Backup {
    public private(set) var busy = false
    /// Why the last refresh couldn't reach the server.
    public private(set) var refreshProblem: String?

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
    }

    public var status: Wire.Backup? { store.backup }

    /// Asks the server again. If it can't, what was shown stays, and ``refreshProblem`` says why.
    public func refresh() async {
        do throws(ItoProblem) {
            store.take(backup: try await ito.readBackup())
            refreshProblem = nil
        } catch {
            refreshProblem = error.title
        }
    }

    /// Starts backing up to GitHub, or starts over: the answer holds the code to enter.
    public func start() async throws(ItoProblem) {
        busy = true
        defer { busy = false }
        store.take(backup: try await ito.backUpMemory())
    }

    /// Forgets the server's GitHub tokens; the repository stays.
    public func disconnect() async throws(ItoProblem) {
        busy = true
        defer { busy = false }
        store.take(backup: try await ito.stopBackup())
    }

    /// Follows a backup under way, asking every couple of seconds until it settles, or the task is
    /// cancelled.
    public func follow(every interval: Duration = .seconds(2)) async {
        while !Task.isCancelled, status.map(Self.isUnderway) == true {
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    static func isUnderway(_ backup: Wire.Backup) -> Bool {
        [.connecting, .installing].contains(backup.state)
    }
}

extension Wire.Backup {
    /// Backed up through the GitHub app, to a repository Ito knows, rather than to a remote set up
    /// on the server by hand.
    public var isThroughApp: Bool { repository != nil }
    /// The page where you enter the code.
    public var codeURL: URL? { url.flatMap(URL.init(string:)) }
    public var repositoryURL: URL? { repositoryUrl.flatMap(URL.init(string:)) }
    /// Where you install the app on the repository.
    public var installURL: URL? { installUrl.flatMap(URL.init(string:)) }
    /// Where you make the repository first, when there's none yet.
    public var newRepositoryURL: URL? { newRepositoryUrl.flatMap(URL.init(string:)) }
}
