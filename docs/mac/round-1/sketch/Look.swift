import AppKit
import SwiftUI

// Sketch only: Ito's look, redrawn statically so ImageRenderer can paint it on a Mac.
// Colours from Ari/Assets.xcassets; Kumo's halftone from Ari/Presence/Presence.swift.

struct Pal {
    var bg, surface, field, line, text, secondary, tertiary, bone, dusk, sidebar, amber: Color
    var dark: Bool
    var glass: Color { dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045) }
    var rim: Color { dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08) }
    var hover: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06) }

    static var c = Pal.dark
    static let dark = Pal(
        bg: hex(0x14161A), surface: hex(0x1E2226), field: hex(0x23272D), line: hex(0x353A40),
        text: hex(0xE2E5E9), secondary: hex(0xAAAEB4), tertiary: hex(0x888D92),
        bone: hex(0xE7DDCA), dusk: hex(0x7E7A72), sidebar: hex(0x1A1D21), amber: hex(0xE8A45C),
        dark: true)
    // Light is optional on the Mac: warm paper, ink dots for Kumo.
    static let light = Pal(
        bg: hex(0xF7F3EC), surface: hex(0xEFE9DF), field: hex(0xF0EAE0), line: hex(0xDAD2C4),
        text: hex(0x24221F), secondary: hex(0x5F5B55), tertiary: hex(0x8C877E),
        bone: hex(0x3A362F), dusk: hex(0xB0A99C), sidebar: hex(0xEEE8DE), amber: hex(0xC97B2E),
        dark: false)
}

var P: Pal { Pal.c }

func hex(_ v: UInt32) -> Color {
    Color(
        red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255,
        blue: Double(v & 0xff) / 255)
}

/// Two hands, as on the phone: Kumo writes in New York, Divy in SF Pro.
func serif(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w, design: .serif) }
func sans(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w) }

func sym(_ name: String, _ size: CGFloat = 13, _ color: Color? = nil, _ w: Font.Weight = .medium) -> some View {
    Image(systemName: name).font(.system(size: size, weight: w)).foregroundStyle(color ?? P.secondary)
}

// MARK: Kumo

enum Eyes { case open, half, closed, none }

struct Kumo: View {
    var size: CGFloat = 40
    var glow: Double = 1
    var gaze = CGPoint(x: 0, y: 2.6)
    var eyes: Eyes = .open
    var eyeColor: Color? = nil

    var body: some View {
        Canvas { c, area in
            let s = size / 40
            c.translateBy(
                x: area.width / 2 + gaze.x * 0.2 * s, y: area.height / 2 + (gaze.y * 0.15 - glow * 0.8) * s)
            c.scaleBy(x: s, y: s)
            c.rotate(by: .degrees(gaze.x * 0.8))
            c.fill(Kumo.halftone, with: .color(P.dusk.mix(with: P.bone, by: glow)))
            let ink = eyeColor ?? P.bg
            switch eyes {
            case .open, .half:
                let h = (5.6 + 0.5 * glow) * (eyes == .half ? 0.5 : 1)
                for side in [-1.0, 1.0] {
                    c.fill(
                        Path(ellipseIn: CGRect(x: side * 6.4 + gaze.x - 2.3, y: -1 + gaze.y - h / 2, width: 4.6, height: h)),
                        with: .color(ink))
                }
            case .closed:
                for side in [-1.0, 1.0] {
                    var p = Path()
                    p.move(to: CGPoint(x: side * 6.4 - 2.6, y: 0.6))
                    p.addQuadCurve(to: CGPoint(x: side * 6.4 + 2.6, y: 0.6), control: CGPoint(x: side * 6.4, y: 3.4))
                    c.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                }
            case .none: break
            }
        }
        .frame(width: size, height: size)
    }

