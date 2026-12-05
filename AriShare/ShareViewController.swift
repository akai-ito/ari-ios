import AriKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Share to Kumo from any app: what you shared, with a note if you like, goes to your server, which
/// puts it in a thread for Kumo. Without a connection it waits, and Ito sends it when it opens.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let sheet = ShareSheet(
            providers: items.flatMap { $0.attachments ?? [] },
            done: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) })
        let host = UIHostingController(rootView: sheet.preferredColorScheme(.dark))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

private struct ShareSheet: View {
    let providers: [NSItemProvider]
    let done: () -> Void

    @State private var text = ""
    @State private var url: URL?
    @State private var files: [WaitingShare.File] = []
    @State private var note = ""
    @State private var state = Sending.ready

    enum Sending: Equatable {
        case ready, sending, sent, kept
        case failed(String)
    }

    private let group = AppGroup.forThisApp()

    var body: some View {
        NavigationStack {
            Form {
                if let url { Section("Link") { Text(url.absoluteString).lineLimit(3) } }
                if !text.isEmpty { Section("Text") { Text(text).lineLimit(6) } }
                if !files.isEmpty {
                    Section("Attached") {
                        ForEach(files, id: \.id) { Label($0.name, systemImage: "doc") }
                    }
                }
                Section("A note for Kumo") {
                    TextField("Optional", text: $note, axis: .vertical).lineLimit(2...5)
                }
                switch state {
                case .sent: Text("Sent. Kumo will look at it.")
                case .kept: Text("Saved: Ito sends it when it can reach your server.")
                case .failed(let why): Text(why)
                default: EmptyView()
                }
            }
            .navigationTitle("Share to Kumo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: done) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send", action: send).disabled(
                        state == .sending || state == .sent || group.ito() == nil)
                }
            }
        }
        .task { await read() }
    }

    private func read() async {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                let found = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)
                    as? URL
            {
                if found.isFileURL, let data = try? Data(contentsOf: found) {
                    files.append(
                        file(data, name: found.lastPathComponent, ext: found.pathExtension))
                } else {
                    url = found
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
                let found = try? await provider.loadItem(forTypeIdentifier: UTType.image.identifier)
            {
                if let image = found as? UIImage, let data = image.jpegData(compressionQuality: 0.8)
                {
                    files.append(file(data, name: "photo.jpg", ext: "jpg"))
                } else if let at = found as? URL, let data = try? Data(contentsOf: at) {
                    files.append(file(data, name: at.lastPathComponent, ext: at.pathExtension))
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                let found = try? await provider.loadItem(
                    forTypeIdentifier: UTType.plainText.identifier) as? String
            {
                text += (text.isEmpty ? "" : "\n\n") + found
            }
        }
    }

    private func file(_ data: Data, name: String, ext: String) -> WaitingShare.File {
        WaitingShare.File(
            id: "att-\(UUID().uuidString.lowercased())", name: name,
            type: UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream",
            bytes: data)
    }

    private func send() {
        let words = [note, text].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let share = Wire.NewShare(
            id: "share-\(UUID().uuidString.lowercased())", text: words, url: url?.absoluteString,
            attachments: files.isEmpty ? nil : files.map(\.id))
        let waiting = WaitingShare(share: share, files: files)
        guard let ito = group.ito() else { return }
        state = .sending
        Task {
            do throws(ItoProblem) {
                try await waiting.send(with: ito)
                state = .sent
            } catch {
                if error.isTemporary, let folder = group.waitingShares {
                    waiting.keep(in: folder)
                    state = .kept
                } else {
                    state = .failed(error.title)
                    return
                }
            }
            try? await Task.sleep(for: .seconds(1))
            done()
        }
    }
}
