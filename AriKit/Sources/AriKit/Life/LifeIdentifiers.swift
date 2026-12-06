import Foundation

// The ids Life's screens pass around, as main's screens name them. Each is the server's text, kept
// opaque: a place's page and a person's page are pushed by these, so a page address can never be
// taken for a place's id.

/// An identifier from the protocol: opaque text, compared only for equality and never parsed.
public protocol OpaqueIdentifier:
    RawRepresentable<String>, Hashable, Sendable, Codable, CustomStringConvertible,
    ExpressibleByStringLiteral
{
    init(rawValue: String)
}

extension OpaqueIdentifier {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
    public init(stringLiteral value: String) { self.init(rawValue: value) }
    public var description: String { rawValue }
}

/// Where a page of Kumo's memory lives, such as `memory:people/leo` or `memory:journal/2026-10-25`.
/// Ari never builds one but a journal day's, only passes back what the server gave.
public struct PageAddress: OpaqueIdentifier, Identifiable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public var id: String { rawValue }
}

extension PageAddress {
    /// Past conversations, as a memory step names them: not a page you can open.
    public static let pastConversations = PageAddress("conversation:past")

    /// Whether it's a page of memory, which can be opened.
    public var isPage: Bool { rawValue.hasPrefix("memory:") }

    /// A readable name from the address alone, for a link whose page isn't loaded:
    /// `memory:places/lisbon-trip` reads "Lisbon trip".
    public var plainName: String {
        let last = rawValue.split(separator: "/").last ?? Substring(rawValue)
        let words = last.split(separator: ":").last.map(String.init) ?? String(last)
        let spaced = words.replacingOccurrences(of: "-", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}

/// A place, by the server's id for it, such as `p_1`.
public struct PlaceID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A person, by their People page's name in memory: `leo` for `memory:people/leo`, which is what
/// `GET /v1/people/{person}` takes.
public struct PersonID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// The person a People page's address names.
    public init(address: String) {
        rawValue = address.split(separator: "/").last.map(String.init) ?? address
    }

    /// Their People page.
    public var page: PageAddress { PageAddress("memory:people/\(rawValue)") }
}

/// A card's uid in your iCloud Contacts, as the server reads them. The phone's own ids differ.
public struct ContactUID: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A Contacts photo, by the card it's on: `GET /v1/people/photos/{contact}` gives its bytes.
public struct PhotoName: OpaqueIdentifier {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}
