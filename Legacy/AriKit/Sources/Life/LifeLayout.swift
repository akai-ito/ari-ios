import CoreGraphics
import Foundation

/// Where a map's names go. The most important come first; each sits beside its point where it
/// fits, below or above it, then to a side, clear of Kumo, of the names already placed and of the
/// controls floating over the map. A name that fits nowhere is left off, and so is one whose point
/// is hidden under a control, so no name ever covers Kumo or peeks out from under the controls.
public enum MapLabelLayout {
    public struct Item: Sendable, Equatable {
        /// Its place on screen.
        public let point: CGPoint
        /// The size of its pill.
        public let size: CGSize
        /// Whether it would rather sit below its point.
        public let below: Bool

        public init(point: CGPoint, size: CGSize, below: Bool = true) {
            self.point = point
            self.size = size
            self.below = below
        }
    }

    /// The centre of each item's pill, in order, or `nil` where it's left off. `clear` is where
    /// names can go; `obstacles` are what they must keep off, such as Kumo.
    public static func place(
        _ items: [Item], clear: CGRect, avoiding obstacles: [CGRect] = [], gap: CGFloat = 15
    ) -> [CGPoint?] {
        var taken = obstacles
        return items.map { item in
            guard clear.contains(item.point) else { return nil }
            let (w, h) = (item.size.width, item.size.height)
            let near = item.below ? gap : -gap
            let candidates = [
                CGPoint(x: item.point.x, y: item.point.y + near),
                CGPoint(x: item.point.x, y: item.point.y - near),
                CGPoint(x: item.point.x + w / 2 + 10, y: item.point.y),
                CGPoint(x: item.point.x - w / 2 - 10, y: item.point.y),
                CGPoint(x: item.point.x, y: item.point.y + (item.below ? 1 : -1) * (gap + h + 2)),
            ]
            for centre in candidates {
                let rect = CGRect(x: centre.x - w / 2, y: centre.y - h / 2, width: w, height: h)
                guard clear.contains(rect),
                    !taken.contains(where: { $0.insetBy(dx: -2, dy: -1.5).intersects(rect) })
                else { continue }
                taken.append(rect)
                return centre
            }
            return nil
        }
    }

    /// Where Kumo stands on a map: drawn up from its point, its feet on it.
    public static func kumo(at point: CGPoint, size: CGFloat) -> CGRect {
        CGRect(x: point.x - size / 2 - 3, y: point.y - size - 3, width: size + 6, height: size + 4)
    }
}

/// How faces sit on People's orbits: each ring's faces spread evenly round it, the ring turned so
/// its faces and their names cover as little as can be of the rings already placed, the rings'
/// labels and the edges; then each face nudged a little along its ring, its name above it where
/// below is taken, so nothing covers a face or a name.
public enum OrbitLayout {
    public struct Face: Sendable, Equatable {
        public let side: CGFloat
        /// The size of the name beside the face.
        public let name: CGSize

        public init(side: CGFloat, name: CGSize) {
            self.side = side
            self.name = name
        }

        /// How far from the face's centre its name's centre sits, below or above.
        public func nameOffset(above: Bool) -> CGFloat {
            (side / 2 + name.height / 2 + 1) * (above ? -1 : 1)
        }
    }

    /// Where a face sits on its ring, and which side of it its name goes.
    public struct Spot: Sendable, Equatable {
        public let angle: Double
        public let nameAbove: Bool
    }

    /// For each ring, closest first, where each of its faces sits.
    public static func spots(
        rings: [[Face]], radii: [CGFloat], centre: CGPoint, bounds: CGRect,
        avoiding obstacles: [CGRect] = [], turns: Int = 36
    ) -> [[Spot]] {
        var taken = obstacles
        func rects(_ face: Face, _ spot: Spot, radius: CGFloat) -> [CGRect] {
            let p = CGPoint(
                x: centre.x + cos(spot.angle) * radius, y: centre.y + sin(spot.angle) * radius)
            let nameY = p.y + face.nameOffset(above: spot.nameAbove)
            return [
                CGRect(
                    x: p.x - face.side / 2 - 2, y: p.y - face.side / 2 - 2,
                    width: face.side + 4, height: face.side + 4),
                CGRect(
                    x: p.x - face.name.width / 2, y: nameY - face.name.height / 2,
                    width: face.name.width, height: face.name.height),
            ]
        }
        func cost(_ placed: [CGRect], against others: [CGRect]) -> CGFloat {
            placed.reduce(0) { sum, rect in
                let inside = rect.intersection(bounds)
                let outside =
                    rect.width * rect.height - (inside.isNull ? 0 : inside.width * inside.height)
                return sum + outside * 4
                    + others.reduce(0) { overlap, other in
                        let shared = rect.intersection(other)
                        return overlap + (shared.isNull ? 0 : shared.width * shared.height)
                    }
            }
        }
        return zip(rings, radii).enumerated().map { index, pair in
            let (faces, radius) = pair
            guard !faces.isEmpty else { return [] }
            let step = 2 * Double.pi / Double(faces.count)
            func evenly(_ turn: Double) -> [Spot] {
                faces.indices.map { Spot(angle: turn + Double($0) * step, nameAbove: false) }
            }
            func all(_ spots: [Spot]) -> [CGRect] {
                zip(faces, spots).flatMap { rects($0, $1, radius: radius) }
            }
            // A little turn for each ring by default, so rings don't line up when nothing's in the way.
            let start = 0.05 * 2 * Double.pi + Double(index) * 0.13 * 2 * Double.pi
            let turn =
                (0..<turns).map { start + Double($0) / Double(turns) * step }
                .min {
                    cost(all(evenly($0)), against: taken) < cost(all(evenly($1)), against: taken)
                }
                ?? start
            // Then each face, nudged along the ring and its name turned above where that's clearer.
            let reach = min(0.24, step * 0.3)
            let nudges = [0, 0.08, -0.08, 0.16, -0.16, 0.24, -0.24].filter { abs($0) <= reach }
            var placed: [Spot] = []
            for (k, face) in faces.enumerated() {
                let base = turn + Double(k) * step
                let later = zip(faces.dropFirst(k + 1), evenly(turn).dropFirst(k + 1)).flatMap {
                    rects($0, $1, radius: radius)
                }
                let others = taken + all(placed) + later
                let options = nudges.flatMap { nudge in
                    [false, true].map { Spot(angle: base + nudge, nameAbove: $0) }
                }
                let best =
                    options.min {
                        cost(rects(face, $0, radius: radius), against: others)
                            < cost(rects(face, $1, radius: radius), against: others)
                    } ?? Spot(angle: base, nameAbove: false)
                placed.append(best)
            }
            taken.append(contentsOf: all(placed))
            return placed
        }
    }
}
