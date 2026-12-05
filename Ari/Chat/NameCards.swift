import AriKit
import SwiftUI

extension View {
    /// A name Kumo keeps, linked in a reply, opens a small card about it when tapped; any other
    /// link opens as usual.
    func opensNames() -> some View {
        modifier(OpensNames())
    }
}

private struct OpensNames: ViewModifier {
    @State private var open: NameLink?

    func body(content: Content) -> some View {
        content
            .environment(
                \.openURL,
                OpenURLAction { url in
                    guard let name = NameLink(url) else { return .systemAction }
                    open = name
                    return .handled
                }
            )
            .sheet(item: $open) { name in
                NameCard(name: name)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
    }
}

/// What Kumo keeps under a name: a page of memory, a thing in motion or a page it made.
struct NameCard: View {
    let name: NameLink

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var page: Wire.MemoryPage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch name {
            case .memory(let address):
                Text(page?.title ?? store.pages[address]?.title ?? address)
                    .font(.system(.title2, design: .serif))
                if let gist = page?.gist ?? store.pages[address]?.gist {
                    Text(gist).foregroundStyle(.ariSecondary)
                }
                if let page {
                    ScrollView {
                        ReplyView(
                            document: ReplyDocument(markdown: page.markdown), position: .infinity)
                    }
                }
            case .motion(let id):
                Text(store.motions[id]?.title ?? "A thing in motion").font(
                    .system(.title2, design: .serif))
                Text(store.motions[id]?.summary ?? "").foregroundStyle(.ariSecondary)
            case .made(let id):
                Text(store.made[id]?.title ?? "A page Kumo made").font(
                    .system(.title2, design: .serif))
                Text(store.made[id]?.summary ?? "").foregroundStyle(.ariSecondary)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.ariText)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            if case .memory(let address) = name {
                page = try? await sync.ito.readPage(address: address)
            }
        }
    }
}
