import Foundation
import Testing

@testable import AriKit

/// The store applied to what ito-core really sends: every transcript's changes, in order.
@MainActor
struct StoreTests {
    static func changes(in file: URL) throws -> [Wire.Change] {
        let transcript = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        let steps = (transcript as? [String: Any])?["steps"] as? [[String: Any]] ?? []
        return try steps.compactMap { $0["event"] }.map {
            try Wire.decodeNow(Wire.Change.self, from: JSONSerialization.data(withJSONObject: $0))
        }
    }

    @Test func everyTranscriptsChangesApply() throws {
        for file in try WireTranscriptTests.files() {
            let store = Store()
            let changes = try Self.changes(in: file)
            for change in changes { store.apply(change) }
            let newest = changes.compactMap(\.id).max() ?? 0
            #expect(store.cursor == newest, "\(file.lastPathComponent)")
        }
    }

    @Test func aStreamedReplyEndsAsTheServerSaysIt() throws {
        let store = Store()
        let message = Wire.Message(
            id: "m1", thread: "main", turn: "t1", role: .kumo, kind: .reply, text: "",
            at: .now, position: 1, outcome: nil)
        store.apply(.message(.put(Wire.MessagePut(id: 1, at: .now, key: "m1", value: message))))
        for (id, offset, text) in [
            (2, 0, "Hello"), (3, 5, ", Mira"), (4, 5, ", Mira"), (5, 11, "!"),
        ] {
            store.apply(
                .message(
                    .append(
                        Wire.MessageAppend(id: id, at: .now, key: "m1", offset: offset, text: text))
                ))
        }
        #expect(store.log("main").messages.first?.text == "Hello, Mira!")
    }

    @Test func aChangeOlderThanItsReadIsAlreadyIn() throws {
        let store = Store()
        let card = Wire.Card(
            id: "c1", kind: .question, at: .now, title: "Lunch?", options: [], allowsText: true,
            state: .waiting, slots: [])
        store.take(Wire.DeskRead(line: nil, plans: [], waiting: [card], handled: 0, cursor: 10))
        store.apply(.card(.delete(Wire.CardDelete(id: 9, at: .now, key: "c1"))))
        #expect(store.cards["c1"] != nil)
        store.apply(.card(.delete(Wire.CardDelete(id: 11, at: .now, key: "c1"))))
        #expect(store.cards["c1"] == nil)
    }

    @Test func theCopyComesBackAsItWas() async throws {
        let store = Store()
        for file in try WireTranscriptTests.files() {
            for change in try Self.changes(in: file) { store.apply(change) }
        }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let copy = StoreCopy(directory: folder)
        await copy.save(store.snapshot())
        let kept = try #require(await copy.load())
        let restored = Store()
        restored.restore(kept)
        #expect(restored.cursor == store.cursor)
        #expect(restored.threads == store.threads)
        #expect(restored.motions == store.motions)
        try? FileManager.default.removeItem(at: folder)
    }
}
