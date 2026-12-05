import AriKit
import SwiftUI

/// The people in your life, by circle.
struct PeopleSection: View {
    @Environment(Sync.self) private var sync
    @State private var read: Wire.PeopleRead?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(read?.circles ?? [], id: \.name) { circle in
                LifeHeading(title: circle.name)
                ForEach(circle.people, id: \.address) { person in
                    NavigationLink(value: LifeRoute.person(person.address)) {
                        LifeRow(title: person.name, detail: person.gist)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task { read = try? await sync.ito.listPeople() }
    }
}

struct PersonPageView: View {
    let address: String

    @Environment(Sync.self) private var sync
    @State private var page: Wire.PersonPage?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let page {
                    if let gist = page.person.gist { Text(gist).foregroundStyle(.ariSecondary) }
                    if let card = page.card {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(card.phones, id: \.self) { phone in
                                Link(
                                    phone,
                                    destination: URL(
                                        string: "tel:\(phone.filter { !$0.isWhitespace })") ?? URL(
                                            string: "tel:")!)
                            }
                            ForEach(card.emails, id: \.self) { email in
                                Link(
                                    email,
                                    destination: URL(string: "mailto:\(email)") ?? URL(
                                        string: "mailto:")!)
                            }
                        }
                        .font(.subheadline)
                    }
                    ReplyView(document: ReplyDocument(markdown: page.markdown), position: .infinity)
                        .opensPages()
                }
            }
            .padding(20)
        }
        .background(.ariBackground)
        .navigationTitle(page?.person.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { page = try? await sync.ito.readPerson(person: address) }
    }
}

