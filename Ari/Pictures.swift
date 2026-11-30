import SwiftUI

/// Pictures made from bytes, decoded away from the main thread and ready to draw. `UIImage(data:)`
/// alone only reads a picture's header: decoding waits for the first frame that draws it, on the
/// main thread, which for a phone-sized picture is a frame's time. Every picture the app makes
/// from bytes comes from here. (Swift rules)
enum Pictures {
    @concurrent
    nonisolated static func decoded(_ data: Data) async -> UIImage? {
        #if os(iOS)
            await UIImage(data: data)?.byPreparingForDisplay()
        #else
            UIImage(data: data)
        #endif
    }
}
