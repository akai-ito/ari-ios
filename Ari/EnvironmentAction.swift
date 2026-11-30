import AriKit
import Foundation

/// Something to do, handed down the environment, equal while it comes from the same giver for the
/// same purpose. SwiftUI can't compare closures: a closure made in a view's body is new each time
/// that view redraws, and redraws everything reading it with it. So a closure goes down the
/// environment in one of these, or in a struct of its own made equatable on what matters, as
/// ``AskKumo`` and ``DeskItems`` are. (Swift rules)
struct EnvironmentAction<Input>: Equatable {
    /// What it's equal by: who gives it, and anything that changes what it does.
    let key: AnyHashable
    let perform: (Input) -> Void

    init(_ key: AnyHashable, perform: @escaping (Input) -> Void) {
        self.key = key
        self.perform = perform
    }

    func callAsFunction(_ input: Input) { perform(input) }

    static func == (a: EnvironmentAction, b: EnvironmentAction) -> Bool { a.key == b.key }
}

extension EnvironmentAction where Input == Void {
    func callAsFunction() { perform(()) }
}

/// An attachment's bytes, from the server or the device's cache: equal while it's the same
/// session's.
struct AttachmentBytes: Equatable {
    let session: Session

    func callAsFunction(_ id: AttachmentID) async -> Data? {
        await session.bytes(of: id)
    }

    static func == (a: AttachmentBytes, b: AttachmentBytes) -> Bool { a.session === b.session }
}
