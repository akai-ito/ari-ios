import Testing

@testable import AriKit

/// How the stream waits before trying again (#136): briefly after a stream that worked, doubling
/// with each failure in a row, never past the longest wait, and spread so phones don't all come
/// back at once.
@MainActor
@Suite("Reconnecting")
struct ReconnectingTests {
    @Test("after a stream that worked, it comes back almost at once")
    func afterWorking() {
        #expect(Sync.wait(after: 0) == .milliseconds(250))
    }

    @Test("each failure in a row doubles the wait, give or take a fifth")
    func doubling() {
        for (failures, seconds) in [(1, 1.0), (2, 2.0), (3, 4.0), (4, 8.0), (5, 16.0)] {
            let wait = Sync.wait(after: failures)
            #expect(wait >= .seconds(seconds * 0.8))
            #expect(wait <= .seconds(seconds * 1.2))
        }
    }

    @Test("however many failures, it never waits much past the longest wait")
    func capped() {
        for failures in [6, 10, 64] {
            #expect(Sync.wait(after: failures) <= Sync.longestWait * 1.2)
        }
    }
}
