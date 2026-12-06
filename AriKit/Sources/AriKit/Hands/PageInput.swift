import CoreGraphics
import Foundation

// Your hand on the streamed page: where a touch on the picture lands on the page, what a finger's
// movement means (a tap or a scroll), what the phone's typing sends, and which keyboard to offer.

/// How the page's picture sits on screen: the whole viewport drawn `width` points wide, `left`
/// points in from the edge, and shifted up by `shift` points while the keyboard needs the room.
/// Touches map by the viewport's size, never by the picture's pixels.
public struct PageGeometry: Sendable, Equatable {
    /// The viewport, in CSS pixels.
    public var page: CGSize
    /// How wide the picture is drawn, in points.
    public var width: Double
    /// How far in from the left the picture starts, in points.
    public var left: Double
    /// How far the picture is shifted up, in points.
    public var shift: Double

    /// The server's browser works at a phone's size, so what Kumo reads is what you see; its
    /// stream doesn't say the size, so it's this.
    public static let phone = CGSize(width: 390, height: 844)

    public init(page: CGSize, width: Double, left: Double = 0, shift: Double = 0) {
        self.page = page
        self.width = width
        self.left = left
        self.shift = shift
    }

    /// The whole page in a room `room` big, as large as it fits, in the middle across. The page's
    /// viewport doesn't follow the room, so a page drawn edge to edge would hide its foot, where
    /// a site keeps its Continue, under the bar.
    public static func fitted(_ page: CGSize, in room: CGSize) -> PageGeometry {
        guard page.width > 0, page.height > 0, room.width > 0, room.height > 0 else {
            return PageGeometry(page: page, width: room.width)
        }
        let scale = min(room.width / page.width, room.height / page.height)
        let width = page.width * scale
        return PageGeometry(page: page, width: width, left: (room.width - width) / 2)
    }

    /// Points on screen for each CSS pixel.
    public var scale: Double { page.width > 0 ? width / page.width : 1 }

    /// How tall the picture is drawn.
    public var height: Double { page.height * scale }

    /// The page's CSS point under a point on the picture's frame, kept inside the viewport.
    public func page(at point: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max(0, (point.x - left) / scale), page.width),
            y: min(max(0, (point.y + shift) / scale), page.height))
    }

    /// Where a point on the page sits on screen.
    public func screen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * scale + left, y: point.y * scale - shift)
    }

    /// How far to shift the picture up so a field whose middle is at `y` (on the unshifted
    /// picture) sits in the room above the keyboard, `room` points tall, as Safari scrolls a field
    /// into view. No shift when it's already in view; never past the picture's end.
    public static func shift(toShow y: Double, room: Double, height: Double) -> Double {
        let margin = 72.0
        guard room > 0, y > room - margin else { return 0 }
        return min(max(0, y - room / 2), max(0, height - room))
    }
}

/// What a finger on the picture means, turned into what the stream carries: a touch that stays put
/// is a tap, however long it rests; a moving one scrolls, with a fling carrying on after it lifts.
/// The stream carries no held finger, so there's no drag or long press to make.
public struct TouchMapper: Sendable {
    /// How far a finger moves before it's no longer a tap, in points.
    public static let slop = 8.0

    public var geometry: PageGeometry
    /// The scroll still to carry on with after a finger lifted mid-movement.
    public private(set) var fling: Fling?

    private var state = State.idle

    private enum State: Sendable {
        case idle
        case pending(start: CGPoint)
        case scrolling(last: CGPoint, at: TimeInterval, velocity: Double)
    }

    public init(geometry: PageGeometry) { self.geometry = geometry }

    /// Whether a finger is on the page.
    public var isTouching: Bool {
        if case .idle = state { false } else { true }
    }

    public mutating func began(_ point: CGPoint, at time: TimeInterval) -> [BrowserInput] {
        fling = nil
        state = .pending(start: point)
        return []
    }

    public mutating func moved(_ point: CGPoint, at time: TimeInterval) -> [BrowserInput] {
        switch state {
        case .idle:
            return []
        case .pending(let start):
            guard hypot(point.x - start.x, point.y - start.y) > Self.slop else { return [] }
            state = .scrolling(last: point, at: time, velocity: 0)
            return [scroll(from: start, to: point)]
        case .scrolling(let last, let at, let velocity):
            let elapsed = max(time - at, 1.0 / 240)
            let instant = (point.y - last.y) / elapsed
            state = .scrolling(last: point, at: time, velocity: 0.7 * instant + 0.3 * velocity)
            return [scroll(from: last, to: point)]
        }
    }