/// What's going on: things in motion, loudest first, and the pages Kumo made.
struct GoingOnSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        let order = ["loud": 0, "normal": 1, "quiet": 2]
        let active = store.motions.values.filter { $0.status == .active }
            .sorted {
                (order[$0.salience.rawValue] ?? 1, $1.changedAt) < (
                    order[$1.salience.rawValue] ?? 1, $0.changedAt
                )
            }
        let made = store.made.values.sorted { $0.madeAt > $1.madeAt }
        LazyVStack(alignment: .leading, spacing: 0) {
            LifeHeading(title: "In motion")
            if active.isEmpty {
                Text("Nothing in motion").font(.footnote).foregroundStyle(.ariTertiary).padding(20)
            }
            ForEach(active, id: \.id) { motion in
                NavigationLink(value: LifeRoute.motion(motion.id)) {
                    LifeRow(title: motion.title, detail: motion.summary)
                }
                .buttonStyle(.plain)
            }
            if !made.isEmpty {
                LifeHeading(title: "Made for you")
                ForEach(made, id: \.id) { page in
                    NavigationLink(value: LifeRoute.made(page.id)) {
                        LifeRow(title: page.title, detail: page.summary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task {
            await sync.refresh { ito async throws(ItoProblem) in
                _ = try await ito.listMotion()
                _ = try await ito.listMade()
            }
        }
    }
}

/// A thing in motion: where it stands, what's next, and its items, which you can tick.
struct MotionPage: View {
    let id: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var detail: Wire.MotionDetail?

    var body: some View {
        let motion = store.motions[id] ?? detail?.motion
        List {
            if let motion {
                Text(motion.summary).font(.system(.title3, design: .serif)).listRowSeparator(
                    .hidden)
            }
            if let content = detail?.content {
                ContentSections(content: content, ticked: ticked) { list, item, done in
                    tick(list, item, done)
                }
            }
        }
        .navigationTitle(motion?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.motions[id]?.version) {
            detail = try? await sync.ito.readMotion(motion: id)
        }
    }

    private var ticked: Set<String> {
        guard case .object(let taps)? = detail?.state["taps"] else { return [] }
        return Set(taps.keys)
    }

    private func tick(_ list: String, _ item: String, _ done: Bool) {
        let ito = sync.ito
        let id = id
        Task {
            _ = try? await ito.tapMotion(Wire.Tap(list: list, item: item, done: done), motion: id)
            detail = try? await ito.readMotion(motion: id)
        }
    }
}

/// A page Kumo made for you: its sections, with lists you can tick off.
struct MadePage: View {
    let id: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var detail: Wire.MadeDetail?

    var body: some View {
        let made = store.made[id] ?? detail?.made
        List {
            if let made {
                Text(made.summary).font(.system(.title3, design: .serif)).listRowSeparator(.hidden)
            }
            if let content = detail?.content {
                ContentSections(content: content, ticked: Set((detail?.ticks ?? [:]).keys)) {
                    _, item, done in
                    let ito = sync.ito
                    let id = id
                    Task {
                        _ = try? await ito.tickMade(Wire.MadeTick(item: item, done: done), made: id)
                        detail = try? await ito.readMade(made: id)
                    }
                }
            }
        }
        .navigationTitle(made?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.made[id]?.version) { detail = try? await sync.ito.readMade(made: id) }
    }
}

/// A thing's content, read generally: each part a section, a list of items each a row (ticked
/// when it has an id and is done), text as text.
private struct ContentSections: View {
    let content: [String: JSONValue]
    let ticked: Set<String>
    let tick: (String, String, Bool) -> Void

    var body: some View {
        ForEach(content.keys.sorted(), id: \.self) { key in
            if let value = content[key] {
                Section(key.replacingOccurrences(of: "_", with: " ").capitalized) {
                    rows(value, list: key)
                }
            }
        }
    }

    @ViewBuilder
    private func rows(_ value: JSONValue, list: String) -> some View {
        switch value {
        case .string(let text): Text(text)
        case .number(let number): Text(number, format: .number)
        case .bool(let yes): Text(yes ? "Yes" : "No")
        case .array(let items):
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                row(item, list: list)
            }
        case .object(let fields):
            ForEach(fields.keys.sorted(), id: \.self) { field in
                LabeledContent(
                    field.replacingOccurrences(of: "_", with: " ").capitalized,
                    value: fields[field]?.shown ?? "")
            }
        case .null: EmptyView()
        }
    }

    @ViewBuilder
    private func row(_ item: JSONValue, list: String) -> some View {
        if let id = item["id"]?.text, let text = item["text"]?.text ?? item["title"]?.text {
            let done = ticked.contains(id) || item["done"] == .bool(true)
            Button {
                tick(list, id, !done)
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    Text(text).strikethrough(done).foregroundStyle(done ? .ariTertiary : .ariText)
                }
            }
            .buttonStyle(.plain)
        } else {
            Text(item.shown)
        }
    }
}

extension JSONValue {
    /// The value as a line of text, for a field shown plainly.
    var shown: String {
        switch self {
        case .string(let text): text
        case .number(let number): number.formatted()
        case .bool(let yes): yes ? "Yes" : "No"
        case .array(let items): items.map(\.shown).joined(separator: ", ")
        case .object(let fields):
            fields["text"]?.shown ?? fields["title"]?.shown ?? fields["name"]?.shown
                ?? fields.keys.sorted().map { "\($0): \(fields[$0]?.shown ?? "")" }.joined(
                    separator: " · ")
        case .null: ""
        }
    }
}

/// What Kumo keeps: its shelves, what changed lately, and each page.
struct LibrarySection: View {
    @Environment(Sync.self) private var sync
    @State private var shelves: [Wire.ShelfCount] = []

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: LifeRoute.recent) {
                LifeRow(title: "What changed lately")
            }
            .buttonStyle(.plain)
            LifeHeading(title: "Shelves")
            ForEach(shelves, id: \.shelf) { shelf in
                NavigationLink(value: LifeRoute.shelf(shelf.shelf)) {
                    LifeRow(
                        title: shelf.shelf.rawValue.replacingOccurrences(of: "-", with: " ")
                            .capitalized, trailing: "\(shelf.pages)")
                }
                .buttonStyle(.plain)
            }
        }
        .task { shelves = (try? await sync.ito.listShelves().shelves) ?? [] }
    }
}

