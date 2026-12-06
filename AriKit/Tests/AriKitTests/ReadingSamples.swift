import Foundation

@testable import AriKit

/// Samples for the readings of things in motion and pages Kumo made, written as the server sends
/// them, and the transcripts' own answers.
enum Samples {
    struct Missing: Error, CustomStringConvertible {
        let description: String
    }

    /// A thing's detail as the server sends it, read as its page draws it. Samples leave out the
    /// cursor and what changed, and some leave out the motion's salience, pinned or version,
    /// filled in here.
    static func detail(_ json: String) throws -> MotionDetail {
        MotionDetail(reading: try wire(json))
    }

    static func wire(_ json: String) throws -> Wire.MotionDetail {
        let sample = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
        guard case .object(var fields) = sample, case .object(var motion)? = fields["motion"] else {
            throw Missing(description: "a sample without its motion")
        }
        let defaults: [String: JSONValue] = [
            "salience": .string("normal"), "pinned": .bool(true), "version": .number(1),
            "status": .string("active"),
        ]
        for (key, value) in defaults where motion[key] == nil || motion[key] == .null {
            motion[key] = value
        }
        if motion["changed_at"] == nil { motion["changed_at"] = motion["started_at"] }
        fields["motion"] = .object(motion)
        if fields["state"] == nil { fields["state"] = .object([:]) }
        if fields["changes"] == nil { fields["changes"] = .array([]) }
        fields["cursor"] = .number(1)
        let data = try JSONEncoder().encode(JSONValue.object(fields))
        return try Wire.decodeNow(Wire.MotionDetail.self, from: data)
    }

    /// One kind's content on its own.
    static func shape<Shape: Decodable>(_ json: String, _ type: Shape.Type) throws -> Shape {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    /// A moment as the server writes one.
    static func date(_ text: String) -> Date {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(text))
            ?? (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
            ?? .distantPast
    }

    /// A thing in motion, as the list and the stream carry it.
    static func motion(
        _ id: String, _ kind: MotionKind, _ salience: Wire.Salience = .normal,
        outcome: Wire.MotionOutcome? = nil, changed: String = "2026-11-10T09:00:00Z",
        ended: String? = nil, pinned: Bool = true, version: Int = 1
    ) -> Wire.Motion {
        Wire.Motion(
            id: id, kind: kind.rawValue, title: id, summary: "",
            status: ended == nil ? .active : .done, pinned: pinned, salience: salience,
            version: version, startedAt: date("2026-10-01T09:00:00Z"), changedAt: date(changed),
            doneAt: ended.map(date), outcome: outcome)
    }

    /// What the server answered the app's request in one of ito-core's transcripts.
    static func answer(in transcript: String, to path: String) throws -> Data {
        let file = WireTranscriptTests.transcripts.appending(path: transcript)
        let read = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        let steps = (read as? [String: Any])?["steps"] as? [[String: Any]] ?? []
        for (index, step) in steps.enumerated() {
            guard let app = step["app"] as? [String: Any], app["path"] as? String == path,
                index + 1 < steps.count,
                let server = steps[index + 1]["server"] as? [String: Any],
                let body = server["body"]
            else { continue }
            return try JSONSerialization.data(withJSONObject: body)
        }
        throw Missing(description: "no answer to \(path) in \(transcript)")
    }
}
