import Foundation
import Observation

/// What Kumo can know about and do, for Settings › Capabilities: the store's capabilities as
/// Settings draws them, and switching, setting up and signing in, through the server.
@MainActor
@Observable
public final class Capabilities {
    public enum Load: Equatable, Sendable {
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var load = Load.loading
    /// Capabilities being switched on or off.
    public private(set) var switching: Set<String> = []

    @ObservationIgnored private let ito: Ito
    @ObservationIgnored private let store: Store

    public init(ito: Ito, store: Store) {
        self.ito = ito
        self.store = store
        if store.hasRead(.capability) { load = .loaded }
    }

    /// Every capability, in a steady order: those that need you first, then by title.
    public var all: [Capability] {
        store.capabilities.values.map(Capability.init(wire:))
            .sorted {
                ($0.state == .needsYou ? 0 : 1, $0.title) < (
                    $1.state == .needsYou ? 0 : 1, $1.title
                )
            }
    }

    public var domains: [Capability] { all.filter { $0.kind == .domain } }
    public var hands: [Capability] { all.filter { $0.kind != .domain } }

    public func capability(_ id: String) -> Capability? {
        store.capabilities[id].map(Capability.init(wire:))
    }

    /// Asks the server for the list again.
    public func refresh() async {
        do throws(ItoProblem) {
            store.take(try await ito.listCapabilities())
            load = .loaded
        } catch {
            if store.capabilities.isEmpty { load = .failed(error.title) }
        }
    }

    /// Switches a capability on (with what's saved) or off. Off keeps its data.
    public func setOn(_ id: String, _ on: Bool) async throws(ItoProblem) {
        switching.insert(id)
        defer { switching.remove(id) }
        let changed =
            on
            ? try await ito.setUpCapability(Wire.Setup(values: [:]), capability: id)
            : try await ito.turnOffCapability(capability: id)
        store.take(capability: changed)
    }

    /// Saves setup. Passwords left out keep the ones saved.
    @discardableResult
    public func save(_ id: String, values: [String: SetupValue]) async throws(ItoProblem)
        -> Capability
    {
        let changed = try await ito.setUpCapability(
            Wire.Setup(values: values.mapValues(\.words)), capability: id)
        store.take(capability: changed)
        return Capability(wire: changed)
    }

    /// Whether the server can test values before they're saved. Setup saves them and says what's
    /// wrong instead, so *Test connection* stays hidden.
    public var canCheck: Bool { false }

    /// *Test connection*, with values that aren't saved yet: not offered by the server.
    public func check(_ id: String, values: [String: SetupValue]) async throws(ItoProblem)
        -> CheckResult
    {
        throw .unreadable("Your server can't test a connection before saving it.")
    }

    /// Starts signing in through the provider: a code to approve on its page. The stream brings
    /// the capability on once you have.
    public func connect(_ id: String, values: [String: SetupValue] = [:]) async throws(ItoProblem)
        -> CapabilityConnection
    {
        let started = try await ito.connectCapability(
            Wire.Setup(values: values.mapValues(\.words)), capability: id)
        guard let url = URL(string: started.url) else {
            throw .unreadable("The sign-in page's address didn't read as one.")
        }
        return CapabilityConnection(code: started.code, url: url, expiresAt: started.expiresAt)
    }
}
