import AriKit
import SwiftUI

/// The Library's front page, as Ari's notebook, read as a reflection: what's going on now, in a few
/// lines you can read at a glance, the other pages always in mind (what used to open from the
/// character in the chat), the chapters of your life, what Kumo learnt about you lately, then the
/// shelves, each with its glyph.
struct LibraryHome: View {
    let memory: Memory

    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                OfflineLine()
                switch memory.load {
                case .failed(let error):
                    Text("Couldn't reach your server: \(error.title)")
                        .foregroundStyle(.ariSecondary)
                case .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .loaded where memory.inMind.isEmpty && memory.shelves.isEmpty:
                    Text(
                        "Nothing yet. As you talk, \(LeadName.current) keeps what matters here, and you can see all of it."
                    )
                    .font(.ariBody)
                    .foregroundStyle(.ariTertiary)
                case .loaded:
                    inMind
                    ChaptersRow(memory: memory)
                    LearntLately(lines: memory.learnt)
                    if !memory.shelves.isEmpty || madeCount > 0 { shelves }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task { await memory.refresh() }
        .refreshable { await memory.refresh() }
    }

    @ViewBuilder
    private var inMind: some View {
        let now = memory.inMind.first { $0.shelf == "now" }
        let others = memory.inMind.filter { $0.shelf != "now" }
        VStack(alignment: .leading, spacing: 12) {
            if let now { NowCard(page: now) }
            if !others.isEmpty {
                WrappingStack(spacing: 8) {
                    Text(now == nil ? "In mind" : "Also in mind")
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                        .padding(.vertical, 6)
                    ForEach(others) { page in
                        NavigationLink(value: page.address) { PageChip(title: page.title) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Shelves").font(.ariHeading).foregroundStyle(.ariText)
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                ForEach(Self.ordered(memory.shelves)) { shelf in
                    ShelfTile(shelf: shelf)
                }
                // What Kumo made you, beside what it knows.
                if madeCount > 0 {
                    MadeShelfTile(count: madeCount)
                }
            }
        }
    }

    /// The pages Kumo made you and the documents it showed you, on the Made shelf.
    private var madeCount: Int { store.made.count + store.files.count }

    /// The shelves you'll reach for most first.
    private static func ordered(_ shelves: [Shelf]) -> [Shelf] {
        let order = ["people", "projects", "journal", "groups", "goals", "topics", "places"]
        return shelves.sorted {
            (order.firstIndex(of: $0.shelf) ?? order.count)
                < (order.firstIndex(of: $1.shelf) ?? order.count)
        }
    }

    static func title(ofShelf shelf: String) -> String {
        shelf.prefix(1).uppercased() + shelf.dropFirst()
    }

    static func ago(_ time: Date) -> String {
        time.formatted(.relative(presentation: .named))
    }
}

/// Now, in its first lines: what's going on these days, at a glance, and how fresh it is. Kumo keeps
/// its opening to a few short sentences, never squeezed; the card shows a few lines of it, and
/// opens the whole page.
private struct NowCard: View {
    let page: MemoryPage

    var body: some View {
        NavigationLink(value: page.address) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("NOW")
                        .font(.caption.weight(.semibold))
                        .tracking(1.4)
                        .foregroundStyle(.ariTertiary)
                    Spacer()
                    if let changed = page.changedAt {
                        Text(ChapterReading.freshness(changed))
                            .font(.caption)
                            .foregroundStyle(.ariTertiary)
                    }
                }
                Text(Self.excerpt(page))
                    .font(.ariBody)
                    .foregroundStyle(.ariText)
                    .lineSpacing(Rhythm.ariLineSpacing)
                    .lineLimit(5)
                    .multilineTextAlignment(.leading)
                Text("Read it all")
                    .font(.footnote)
                    .foregroundStyle(.ariSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// The first paragraph, as plain words, without its freshness stamp.
    private static func excerpt(_ page: MemoryPage) -> String {
        let document = ReplyDocument(markdown: page.markdown).quietingStamps()
        let first = document.blocks.first { $0.kind == .paragraph }
        return first?.runs.filter { !$0.style.contains(.stamp) }.map(\.text).joined() ?? ""
    }
}

/// A shelf on the front page: its glyph in Ari's dots, its name and how many pages. No peek
/// inside: a clipped list of names said less than a glance at the glyph.
private struct ShelfTile: View {
    let shelf: Shelf

    var body: some View {
        NavigationLink(value: ShelfRoute(shelf: shelf.shelf)) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    ShelfGlyph(shelf: shelf.shelf)
                    Spacer(minLength: 4)
                    Text("\(shelf.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.ariTertiary)
                }
                Text(LibraryHome.title(ofShelf: shelf.shelf))
                    .font(.headline)
                    .foregroundStyle(.ariText)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ariSurface, in: .rect(cornerRadius: 16, style: .continuous))
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(LibraryHome.title(ofShelf: shelf.shelf)), \(shelf.count) pages")
    }
}

/// A shelf's glyph: two heads for People, a closed book for the Journal.
struct ShelfGlyph: View {
    let shelf: String

    var body: some View {
        DotGlyph(symbol: Self.symbol(for: shelf))
    }

    static func symbol(for shelf: String) -> String {
        switch shelf {
        case "people": "person.2.fill"
        case "groups": "person.3.fill"
        case "projects": "square.stack.3d.up.fill"
        case "journal": "book.closed.fill"
        case "goals": "flag.fill"
        case "topics": "text.bubble.fill"
        case "places": "mappin.and.ellipse"
        default: "circle.grid.2x2.fill"
        }
    }
}
