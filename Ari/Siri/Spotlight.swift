import AriKit
import CoreSpotlight
import Foundation

/// Memory's pages in Spotlight, by title and gist: only those new or changed since the last time
/// are indexed, and those gone are taken out (AGENTS.md).
@MainActor
enum Spotlight {
    private static var indexed: [String: Date] = [:]
    static let domain = "memory"

    static func update(_ pages: [String: Wire.PageRef]) {
        let fresh = pages.values.filter { page in
            guard let changed = page.changedAt else { return indexed[page.address] == nil }
            return indexed[page.address].map { $0 < changed } ?? true
        }
        let gone = indexed.keys.filter { pages[$0] == nil }
        guard !fresh.isEmpty || !gone.isEmpty else { return }
        let items = fresh.map { page in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = page.title
            attributes.contentDescription = page.gist
            return CSSearchableItem(
                uniqueIdentifier: page.address, domainIdentifier: domain, attributeSet: attributes)
        }
        for page in fresh { indexed[page.address] = page.changedAt ?? .now }
        for address in gone { indexed[address] = nil }
        let index = CSSearchableIndex.default()
        if !items.isEmpty { index.indexSearchableItems(items) }
        if !gone.isEmpty { index.deleteSearchableItems(withIdentifiers: Array(gone)) }
    }
}