    static let halftone: Path = {
        let outline = pebble(width: 35, height: 31)
        var dots = Path()
        let spacing = 2.5
        for (row, y) in stride(from: -16.0, through: 16.0, by: spacing * 0.87).enumerated() {
            let shift = row.isMultiple(of: 2) ? 0 : spacing / 2
            for x in stride(from: -18.0 + shift, through: 18.0, by: spacing)
            where outline.contains(CGPoint(x: x, y: y)) {
                let d = min(1, hypot(x / 17.5, y / 15.5))
                let size = 2.0 - 0.75 * d * d
                dots.addEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
            }
        }
        return dots
    }()

    static func pebble(width: Double, height: Double, roundness: Double = 2.3) -> Path {
        var path = Path()
        let a = width / 2, b = height / 2
        for step in 0...120 {
            let angle = Double(step) / 120 * 2 * .pi
            let c = cos(angle), s = sin(angle)
            let y = b * copysign(pow(abs(s), 2 / roundness), s)
            let x = a * copysign(pow(abs(c), 2 / roundness), c) * (1 + 0.04 * y / b)
            if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        path.closeSubpath()
        return path
    }
}

/// The menu bar's Kumo: a template pebble with bigger dots, so it reads at 16 pt.
struct MenuKumo: View {
    var color: Color = .white
    var badge = false
    var body: some View {
        Canvas { c, area in
            let outline = Kumo.pebble(width: area.width * 0.95, height: area.height * 0.84)
            c.translateBy(x: area.width / 2, y: area.height / 2)
            var dots = Path()
            let step = area.width / 7.2
            for (row, y) in stride(from: -area.height / 2, through: area.height / 2, by: step * 0.87).enumerated() {
                let shift = row.isMultiple(of: 2) ? 0 : step / 2
                for x in stride(from: -area.width / 2 + shift, through: area.width / 2, by: step)
                where outline.contains(CGPoint(x: x, y: y)) {
                    let r = step * 0.36
                    dots.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                }
            }
            c.fill(dots, with: .color(color))
            for side in [-1.0, 1.0] {
                c.blendMode = .destinationOut
                c.fill(
                    Path(ellipseIn: CGRect(x: side * area.width * 0.18 - 1.3, y: -2.6, width: 2.6, height: 4)),
                    with: .color(.black))
            }
        }
        .frame(width: 18, height: 16)
        .overlay(alignment: .topTrailing) {
            if badge { Circle().fill(Color.white).frame(width: 5.5, height: 5.5).offset(x: 2, y: -1) }
        }
    }
}

/// A halftone crescent: the moon over Kumo's shoulder.
struct Moon: View {
    var size: CGFloat = 30
    var body: some View {
        Canvas { c, area in
            let R = area.width / 2
            let step = area.width / 15
            var p = Path()
            for (row, y) in stride(from: step / 2, to: area.height, by: step * 0.87).enumerated() {
                let shift = row.isMultiple(of: 2) ? 0 : step / 2
                for x in stride(from: step / 2 + shift, to: area.width, by: step) {
                    let d = hypot(x - R, y - R) / R
                    let cut = hypot(x - R * 1.55, y - R * 0.62)
                    if d < 1 && cut > R * 0.8 {
                        let r = step * 0.42 * (1 - 0.45 * d * d)
                        p.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                    }
                }
            }
            c.fill(p, with: .color(P.bone))
        }
        .frame(width: size, height: size)
        .background(Circle().fill(P.bone.opacity(0.10)).blur(radius: size * 0.35).frame(width: size * 1.6, height: size * 1.6))
    }
}

/// A disc of bone dots with a letter or a symbol in denser dots: monograms and shelf glyphs.
struct DotMono: View {
    var letter: String? = nil
    var symbol: String? = nil
    var side: CGFloat = 40
    var body: some View {
        ZStack {
            DotDisc(step: 3.4 * side / 46, size: 0.34).opacity(0.22)
            DotDisc(step: 1.9 * side / 46, size: 0.44)
                .mask {
                    if let letter {
                        Text(letter).font(.system(size: 26 * side / 46, weight: .heavy, design: .serif))
                    } else if let symbol {
                        Image(systemName: symbol).font(.system(size: 21 * side / 46, weight: .heavy))
                    }
                }
        }
        .frame(width: side, height: side)
    }
}

struct DotDisc: View {
    let step: CGFloat
    let size: CGFloat
    var color: Color? = nil
    var body: some View {
        Canvas { c, area in
            let R = area.width / 2
            var dots = Path()
            var y = step / 2
            while y < area.height {
                var x = step / 2
                while x < area.width {
                    if hypot(x - R, y - R) < R {
                        let r = step * size
                        dots.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                    }
                    x += step
                }
                y += step
            }
            c.fill(dots, with: .color(color ?? P.bone))
        }
    }
}

/// The dotted thread, Ito's line: across a day, down a conversation.
struct DotLine: View {
    var vertical = false
    var gap: CGFloat = 6
    var r: CGFloat = 1.1
    var color: Color? = nil
    var body: some View {
        Canvas { c, area in
            var p = Path()
            let length = vertical ? area.height : area.width
            var t = gap / 2
            while t < length {
                let pt = vertical ? CGPoint(x: area.width / 2, y: t) : CGPoint(x: t, y: area.height / 2)
                p.addEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
                t += gap
            }
            c.fill(p, with: .color(color ?? P.tertiary.opacity(0.7)))
        }
        .frame(width: vertical ? 2 * r + 2 : nil, height: vertical ? nil : 2 * r + 2)
    }
}

/// A day as a dotted line with knots at its moments, as on the Desk.
struct DayThread: View {
    struct Knot { let at: Double; let label: String; var now = false }
    var knots: [Knot]
    var from = 6.0, to = 24.0
    var nowAt: Double? = nil
    var labels = true
    var body: some View {
        GeometryReader { g in
            let x = { (h: Double) in CGFloat((h - from) / (to - from)) * g.size.width }
            ZStack(alignment: .topLeading) {
                DotLine(gap: 5, r: 1).frame(width: g.size.width).offset(y: 6)
                if let nowAt {
                    DotLine(gap: 3, r: 1.3, color: P.bone).frame(width: x(nowAt)).offset(y: 5.7)
                    Circle().stroke(P.bone, lineWidth: 1.5).frame(width: 11, height: 11)
                        .background(Circle().fill(P.bone).frame(width: 4, height: 4))
                        .offset(x: x(nowAt) - 5.5, y: 2)
                }
                ForEach(knots.indices, id: \.self) { i in
                    let k = knots[i]
                    HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { _ in Circle().fill(P.bone.opacity(0.85)).frame(width: 3.6, height: 3.6) }
                    }
                    .offset(x: x(k.at) - 12, y: 5.5)
                    if labels {
                        Text(k.label).font(sans(11)).foregroundStyle(P.secondary).fixedSize()
                            .offset(x: x(k.at) - 12, y: 18)
                    }
                }
            }
        }
        .frame(height: labels ? 34 : 14)
    }
}

