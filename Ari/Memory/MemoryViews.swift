import AriKit
import SwiftUI

/// A shelf, as a navigation value.
struct ShelfRoute: Hashable {
    let shelf: String
}

/// One page, read-only, drawn from Ari's Markdown: the pages it links to as chips on top, then
/// the present, then *Earlier*, with the photos it keeps where the story shows them. Names in the
/// words open their pages.
struct PageView: View {
    let memory: Memory?
    let address: PageAddress

    @Environment(Store.self) private var store
    @State private var page: MemoryPage?
    @State private var problem: String?
    /// A page opened from a name in the words.
    @State private var opened: PageAddress?

    /// When to read the page again: once there's a server to ask, and whenever it changes.
    private struct Opening: Equatable {
        let ready: Bool
        let changed: Date?
    }

    var body: some View {
        if let page, let facts = page.chapter {
            ChapterView(page: page, facts: facts, memory: memory)
        } else {
            reading
        }
    }

    private var reading: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let page {
                    if !page.links.isEmpty {
                        WrappingStack(spacing: 8) {
                            ForEach(page.links, id: \.address) { link in
                                NavigationLink(value: link.address) {
                                    PageChip(title: link.title)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    PageStory(page: page, memory: memory)
                    Text(Self.stamp(page))
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                    Text("\(LeadName.current) keeps this page. To change it, just say so.")
                        .font(.caption)
                        .foregroundStyle(.ariTertiary)
                        .padding(.top, 8)
                } else if let problem {
                    Text(problem).foregroundStyle(.ariSecondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(.ariBackground)
        .navigationTitle(page?.title ?? "")
        .opensPageLinks { opened = $0 }
        .navigationDestination(item: $opened) { PageView(memory: memory, address: $0) }
        // Again once there's a server to ask, when the page opened first, and whenever the page
        // changes.
        .task(id: Opening(ready: memory != nil, changed: store.pages[address.rawValue]?.changedAt))
        {
            guard let memory else { return }
            // The page as it was kept the last time it opened shows at once, while it's asked for.
            if page == nil { page = memory.keptPage(address) }
            do throws(ItoProblem) {
                page = try await memory.page(address)
            } catch {
                if page == nil { problem = "Couldn't load this page: \(error.title)" }
            }
        }
    }
}

extension PageView {
    /// "People · as of yesterday": its shelf, and how fresh it is when the server says.
    static func stamp(_ page: MemoryPage) -> String {
        let shelf = LibraryHome.title(ofShelf: page.shelf)
        guard let changed = page.changedAt else { return shelf }
        return "\(shelf) · as of \(LibraryHome.ago(changed))"
    }
}

/// A page of memory by its address as the trail and a name's card have it: the Library's page.
struct MemoryPageView: View {
    let address: String

    @Environment(Memory.self) private var memory: Memory?

    var body: some View {
        // Shown in a sheet's own stack: its links push there.
        PageView(memory: memory, address: PageAddress(address))
            .modifier(KeptDestinations(memory: memory))
    }
}

/// A linked page, named: outlined like an option, in your hand.
struct PageChip: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.footnote)
            .foregroundStyle(.ariSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().strokeBorder(.ariLine, lineWidth: 1))
            .contentShape(Capsule())
    }
}

/// A link from a page's words to another page: `ari-page:` and its address.
extension PageLink {
    static func url(_ address: PageAddress) -> URL? {
        url(address.rawValue)
    }

    static func page(_ url: URL) -> PageAddress? {
        address(url).map(PageAddress.init)
    }

    /// A page's words as the Library shows them: stamps quiet, and each linked page linked where
    /// the words first name it, by its title or another name.
    static func reading(_ page: MemoryPage) -> ReplyDocument {
        ReplyDocument(markdown: page.markdown)
            .quietingStamps()
            .linking(
                page.links.compactMap { link in
                    url(link.address).map { ([link.title] + link.aliases, $0) }
                })
    }
}

extension View {
    /// Opens a page of memory when its name is tapped in the words; any other link opens as usual.
    func opensPageLinks(_ open: @escaping (PageAddress) -> Void) -> some View {
        environment(
            \.openURL,
            OpenURLAction { url in
                guard let address = PageLink.page(url) else { return .systemAction }
                open(address)
                return .handled
            })
    }
}

/// What one memory update changed: the page's present as it now reads, and what moved to
/// *Earlier*. Fetched when you open the step, since the trail never carries a page's words.
struct PageChangeView: View {
    var memory: Memory?
    let change: String

    @Environment(Memory.self) private var kept: Memory?

    @State private var loaded: PageChange?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let loaded {
                if loaded.after == nil {
                    Text("Forgotten.").font(.footnote).foregroundStyle(.ariTertiary)
                } else {
                    ReplyView(
                        document: ReplyDocument(markdown: loaded.present), position: .infinity,
                        tone: .note)
                }
                let moved = loaded.movedToEarlier
                if !moved.isEmpty {
                    Divider().overlay(Color.ariLine)
                    Text("Moved to Earlier").font(.caption.weight(.semibold))
                        .foregroundStyle(.ariTertiary)
                    ForEach(moved, id: \.self) { line in
                        Text(line.trimmingPrefix("- ")).font(.footnote).foregroundStyle(
                            .ariTertiary)
                    }
                }
            } else if let problem {
                Text(problem).font(.footnote).foregroundStyle(.ariTertiary)
            } else {
                ProgressView()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ariSurface, in: .rect(cornerRadius: 12, style: .continuous))
        .task {
            guard let memory = memory ?? kept, loaded == nil else { return }
            do throws(ItoProblem) {
                loaded = try await memory.change(change)
            } catch {
                problem = "Couldn't load what changed: \(error.title)"
            }
        }
    }
}
