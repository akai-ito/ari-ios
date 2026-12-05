import AriKit
import SwiftUI

/// While Kumo's browser needs your hand: a line at the top of the app saying what for, with Take
/// over.
struct BrowserBanner: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var taking = false
    @State private var open = false

    var body: some View {
        Group {
            if let state = store.browser, state.state == "needs_you" {
                HStack(spacing: 12) {
                    Image(systemName: "hand.raised")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kumo needs your hand").font(.subheadline.weight(.semibold))
                        Text(state.why ?? state.site ?? "On a page it's working on")
                            .font(.caption)
                            .foregroundStyle(.ariSecondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button(taking ? "…" : "Take over") {
                        taking = true
                        let ito = sync.ito
                        Task {
                            if let taken = try? await ito.takeOverBrowser() {
                                sync.store.take(browser: taken)
                                open = true
                            }
                            taking = false
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(.ariText)
                    .foregroundStyle(.ariBackground)
                }
                .padding(14)
                .background(.ariSurface, in: .rect(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: store.browser?.state)
        .fullScreenCover(isPresented: $open) { TakeoverView() }
        .onChange(of: store.browser?.state) { _, now in
            if now == "taken", !open { open = true }
        }
    }
}

/// The page Kumo's browser is on, live and phone-shaped: tap it, type into it, scroll it, then hand
/// it back and Kumo carries on.
struct TakeoverView: View {
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var stream = PageStream()
    @State private var typing = ""

    /// The browser's viewport, in the page's own pixels: taps are sent in these.
    static let page = CGSize(width: 390, height: 844)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(sync.store.browser?.site ?? "Kumo's browser").font(.headline).lineLimit(1)
                Spacer()
                Button("Hand back") {
                    let ito = sync.ito
                    Task {
                        if let state = try? await ito.handBackBrowser() {
                            sync.store.take(browser: state)
                        }
                        dismiss()
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            GeometryReader { geometry in
                ZStack {
                    Color.black
                    if let frame = stream.frame {
                        frame.resizable().scaledToFit()
                    } else {
                        ProgressView().tint(.white)
                    }
                }
                .contentShape(.rect)
                .gesture(
                    SpatialTapGesture().onEnded { tap in
                        let shown = Self.fitted(in: geometry.size)
                        let x = (tap.location.x - shown.minX) / shown.width * Self.page.width
                        let y = (tap.location.y - shown.minY) / shown.height * Self.page.height
                        stream.send(["kind": "tap", "x": x, "y": y])
                    }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12).onEnded { drag in
                        stream.send(["kind": "scroll", "dy": -drag.translation.height * 2])
                    }
                )
            }
            HStack(spacing: 8) {
                TextField("Type into the page", text: $typing)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(sendTyping)
                Button("Send", action: sendTyping)
                Button("Return", systemImage: "return") {
                    stream.send(["kind": "key", "text": "Enter"])
                }
                .labelStyle(.iconOnly)
            }
            .padding(12)
        }
        .background(.ariBackground)
        .task { await stream.open(sync.ito) }
        .onDisappear { stream.close() }
    }

    private func sendTyping() {
        guard !typing.isEmpty else { return }
        stream.send(["kind": "type", "text": typing])
        typing = ""
    }

    static func fitted(in size: CGSize) -> CGRect {
        let scale = min(size.width / page.width, size.height / page.height)
        let width = page.width * scale
        let height = page.height * scale
        return CGRect(
            x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height
        )
    }
}

/// The browser's frames over its socket: JPEGs as base64 text, only the newest decoded, off the main
/// thread; your touches go back as JSON.
@MainActor
@Observable
final class PageStream {
    private(set) var frame: Image?
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var decoding = false
    @ObservationIgnored private var waiting: String?

    func open(_ ito: Ito) async {
        guard var parts = URLComponents(url: ito.address.url, resolvingAgainstBaseURL: false)
        else { return }
        parts.scheme = parts.scheme == "https" ? "wss" : "ws"
        parts.path = "/v1/capabilities/browser/stream"
        guard let url = parts.url else { return }
        var request = URLRequest(url: url)
        if let token = ito.token {
            request.setValue("Bearer \(token.secret)", forHTTPHeaderField: "Authorization")
        }
        let socket = URLSession.shared.webSocketTask(with: request)
        self.socket = socket
        socket.resume()
        while !Task.isCancelled {
            guard let message = try? await socket.receive() else { break }
            if case .string(let text) = message { heard(text) }
        }
    }

    func close() {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
    }

    func send(_ touch: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: touch),
            let text = String(data: data, encoding: .utf8)
        else { return }
        socket?.send(.string(text)) { _ in }
    }

    private func heard(_ text: String) {
        guard !decoding else {
            waiting = text
            return
        }
        decoding = true
        Task {
            if let image = await Self.decode(text) { frame = image }
            decoding = false
            if let next = waiting {
                waiting = nil
                heard(next)
            }
        }
    }

    @concurrent
    static func decode(_ text: String) async -> Image? {
        guard let data = Data(base64Encoded: text),
            let image = await Pictures.decoded(data, side: 400)
        else { return nil }
        return Image(uiImage: image)
    }
}