/// The trail under Divy's message: what Kumo did, quietly.
struct Trail: View {
    let steps: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(steps.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    Circle().fill(P.tertiary).frame(width: 4, height: 4)
                    Text(steps[i]).font(sans(12)).foregroundStyle(P.tertiary)
                }
            }
        }
        .padding(.leading, 1)
        .overlay(alignment: .leading) { DotLine(vertical: true, gap: 4, r: 0.6).padding(.vertical, 2).offset(x: 0.2) }
    }
}

struct Capsuled<C: View>: View {
    var filled = false
    var height: CGFloat = 28
    @ViewBuilder var content: C
    var body: some View {
        content
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(Capsule().fill(filled ? P.text : P.surface))
            .overlay(Capsule().stroke(filled ? Color.clear : P.line, lineWidth: 1))
    }
}

func chip(_ t: String, filled: Bool = false) -> some View {
    Capsuled(filled: filled) {
        Text(t).font(sans(13, filled ? .semibold : .regular)).foregroundStyle(filled ? P.bg : P.text)
    }
}

/// A glass control in a toolbar.
struct Glass<C: View>: View {
    var height: CGFloat = 30
    @ViewBuilder var content: C
    var body: some View {
        content
            .padding(.horizontal, 11)
            .frame(height: height)
            .background(Capsule().fill(P.glass))
            .overlay(Capsule().stroke(P.rim, lineWidth: 1))
    }
}

