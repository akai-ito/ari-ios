import AriKit
import CoreSpotlight

/// Ari's pages in your device's search: each by its title and Ari's line on what it is now, opening
/// straight to the page. The index stays on the device, and holds only the server Ari is
/// connected to now.
enum Spotlight {
    nonisolated static let domain = "memory"

    /// Indexes the pages Ari knows of, in place of what was there: only those new or changed since
    /// the last time, and takes out those gone. Deleting and indexing every page on every launch
    /// was work for the phone each time Ito opened. Away from the main thread.
    static func index(_ memory: Memory) async {
        var pages = memory.inMind.map { page in
            Page(address: page.address, title: page.title, line: page.gist, markdown: page.markdown)
        }
        for shelf in memory.shelfPages.values {
            pages += shelf.map { Page(address: $0.address, title: $0.title, line: $0.gist) }
        }
        guard !pages.isEmpty else { return }
        await index(pages)
    }

    /// Takes every page out of the device's search, as while the You tab is hidden.
    static func clear() async {
        UserDefaults.standard.removeObject(forKey: indexedKey)
        try? await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [domain]
        )
    }

    /// The page a search result opens, from the activity Spotlight hands Ari.
    static func page(from activity: NSUserActivity) -> PageAddress? {
        (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).map(PageAddress.init)
    }

    /// A page as the search shows it.
    private nonisolated struct Page: Sendable {
        let address: PageAddress
        let title: String
        let line: String?
        /// For a page without a line: its words, for its first paragraph.
        var markdown: String?

        /// What the search shows of it, to tell a page that changed from one that didn't.
        func shown(line: String?) -> String { title + "\u{1F}" + (line ?? "") }
    }

    /// What was last indexed: each page's address and what the search shows of it.
    private nonisolated static let indexedKey = "spotlight.memory"

    @concurrent
    private static func index(_ pages: [Page]) async {
        let defaults = UserDefaults.standard
        let before = defaults.dictionary(forKey: indexedKey) as? [String: String]
        var now: [String: String] = [:]
        var changed: [CSSearchableItem] = []
        for page in pages {
            let line = page.line ?? page.markdown.flatMap(firstLine)
            let shown = page.shown(line: line)
            let id = page.address.rawValue
            now[id] = shown
            if before?[id] != shown {
                changed.append(item(page.address, title: page.title, line: line))
            }
        }
        let index = CSSearchableIndex.default()
        do {
            if let before {
                let gone = before.keys.filter { now[$0] == nil }
                if !gone.isEmpty { try await index.deleteSearchableItems(withIdentifiers: gone) }
            } else {
                // Nothing kept of the last time, as on the first launch with this: start clean.
                try await index.deleteSearchableItems(withDomainIdentifiers: [domain])
            }
            if !changed.isEmpty { try await index.indexSearchableItems(changed) }
            defaults.set(now, forKey: indexedKey)
        } catch {
            // Indexed again in full next time.
            defaults.removeObject(forKey: indexedKey)
        }
    }

    private nonisolated static func item(_ address: PageAddress, title: String, line: String?)
        -> CSSearchableItem
    {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = title
        attributes.contentDescription = line
        return CSSearchableItem(
            uniqueIdentifier: address.rawValue, domainIdentifier: domain,
            attributeSet: attributes)
    }

    /// A page's first paragraph, as plain words, for a page Ari hasn't written a line for.
    private nonisolated static func firstLine(_ markdown: String) -> String? {
        let document = ReplyDocument(markdown: markdown).quietingStamps()
        return document.blocks.first { $0.kind == .paragraph }.map { block in
            block.runs.filter { !$0.style.contains(.stamp) }.map(\.text).joined()
        }
    }
}
