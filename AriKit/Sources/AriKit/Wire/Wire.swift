import Foundation

/// ito-core's protocol in Swift: the types in `Generated.swift` come from `protocol/openapi.json`,
/// written by `tools/wire.py`. Everything here is what they stand on.
public enum Wire {
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parseMoment(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "\(text) isn't a time with an offset.")
            }
            return date
        }
        return decoder
    }()

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(moment(date))
        }
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    /// Decodes an answer off the main thread, so a long page never costs a frame.
    @concurrent
    public static func decode<Value: Decodable & Sendable>(
        _ type: Value.Type, from data: Data
    ) async throws(ItoProblem) -> Value {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    /// Decodes on the caller's thread, for what's already off the main thread.
    public static func decodeNow<Value: Decodable>(
        _ type: Value.Type, from data: Data
    ) throws(ItoProblem) -> Value {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    public static func encode<Value: Encodable>(_ value: Value) throws(ItoProblem) -> Data {
        do {
            return try encoder.encode(value)
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    /// A time as the server writes and reads it: ISO 8601 in UTC, with milliseconds.
    public static func moment(_ date: Date) -> String {
        date.formatted(withMilliseconds)
    }

    static func parseMoment(_ text: String) -> Date? {
        (try? withMilliseconds.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }

    private static let withMilliseconds = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// A path segment, escaped: ids are plain, but a calendar uid can hold `@` or `/`.
    public static func segment(_ text: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text
    }
}

/// Any JSON, for the few places the protocol leaves open, such as a step's facts.
public enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let fields) = self { fields[key] } else { nil }
    }

    public var text: String? {
        if case .string(let value) = self { value } else { nil }
    }

    public var number: Double? {
        if case .number(let value) = self { value } else { nil }
    }

    public var items: [JSONValue] {
        if case .array(let value) = self { value } else { [] }
    }
}

/// A day as the server names it, `2026-12-04`, with no time or zone: compared as text, which
/// sorts the same as the days.
public struct Day: RawRepresentable, Codable, Hashable, Sendable, Comparable,
    ExpressibleByStringLiteral
{
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    /// The day a moment falls on, where you are.
    public init(_ date: Date, in zone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        rawValue = String(
            format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    public static func < (left: Day, right: Day) -> Bool { left.rawValue < right.rawValue }

    /// Its start, where you are; nil for text that isn't a day.
    public func start(in zone: TimeZone = .current) -> Date? {
        let parts = rawValue.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public func adding(days: Int, in zone: TimeZone = .current) -> Day {
        guard let start = start(in: zone) else { return self }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return Day(calendar.date(byAdding: .day, value: days, to: start) ?? start, in: zone)
    }
}
