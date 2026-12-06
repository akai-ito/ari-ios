import Foundation

/// A link from words to another page of memory: `ari-page:` and its address.
public enum PageLink {
    public static let scheme = "ari-page"

    public static func url(_ address: String) -> URL? {
        URL(string: "\(scheme):\(address)")
    }

    public static func address(_ url: URL) -> String? {
        guard url.scheme == scheme else { return nil }
        return String(url.absoluteString.dropFirst(scheme.count + 1))
    }
}

/// A name in a reply linked to what Kumo keeps: a page in memory (`memory:people/leo`), a thing in
/// motion (`motion:mo_1`) or a page Kumo made (`made:mp_1`). Tapping one opens a card about it.
public enum NameLink: Hashable, Sendable, Identifiable {
    case memory(String)
    case motion(String)
    case made(String)

    /// Reads a link; `nil` for anything else, such as the web.
    public init?(_ url: URL) {
        let text = url.absoluteString
        if text.hasPrefix("memory:"), text.count > 7 {
            self = .memory(text)
        } else if text.hasPrefix("motion:"), text.count > 7 {
            self = .motion(String(text.dropFirst(7)))
        } else if text.hasPrefix("made:"), text.count > 5 {
            self = .made(String(text.dropFirst(5)))
        } else {
            return nil
        }
    }

    public var id: String {
        switch self {
        case .memory(let address): address
        case .motion(let motion): "motion:\(motion)"
        case .made(let made): "made:\(made)"
        }
    }

    /// Whether a link's scheme is one of these, for a dotted underline.
    public static func isName(_ url: URL) -> Bool {
        ["memory", "motion", "made"].contains(url.scheme ?? "")
    }
}

/// A moment in a recording: `recording:<attachment>?t=<seconds>`.
public enum RecordingLink {
    public static let scheme = "recording"
}

extension Wire.SharedLink {
    /// Where it goes, when the link reads as one.
    public var address: URL? { URL(string: url) }

    /// The host without `www.`, such as `fernway.example`, or the link itself.
    public var host: String {
        guard let host = address?.host() else { return url }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
