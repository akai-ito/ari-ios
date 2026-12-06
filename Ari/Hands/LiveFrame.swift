import AriKit
import Observation
import SwiftUI

/// The browser's latest picture, decoded away from the main thread. A picture is a phone-sized
/// JPEG in base64 text, a new one every time the page moves; decoded on the main thread, each took
/// a frame's time from your touches and flings during a takeover. Only the newest is decoded: one
/// that arrives while another decodes waits, and replaces any already waiting, so a slow picture
/// never queues stale ones behind it. Shared by everything showing the same stream, so each picture
/// decodes once.
@MainActor
@Observable
final class LiveFrame {
    /// The newest picture decoded, ready to draw.
    private(set) var image: UIImage?
    /// Which of the stream's pictures `image` is.
    private(set) var shown = -1

    @ObservationIgnored private var decoding = false
    @ObservationIgnored private var waiting: (data: Data, count: Int)?

    /// The one for `stream`: a new stream starts afresh.
    static func of(_ stream: BrowserStream) -> LiveFrame {
        let id = ObjectIdentifier(stream)
        if let current, current.stream == id { return current.frame }
        let frame = LiveFrame()
        current = (id, frame)
        return frame
    }

    private static var current: (stream: ObjectIdentifier, frame: LiveFrame)?

    /// The stream's latest picture: decoded unless it's the one shown or waiting already.
    func offer(_ data: Data?, count: Int) {
        guard let data, count > shown, count > (waiting?.count ?? -1) else { return }
        waiting = (data, count)
        if !decoding { decodeNext() }
    }

    private func decodeNext() {
        guard let next = waiting else {
            decoding = false
            return
        }
        waiting = nil
        decoding = true
        Task {
            let image = await Self.decode(next.data)
            if let image, next.count > shown {
                self.image = image
                shown = next.count
            }
            decodeNext()
        }
    }

    /// The picture from the server's base64 text. Large enough to fill the screen at the
    /// browser's size: the server draws its pages at twice their CSS pixels.
    @concurrent
    private static func decode(_ base64: Data) async -> UIImage? {
        guard let jpeg = Data(base64Encoded: base64) else { return nil }
        return await Pictures.decoded(jpeg, side: 600)
    }
}

extension View {
    /// Hands each new picture of `stream` to its ``LiveFrame``, to decode away from the main
    /// thread.
    func livePictures(of stream: BrowserStream?) -> some View {
        onChange(of: stream?.pictures, initial: true) {
            guard let stream else { return }
            LiveFrame.of(stream).offer(stream.picture, count: stream.pictures)
        }
    }
}