struct KeyCap: View {
    let t: String
    var body: some View {
        Text(t).font(sans(11, .medium)).foregroundStyle(P.secondary)
            .padding(.horizontal, 6).frame(height: 19)
            .background(RoundedRectangle(cornerRadius: 5).fill(P.glass))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(P.rim, lineWidth: 1))
    }
}

func sectionLabel(_ t: String) -> some View {
    Text(t.uppercased()).font(sans(10.5, .semibold)).kerning(0.6).foregroundStyle(P.tertiary)
}

// MARK: Small dotted illustrations, as on the Made shelf

enum ThumbKind { case route, compare, menu, rooms, stories, classes }

struct Thumb: View {
    let kind: ThumbKind
    var body: some View {
        Canvas { c, a in
            let w = a.width, h = a.height
            let dotColor = P.bone.opacity(0.75)
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: Color) {
                c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(col))
            }
            switch kind {
            case .route:
                var t: CGFloat = 0
                while t <= 1 {
                    let x = w * (0.12 + 0.76 * t)
                    let y = h * (0.62 - 0.28 * sin(t * .pi * 1.6))
                    dot(x, y, 1.1, dotColor)
                    t += 0.025
                }
                dot(w * 0.12, h * 0.62, 3.5, P.bone)
                dot(w * 0.5, h * 0.4, 4, P.amber)
                dot(w * 0.88, h * 0.5, 3.5, P.bone)
            case .compare, .classes:
                for col in 0..<3 {
                    let x0 = w * (0.2 + CGFloat(col) * 0.22)
                    let r = CGRect(x: x0, y: h * 0.18, width: w * 0.17, height: h * 0.64)
                    c.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(P.bone.opacity(col == (kind == .compare ? 1 : 0) ? 0.9 : 0.25)), lineWidth: 1)
                    for row in 0..<5 {
                        for k in 0..<3 {
                            dot(r.minX + r.width * (0.25 + CGFloat(k) * 0.25), r.minY + r.height * (0.18 + CGFloat(row) * 0.16), 1.1, dotColor)
                        }
                    }
                }
            case .menu:
                for row in 0..<4 {
                    let y = h * (0.32 + CGFloat(row) * 0.12)
                    let len = w * (row == 0 ? 0.3 : 0.5 - CGFloat(row % 2) * 0.12)
                    c.fill(Path(roundedRect: CGRect(x: w / 2 - len / 2, y: y, width: len, height: 2), cornerRadius: 1), with: .color(dotColor))
                }
                for k in 0..<3 { dot(w * (0.46 + CGFloat(k) * 0.04), h * 0.2, 1.3, dotColor) }
            case .rooms:
                let rooms = [CGRect(x: w * 0.1, y: h * 0.2, width: w * 0.25, height: h * 0.6),
                             CGRect(x: w * 0.38, y: h * 0.2, width: w * 0.24, height: h * 0.6),
                             CGRect(x: w * 0.65, y: h * 0.2, width: w * 0.25, height: h * 0.6)]
                for r in rooms {
                    c.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(P.bone.opacity(0.55)),
                             style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [0.5, 3]))
                }
                for (i, x) in [0.22, 0.5, 0.78].enumerated() { dot(w * x, h * 0.5, 3.4, i == 1 ? P.amber : P.bone) }
            case .stories:
                for row in 0..<3 {
                    let y = h * (0.3 + CGFloat(row) * 0.2)
                    dot(w * 0.22, y, 2.6, P.bone)
                    var x = w * 0.3
                    let end = w * (0.8 - (row == 1 ? 0 : 0.12))
                    while x < end { dot(x, y, 1, dotColor); x += 4 }
                    if row == 1 { dot(w * 0.62, y, 2.6, P.amber) }
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(P.dark ? hex(0x262A30) : hex(0xE7E0D4)))
    }
}
