import Foundation
import Testing

@testable import AriKit

/// Every answer and change ito-core recorded in `protocol/transcripts` reads into the types
/// generated from its spec: the app speaks exactly what the server says.
struct WireTranscriptTests {
    static let transcripts = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "protocol/transcripts")

    static func files() throws -> [URL] {
        let found = FileManager.default.enumerator(at: transcripts, includingPropertiesForKeys: nil)
        return (found?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "json" }
            .sorted { $0.path < $1.path }
    }

    static func template(for method: String, path: String) -> String? {
        let parts = path.split(separator: "?").first.map(String.init) ?? path
        let pieces = parts.split(separator: "/")
        return Wire.answerTypes.keys.first { key in
            let (verb, shape) = (key.prefix { $0 != " " }, key.drop { $0 != " " }.dropFirst())
            let expected = shape.split(separator: "/")
            guard verb == method, expected.count == pieces.count else { return false }
            return zip(expected, pieces).allSatisfy { $0.hasPrefix("{") || $0 == $1 }
        }
    }

    @Test func everyAnswerAndChangeReads() throws {
        let files = try Self.files()
        #expect(!files.isEmpty, "No transcripts at \(Self.transcripts.path)")
        var answers = 0
        var changes = 0
        for file in files {
            let transcript = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
            let steps = (transcript as? [String: Any])?["steps"] as? [[String: Any]] ?? []
            var asked: (method: String, path: String)?
            for step in steps {
                if let app = step["app"] as? [String: Any] {
                    asked = (app["method"] as? String ?? "", app["path"] as? String ?? "")
                } else if let server = step["server"] as? [String: Any],
                    let status = server["status"] as? Int, (200..<300).contains(status),
                    let body = server["body"], let asked,
                    let template = Self.template(for: asked.method, path: asked.path),
                    let type = Wire.answerTypes[template]
                {
                    let data = try JSONSerialization.data(
                        withJSONObject: body, options: [.fragmentsAllowed])
                    do {
                        _ = try Wire.decodeNow(type, from: data)
                        answers += 1
                    } catch {
                        Issue.record("\(file.lastPathComponent): \(template): \(error)")
                    }
                } else if let event = step["event"] {
                    let data = try JSONSerialization.data(withJSONObject: event)
                    do {
                        let change = try Wire.decodeNow(Wire.Change.self, from: data)
                        if case .unknown(let kind) = change {
                            Issue.record("\(file.lastPathComponent): unknown change \(kind)")
                        }
                        changes += 1
                    } catch {
                        Issue.record("\(file.lastPathComponent): change: \(error)")
                    }
                }
            }
        }
        #expect(answers > 100)
        #expect(changes > 100)
    }
}