struct ShelfPage: View {
    let shelf: Wire.Shelf

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        let pages = store.pages.values.filter { $0.shelf == shelf }
            .sorted { ($0.changedAt ?? .distantPast) > ($1.changedAt ?? .distantPast) }
        List(pages, id: \.address) { page in
            NavigationLink(value: LifeRoute.page(page.address)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(page.title)
                    if let gist = page.gist {
                        Text(gist).font(.caption).foregroundStyle(.ariSecondary).lineLimit(2)
                    }
                }
            }
        }
        .navigationTitle(shelf.rawValue.capitalized)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await sync.refresh { ito async throws(ItoProblem) in
                _ = try await ito.listPages(shelf: shelf)
            }
        }
    }
}

/// One page of memory, with its links to other pages opening them.
struct MemoryPageView: View {
    let address: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var page: Wire.MemoryPage?
    @State private var missing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let page {
                    if let gist = page.gist {
                        Text(gist).font(.subheadline).foregroundStyle(.ariSecondary)
                    }
                    ReplyView(document: ReplyDocument(markdown: page.markdown), position: .infinity)
                        .opensPages()
                    if let changed = page.changedAt {
                        Text("Changed \(changed.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.ariTertiary)
                    }
                } else if missing {
                    ContentUnavailableView("Nothing written yet", systemImage: "book.closed")
                }
            }
            .padding(20)
        }
        .background(.ariBackground)
        .navigationTitle(page?.title ?? store.pages[address]?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.pages[address]?.changedAt) {
            do {
                page = try await sync.ito.readPage(address: address)
            } catch {
                missing = (error as? ItoProblem)?.status == 404
            }
        }
    }
}

extension View {
    /// Links to other pages of memory, and names Kumo keeps, open their page in Life.
    func opensPages() -> some View { modifier(OpensPages()) }
}

private struct OpensPages: ViewModifier {
    @State private var opened: String?

    func body(content: Content) -> some View {
        content
            .environment(
                \.openURL,
                OpenURLAction { url in
                    if let address = PageLink.address(url) {
                        opened = address
                        return .handled
                    }
                    if case .memory(let address)? = NameLink(url) {
                        opened = address
                        return .handled
                    }
                    return .systemAction
                }
            )
            .navigationDestination(item: $opened) { MemoryPageView(address: $0) }
    }
}

/// What changed in memory lately, and what Kumo learnt from it.
struct RecentChangesPage: View {
    @Environment(Sync.self) private var sync
    @State private var changes: [Wire.RecentChange] = []

    var body: some View {
        List(changes, id: \.version) { change in
            VStack(alignment: .leading, spacing: 4) {
                Text(change.what)
                if let learnt = change.learnt {
                    Text(learnt).font(.caption).foregroundStyle(.ariSecondary)
                }
                Text(change.at.formatted(.relative(presentation: .named))).font(.caption2)
                    .foregroundStyle(.ariTertiary)
            }
        }
        .navigationTitle("What changed")
        .navigationBarTitleDisplayMode(.inline)
        .task { changes = (try? await sync.ito.recentChanges().changes) ?? [] }
    }
}

/// What Kumo knows about you: your Portrait and How to help you, short; your tastes; what it
/// learnt lately.
struct AboutYouPage: View {
    @Environment(Sync.self) private var sync
    @State private var about: Wire.AboutYou?

    var body: some View {
        List {
            if let portrait = about?.portrait {
                Section("You") {
                    NavigationLink(value: LifeRoute.page(portrait.address)) {
                        Text(portrait.text).font(.system(.body, design: .serif))
                    }
                }
            }
            if let helping = about?.helping {
                Section("How to help you") {
                    ForEach(helping.lines, id: \.self) { Text($0) }
                }
            }
            if let tastes = about?.tastes, !tastes.isEmpty {
                Section("Your tastes") {
                    FlowLayout(spacing: 8) {
                        ForEach(tastes, id: \.text) { taste in
                            Text(taste.text)
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.ariSurface, in: Capsule())
                        }
                    }
                }
            }
            if let learnt = about?.learnt, !learnt.isEmpty {
                Section("Learnt lately") {
                    ForEach(learnt, id: \.id) { line in Text(line.text).font(.subheadline) }
                }
            }
        }
        .navigationTitle("What I know about you")
        .navigationBarTitleDisplayMode(.inline)
        .task { about = try? await sync.ito.aboutYou() }
    }
}
