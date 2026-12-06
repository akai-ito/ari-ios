import Foundation

extension Wire.MemoryChangeDetail {
    /// Whether the change took the page away.
    public var isForgotten: Bool { after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The present as the page now reads: everything above its *Earlier* section.
    public var present: String { Self.split(after).present }

    /// The lines that moved into *Earlier* with this update.
    public var movedToEarlier: [String] {
        let old = Set(Self.split(before).earlier)
        return Self.split(after).earlier.filter { !old.contains($0) }
    }

    /// A page's Markdown, cut at its `## Earlier` heading.
    static func split(_ markdown: String) -> (present: String, earlier: [String]) {
        var present: [Substring] = []
        var earlier: [String] = []
        var inEarlier = false
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.trimmingCharacters(in: .whitespaces).lowercased() == "## earlier" {
                inEarlier = true
            } else if inEarlier {
                let item = line.trimmingCharacters(in: .whitespaces)
                if !item.isEmpty { earlier.append(item) }
            } else {
                present.append(line)
            }
        }
        return (
            present.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), earlier
        )
    }
}

extension PageSummary {
    /// Whether it's a page of memory, which can be opened, rather than past conversations.
    public var isPage: Bool { address.hasPrefix("memory:") }
}
