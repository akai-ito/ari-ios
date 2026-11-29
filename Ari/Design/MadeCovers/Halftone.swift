#if DEBUG
    import SwiftUI
    import UIKit

    /// A picture redrawn the way Kumo is drawn: dots on a hex grid, each as large as the picture is
    /// bright beneath it, the dim ones dusky and the bright ones bone. The picture is any view,
    /// white on black, shaded with soft gradients.
    struct Halftone<Art: View>: View {
        /// Names the picture, for drawing it once.
        let id: String
        var step: CGFloat = 4
        var ink: Color = .ariBone
        var dusk: Color = .ariDusk
        var fill: CGFloat = 0.5
        @ViewBuilder var art: Art

        var body: some View {
            GeometryReader { geometry in
                let field = HalftoneField.make(
                    id: "\(id)-\(Int(geometry.size.width))x\(Int(geometry.size.height))",
                    size: geometry.size, art: art)
                Canvas { context, size in
                    draw(field, in: &context, size: size)
                }
            }
            .accessibilityHidden(true)
        }

        private func draw(_ field: HalftoneField, in context: inout GraphicsContext, size: CGSize) {
            let levels = 5
            var buckets = Array(repeating: Path(), count: levels)
            var row = 0
            var y = step / 2
            while y < size.height + step {
                var x = step / 2 + (row.isMultiple(of: 2) ? 0 : step / 2)
                while x < size.width + step {
                    let light = field.light(x, y, radius: step * 0.45)
                    if light > 0.03 {
                        let r = step * fill * CGFloat(pow(light, 0.7))
                        if r > 0.22 {
                            let bucket = min(levels - 1, Int(light * Double(levels)))
                            buckets[bucket].addEllipse(
                                in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                        }
                    }
                    x += step
                }
                y += step * 0.87
                row += 1
            }
            for (index, dots) in buckets.enumerated() {
                let share = 0.3 + 0.7 * Double(index) / Double(levels - 1)
                context.fill(dots, with: .color(dusk.mix(with: ink, by: share)))
            }
        }
    }

    /// How bright a picture is, point by point, drawn once and kept.
    struct HalftoneField {
        let width: Int
        let height: Int
        let bytes: [UInt8]

        @MainActor private static var kept: [String: HalftoneField] = [:]

        @MainActor
        static func make<Art: View>(id: String, size: CGSize, art: Art) -> HalftoneField {
            if let field = kept[id] { return field }
            let empty = HalftoneField(width: 0, height: 0, bytes: [])
            guard size.width > 1, size.height > 1 else { return empty }
            let renderer = ImageRenderer(
                content: ZStack {
                    Color.black
                    art
                }
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark))
            renderer.scale = 1
            guard let image = renderer.cgImage else { return empty }
            let width = image.width
            let height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height)
            bytes.withUnsafeMutableBytes { buffer in
                guard
                    let context = CGContext(
                        data: buffer.baseAddress, width: width, height: height,
                        bitsPerComponent: 8, bytesPerRow: width,
                        space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)
                else { return }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            let field = HalftoneField(width: width, height: height, bytes: bytes)
            kept[id] = field
            return field
        }

        /// The light around a point, 0 to 1, averaged over a little square.
        func light(_ x: CGFloat, _ y: CGFloat, radius: CGFloat) -> Double {
            guard width > 0 else { return 0 }
            let r = max(1, Int(radius))
            let cx = Int(x)
            let cy = Int(y)
            let ys = (max(0, cy - r), min(height - 1, cy + r))
            let xs = (max(0, cx - r), min(width - 1, cx + r))
            guard ys.0 <= ys.1, xs.0 <= xs.1 else { return 0 }
            var total = 0
            var count = 0
            for yy in ys.0...ys.1 {
                for xx in xs.0...xs.1 {
                    total += Int(bytes[yy * width + xx])
                    count += 1
                }
            }
            return count == 0 ? 0 : Double(total) / Double(count) / 255
        }
    }

    /// A symbol, white and lit from the top left, for a halftone to redraw.
    struct LitSymbol: View {
        let name: String
        var size: CGFloat
        var weight: Font.Weight = .heavy
        var light: Double = 1
        var shade: Double = 0.35

        var body: some View {
            Image(systemName: name)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white.opacity(light), .white.opacity(shade)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    /// A faint glow for a halftone to scatter small dots over, the way Kumo sits on its cushion.
    struct Glow: View {
        var strength: Double = 0.22
        var at: UnitPoint = .center
        var reach: CGFloat = 80

        var body: some View {
            RadialGradient(
                colors: [.white.opacity(strength), .clear], center: at, startRadius: 0,
                endRadius: reach)
        }
    }
#endif