    public mutating func ended(_ point: CGPoint, at time: TimeInterval) -> [BrowserInput] {
        defer { state = .idle }
        switch state {
        case .idle:
            return []
        case .pending(let start):
            let spot = geometry.page(at: start)
            return [.tap(x: spot.x, y: spot.y)]
        case .scrolling(let last, let at, let velocity):
            var inputs: [BrowserInput] = []
            if point.y != last.y { inputs.append(scroll(from: last, to: point)) }
            // A finger that stopped before lifting doesn't fling.
            if time - at < 0.08 {
                let fling = Fling(velocity: -velocity / geometry.scale)
                self.fling = fling.isMoving ? fling : nil
            }
            return inputs
        }
    }

    public mutating func cancelled() -> [BrowserInput] {
        state = .idle
        return []
    }

    /// The next stretch of a fling, `elapsed` seconds on; `nil` once it has come to rest.
    public mutating func flung(_ elapsed: TimeInterval) -> BrowserInput? {
        guard var fling else { return nil }
        let input = fling.step(elapsed)
        self.fling = fling.isMoving ? fling : nil
        return input
    }

    /// A finger moving from `from` to `to` scrolls the page the other way: up the screen is down
    /// the page.
    private func scroll(from: CGPoint, to: CGPoint) -> BrowserInput {
        .scroll(dy: -(to.y - from.y) / geometry.scale)
    }
}

/// A scroll carrying on after the finger lifted, slowing as a scroll view's does.
public struct Fling: Sendable, Equatable {
    /// CSS pixels a second, down the page.
    public var velocity: Double

    /// Below this, in CSS pixels a second, it has come to rest.
    static let rest = 30.0

    public var isMoving: Bool { abs(velocity) >= Self.rest }

    /// Scrolls on for `elapsed` seconds, slowing as it goes.
    public mutating func step(_ elapsed: TimeInterval) -> BrowserInput {
        let input = BrowserInput.scroll(dy: velocity * elapsed)
        velocity *= pow(0.998, elapsed * 1000)
        return input
    }
}

/// The native field you type into, and what each change to it sends: the keys that make the same
/// change in the page's field, where its caret is. The page's field may hold text this one doesn't
/// show, so deleting past what you typed deletes on the page. Start a new one when the page's focus
/// may have moved, such as after a tap, so its text is only what you typed there.
public struct FieldMirror: Sendable, Equatable {
    /// What the native field holds.
    public private(set) var text = ""

    public init() {}

    /// The native field changed to `new`: typed, deleted, pasted or filled in by iOS.
    public mutating func change(to new: String) -> [BrowserInput] {
        defer { text = new }
        return TypedEdit.inputs(from: text, to: new)
    }

    /// Delete with the native field empty: on the page, it deletes what was there before.
    public func deleteWhenEmpty() -> [BrowserInput] {
        text.isEmpty ? [.key(.backspace)] : []
    }
}

/// What the phone's typing sends. The native field mirrors what you've typed into the page's field
/// since it took the focus, with the caret at its end; each change becomes the keys that make the
/// same change on the page: back over what follows, delete what went, type what came, and forward
/// again.
public enum TypedEdit {
    public static func inputs(from old: String, to new: String) -> [BrowserInput] {
        guard old != new else { return [] }
        let before = Array(old)
        let after = Array(new)
        var prefix = 0
        while prefix < before.count, prefix < after.count, before[prefix] == after[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < before.count - prefix, suffix < after.count - prefix,
            before[before.count - 1 - suffix] == after[after.count - 1 - suffix]
        {
            suffix += 1
        }
        let removed = before.count - prefix - suffix
        let inserted = String(after[prefix..<(after.count - suffix)])
        var inputs = [BrowserInput](repeating: .key(.arrowLeft), count: suffix)
        inputs += [BrowserInput](repeating: .key(.backspace), count: removed)
        if !inserted.isEmpty { inputs.append(.text(inserted)) }
        inputs += [BrowserInput](repeating: .key(.arrowRight), count: suffix)
        return inputs
    }
}

/// The keyboard to offer, so iOS offers what fits: Passwords for a login, the code from Messages
/// for a one-time code. The stream doesn't say which field has the focus, so it follows what Kumo
/// asked your hand for, on the full keyboard: a number pad would trap a code with letters in it.
public struct KeyboardSpec: Sendable, Equatable {
    public var content: Content
    public var corrects: Bool
    public var capitalises: Bool
    public var returnKey: ReturnKey

    /// What iOS should offer to fill it with.
    public enum Content: Sendable, Equatable {
        case username, oneTimeCode, none
    }

    public enum ReturnKey: Sendable, Equatable {
        case go, done
    }

    public init(need: BrowserNeedKind?) {
        switch need?.shown {
        case .login:
            content = .username
            corrects = false
            capitalises = false
            returnKey = .go
        case .code:
            content = .oneTimeCode
            corrects = false
            capitalises = false
            returnKey = .done
        default:
            content = .none
            corrects = true
            capitalises = true
            returnKey = .go
        }
    }
}
