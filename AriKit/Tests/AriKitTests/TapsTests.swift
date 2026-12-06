import Foundation
import Testing

@testable import AriKit

/// What a tap on one of Kumo's blocks sends, and how the chat reads it back: the words first, a
/// block saying exactly what you tapped, and your latest choice on each proposed change.
@MainActor
@Suite("Taps")
struct TapsTests {
    @Test("a tap's message is its words, then its block; the chat shows only the words")
    func message() throws {
        let decision = YourTap.decision(.init(message: "m_1", item: "dentist", choice: .accept))
        let text = decision.message(saying: "Add · Dentist on Friday")
        #expect(text.hasPrefix("Add · Dentist on Friday\n\n```ari:decision\n"))
        #expect(YourTap.taps(in: text) == [decision])
        #expect(YourTap.words(of: text) == "Add · Dentist on Friday")
        let attach = YourTap.attach(.init(file: "sf_1", version: 2))
        #expect(YourTap.taps(in: attach.message(saying: "Use version 2")) == [attach])
        #expect(YourTap.words(of: "Just words") == "Just words")
    }

    @Test("proposed changes read as a block of their own, each row with its verb")
    func proposals() throws {
        let shape = ReplyShape(
            language: "ari:proposals",
            json: """
                {"title":"What I'd change","items":[{"id":"dentist","kind":"calendar",\
                "title":"Dentist, Fri 09:30","verb":"Add","done":"Added to your calendar"}]}
                """)
        guard case .proposals(let proposals)? = shape else {
            Issue.record("not proposals")
            return
        }
        #expect(proposals.title == "What I'd change")
        #expect(proposals.items.map(\.verb) == ["Add"] && proposals.items.first?.detail == nil)
    }

    @Test("your latest choice on each row wins, sending ones included, and Kumo works on it")
    func decisions() throws {
        let log = ThreadLog(thread: "main")
        func message(_ id: String, _ role: Wire.Role, _ text: String, _ position: Int)
            -> Wire.Message
        {
            Wire.Message(
                id: id, thread: "main", turn: nil, role: role, kind: role == .kumo ? .reply : nil,
                text: text, at: Samples.date("2026-12-04T09:00:00Z"), position: position)
        }
        let accept = YourTap.decision(.init(message: "m_1", item: "a", choice: .accept))
        let undo = YourTap.decision(.init(message: "m_1", item: "a", choice: .undo))
        let other = YourTap.decision(.init(message: "m_0", item: "b", choice: .accept))
        log.put(message("m_1", .kumo, "Two changes", 1))
        log.put(message("y_1", .you, accept.message(saying: "Add · A"), 2))
        log.put(message("y_2", .you, other.message(saying: "Add · B"), 3))
        #expect(log.decisions(on: "m_1").mapValues(\.choice) == ["a": .accept])
        #expect(log.decisions(on: "m_1")["a"]?.sent == "y_1")
        let sending = Wire.NewMessage(id: "y_3", text: undo.message(saying: "Undo · A"))
        #expect(log.decisions(on: "m_1", sending: [sending])["a"]?.choice == .undo)
        #expect(log.isWorking(on: "y_3", sending: [sending]))
        // No turn running: Kumo has done what it was asked.
        #expect(!log.isWorking(on: "y_1"))
    }
}
