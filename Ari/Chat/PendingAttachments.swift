import AriKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// What you're about to send with your message: each picked photo or file goes to the server at
/// once, so Send only waits for what's still on its way.
@MainActor
@Observable
final class PendingAttachments {
    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        var preview: Image?
        var state: State

        enum State: Equatable {
            case sending, sent
            case failed(String)
        }
    }

    private(set) var items: [Item] = []

    var ids: [String] { items.filter { $0.state == .sent }.map(\.id) }
    var isSending: Bool { items.contains { $0.state == .sending } }
    var isEmpty: Bool { items.isEmpty }

    func remove(_ id: String) { items.removeAll { $0.id == id } }
    func clear() { items = [] }

    func add(photo: PhotosPickerItem, ito: Ito) {
        let id = "att-\(UUID().uuidString.lowercased())"
        items.append(Item(id: id, name: "Photo", state: .sending))
        Task {
            guard let data = try? await photo.loadTransferable(type: Data.self),
                let jpeg = await Self.jpeg(data)
            else {
                mark(id, .failed("Couldn't read the photo"))
                return
            }
            set(id) { $0.preview = jpeg.preview }
            await send(id, jpeg.data, type: "image/jpeg", name: "photo.jpg", ito: ito)
        }
    }

    func add(file url: URL, ito: Ito) {
        let id = "att-\(UUID().uuidString.lowercased())"
        let name = url.lastPathComponent
        items.append(Item(id: id, name: name, state: .sending))
        Task {
            guard let data = await Self.read(url) else {
                mark(id, .failed("Couldn't read \(name)"))
                return
            }
            let type =
                UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
                ?? "application/octet-stream"
            await send(id, data, type: type, name: name, ito: ito)
        }
    }

    private func send(_ id: String, _ data: Data, type: String, name: String, ito: Ito) async {
        do {
            _ = try await ito.putAttachment(data, type: type, attachment: id, name: name)
            mark(id, .sent)
        } catch {
            mark(id, .failed(error.title))
        }
    }

    private func mark(_ id: String, _ state: Item.State) { set(id) { $0.state = state } }

    private func set(_ id: String, _ change: (inout Item) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    @concurrent
    static func read(_ url: URL) async -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    /// A photo as a JPEG at most 2,048 pixels on its long side, and a small preview: off the main
    /// thread, downsampled as it's read.
    @concurrent
    static func jpeg(_ data: Data) async -> (data: Data, preview: Image)? {
        guard let image = await Pictures.decoded(data, side: 2048 / 3),
            let encoded = image.jpegData(compressionQuality: 0.8)
        else { return nil }
        return (encoded, Image(uiImage: image))
    }
}

/// The chips above the composer: each picked thing, how it's going, and ✕ to take it off.
struct PendingStrip: View {
    let pending: PendingAttachments

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(pending.items) { item in
                    HStack(spacing: 6) {
                        if let preview = item.preview {
                            preview.resizable().scaledToFill().frame(width: 28, height: 28)
                                .clipShape(.rect(cornerRadius: 6))
                        } else {
                            Image(systemName: "doc").frame(width: 28, height: 28)
                        }
                        switch item.state {
                        case .sending: ProgressView().controlSize(.mini)
                        case .sent: Text(item.name).lineLimit(1)
                        case .failed(let why): Text(why).foregroundStyle(.ariSecondary).lineLimit(1)
                        }
                        Button("Remove", systemImage: "xmark") { pending.remove(item.id) }
                            .labelStyle(.iconOnly)
                            .font(.caption2.weight(.bold))
                            .buttonStyle(.plain)
                    }
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(.ariSurface, in: Capsule())
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 44)
    }
}

/// What a message carried: pictures as pictures, anything else as a named chip.
struct MessageAttachments: View {
    let attachments: [Wire.Attachment]

    var body: some View {
        let pictures = attachments.filter { $0.mediaType.hasPrefix("image/") }
        let files = attachments.filter { !$0.mediaType.hasPrefix("image/") }
        VStack(alignment: .trailing, spacing: 6) {
            if !pictures.isEmpty {
                HStack(spacing: 6) {
                    ForEach(pictures, id: \.id) { picture in
                        AttachmentImage(id: picture.id)
                            .frame(
                                width: pictures.count == 1 ? 220 : 120,
                                height: pictures.count == 1 ? 220 : 120
                            )
                            .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            ForEach(files, id: \.id) { file in
                Label(file.name, systemImage: "doc")
                    .font(.footnote)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ariSurface, in: Capsule())
            }
        }
    }
}
