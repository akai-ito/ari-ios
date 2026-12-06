import AriKit
import ImageIO
import SwiftUI

/// Pictures from the server, decoded downsampled and off the main thread, and kept while Ito runs:
/// a picture decoded from bytes at draw time costs a frame on the main thread (AGENTS.md).
enum Pictures {
    private static let kept = NSCache<NSString, UIImage>()

    static func image(_ attachment: String, from ito: Ito, side: CGFloat = 600) async -> Image? {
        if let found = kept.object(forKey: attachment as NSString) { return Image(uiImage: found) }
        guard let data = try? await ito.getAttachment(attachment: attachment),
            let decoded = await decoded(data, side: side)
        else { return nil }
        kept.setObject(decoded, forKey: attachment as NSString)
        return Image(uiImage: decoded)
    }

    @concurrent
    static func decoded(_ data: Data, side: CGFloat) async -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side * 3,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        #if os(iOS)
            return UIImage(cgImage: image)
        #else
            return UIImage(cgImage: image, size: .zero)
        #endif
    }
}
