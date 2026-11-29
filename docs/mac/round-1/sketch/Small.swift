import AppKit
import SwiftUI

// MARK: 5 · Small pieces

/// Kumo's app icon, as on the phone: the pebble in bone dots on dark, no eyes.
struct AppIcon: View {
    var side: CGFloat = 38
    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.23, style: .continuous)
            .fill(LinearGradient(colors: [hex(0x2A2E34), hex(0x15171B)], startPoint: .top, endPoint: .bottom))
            .overlay(Kumo(size: side * 0.78, glow: 0.85, eyes: .none))
            .frame(width: side, height: side)
    }
}

struct Banner<Extra: View>: View {
    let time: String
    let text: String
    @ViewBuilder var extra: Extra
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                AppIcon()
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("Kumo").font(sans(13, .semibold)).foregroundStyle(.white)
                        Spacer()
                        Text(time).font(sans(12)).foregroundStyle(.white.opacity(0.55))
                    }
                    Text(text).font(sans(13)).foregroundStyle(.white.opacity(0.92)).lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            extra
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(hex(0x2B2C31).opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.13), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }
}

func bannerButton(_ t: String, primary: Bool = false) -> some View {
    Text(t).font(sans(12.5, .medium)).foregroundStyle(primary ? hex(0x14161A) : .white)
        .frame(maxWidth: .infinity).frame(height: 28)
        .background(Capsule().fill(primary ? hex(0xE2E5E9) : Color.white.opacity(0.12)))
}

struct NotificationsStill: View {
    var body: some View {
        Desktop(menu: MenuBar(clock: "Tue 24 Nov  16:52", kumoBadge: true)) {
            EditorWindow()
                .frame(width: 1300, height: 790)
                .offset(y: 70)
            VStack(alignment: .trailing, spacing: 10) {
                Banner(time: "now", text: "Sam at Halcyon wrote back. I've drafted a reply for you to look at; nothing goes until you say.") {
                    HStack(spacing: 8) {
                        bannerButton("Open the draft", primary: true)
                        bannerButton("Later")
                    }
                    .padding(.leading, 50)
                }
                Banner(time: "16:31", text: "Omar's in for Thursday. Orrin's at 19:30, booked for two.") {
                    HStack(spacing: 8) {
                        Text("Reply to Kumo").font(sans(12.5)).foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        sym("arrow.up.circle.fill", 18, .white.opacity(0.35))
                    }
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
                    .padding(.leading, 50)
                }
            }
            .frame(width: 370)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 40).padding(.trailing, 14)
        }
    }
}

// The Desk, compact: Kumo's menu bar window.

struct DeskStill: View {
    var body: some View {
        Desktop(menu: MenuBar(app: "Finder", items: ["File", "Edit", "View", "Go", "Window", "Help"], clock: "Tue 24 Nov  07:10", kumoActive: true, kumoBadge: true)) {
            DeskPopover()
                .frame(width: 380)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 32).padding(.trailing, 118)
        }
    }
}

struct DeskPopover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ZStack(alignment: .topLeading) {
                    Kumo(size: 64, glow: 0.95, gaze: CGPoint(x: -0.6, y: 2.2), eyeColor: hex(0x1B1E22)).padding(.leading, 30).padding(.top, 12)
                    Moon(size: 22)
                }
                Spacer()
                Capsuled { Text("2 for you").font(sans(12, .medium)).foregroundStyle(P.text) }
            }
            Text("Morning. Run with Leo at 07:30, then Northwind at 2. I tidied up overnight.")
                .font(serif(17)).foregroundStyle(P.text).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            sectionLabel("For you").padding(.top, 20).padding(.bottom, 6)
            need("envelope", "Reply to Sam at Halcyon", "A draft's ready")
            need("gift", "Mira's birthday dinner", "Pick a time")

            HStack(spacing: 8) {
                sectionLabel("Last night")
                Text("· dreamt at 04:00").font(sans(10.5)).foregroundStyle(P.tertiary)
            }
            .padding(.top, 16).padding(.bottom, 6)
            ForEach(["Your run moved to 07:30, before the rain", "Leo's two pages are one now", "Three late nights in a row"], id: \.self) { t in
                HStack(spacing: 10) {
                    Circle().fill(P.bone.opacity(0.8)).frame(width: 4, height: 4)
                    Text(t).font(sans(13)).foregroundStyle(P.text)
                }
                .padding(.vertical, 3)
            }
            Text("All of last night  ›").font(sans(12.5)).foregroundStyle(P.secondary).padding(.top, 4)

            sectionLabel("Today").padding(.top, 18).padding(.bottom, 4)
            DayThread(knots: [.init(at: 7.5, label: "07:30"), .init(at: 11, label: "11:00"), .init(at: 14, label: "14:00"), .init(at: 19.5, label: "19:30")], from: 6.5, to: 23, nowAt: 7.17)
            Text("Next: Run with Leo, the Meadows loop").font(sans(12)).foregroundStyle(P.tertiary).padding(.top, 2)

            HStack(spacing: 8) {
                sym("bubble.left", 12, P.tertiary)
                Text("Ask Kumo").font(sans(13)).foregroundStyle(P.tertiary)
                Spacer()
                KeyCap(t: "⌥ Space")
            }
            .padding(.horizontal, 12).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11).fill(P.field))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(P.line, lineWidth: 1))
            .padding(.top, 16)

            HStack {
                Text("Open Kumo").font(sans(12.5, .medium)).foregroundStyle(P.secondary)
                Spacer()
                sym("gearshape", 12, P.tertiary)
            }
            .padding(.top, 12)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(hex(0x1B1E22).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.13), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 30, y: 14)
    }

    func need(_ symbol: String, _ title: String, _ sub: String) -> some View {
        HStack(spacing: 11) {
            DotMono(symbol: symbol, side: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(serif(15, .semibold)).foregroundStyle(P.text)
                Text(sub).font(sans(12)).foregroundStyle(P.tertiary)
            }
            Spacer()
            sym("chevron.right", 10, P.tertiary)
        }
        .padding(.vertical, 5)
    }
}

// Settings: only what's the Mac's own. The box's settings stay on the phone.

struct SettingsStill: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack { TrafficLights(); Spacer() }
                Text("Kumo Settings").font(sans(13, .semibold)).foregroundStyle(P.text)
            }
            .padding(.horizontal, 16).frame(height: 44)

            VStack(spacing: 16) {
                group {
                    row("Appearance") {
                        HStack(spacing: 12) {
                            swatch("Dark", Pal.dark, true)
                            swatch("Light", Pal.light, false)
                            swatch("Match the Mac", nil, false)
                        }
                    }
                }
                group {
                    row("Quick window", note: "Ask from any app; the answer lands in your main chat.") { KeyCap(t: "⌥ Space").scaleEffect(1.15) }
                    divider
                    row("Send with", note: "Return makes a new line, so long messages stay comfortable.") { popup("⌘ Return") }
                    divider
                    row("Reflect full screen", note: "⇧⌘R opens a quiet page for writing at length.") { toggle(true) }
                }
                group {
                    row("Kumo in the menu bar", note: "The Desk at a glance: what needs you, last night, today.") { toggle(true) }
                    divider
                    row("Notify me", note: "Every message from Kumo, unless you're in its window.") { popup("When Kumo isn't in front") }
                    divider
                    row("Open at login") { toggle(true) }
                }
                group {
                    row("Your box", note: "Dreaming, full access and capabilities are set on your phone.") {
                        HStack(spacing: 6) {
                            Circle().fill(hex(0x6FCF97)).frame(width: 7, height: 7)
                            Text("Connected · Ito 0.21").font(sans(13)).foregroundStyle(P.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
            Spacer(minLength: 0)
        }
        .background(P.bg)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.13), lineWidth: 1))
    }

    var divider: some View { Rectangle().fill(P.line.opacity(0.6)).frame(height: 1).padding(.leading, 14) }

    func tab(_ symbol: String, _ title: String, _ on: Bool) -> some View {
        VStack(spacing: 3) {
            sym(symbol, 17, on ? P.text : P.secondary)
            Text(title).font(sans(11, .medium)).foregroundStyle(on ? P.text : P.secondary)
        }
        .frame(width: 92, height: 48)
        .background(RoundedRectangle(cornerRadius: 10).fill(on ? P.hover : .clear))
    }

    func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }
            .background(RoundedRectangle(cornerRadius: 12).fill(P.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(P.line.opacity(0.7), lineWidth: 1))
    }

    func row<C: View>(_ title: String, note: String? = nil, @ViewBuilder _ c: () -> C) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(sans(13)).foregroundStyle(P.text)
                if let note { Text(note).font(sans(11.5)).foregroundStyle(P.tertiary) }
            }
            Spacer()
            c()
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    func toggle(_ on: Bool) -> some View {
        Capsule().fill(on ? P.text : P.line).frame(width: 36, height: 20)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? P.bg : P.secondary).frame(width: 16, height: 16).padding(2) }
    }

    func popup(_ t: String) -> some View {
        HStack(spacing: 6) {
            Text(t).font(sans(13)).foregroundStyle(P.text)
            sym("chevron.up.chevron.down", 9, P.secondary)
        }
        .padding(.horizontal, 10).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 6).fill(P.glass))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(P.rim, lineWidth: 1))
    }

    func swatch(_ name: String, _ pal: Pal?, _ on: Bool) -> some View {
        VStack(spacing: 5) {
            ZStack {
                if let pal {
                    RoundedRectangle(cornerRadius: 8).fill(pal.bg)
                    Circle().fill(pal.bone.opacity(0.85)).frame(width: 12, height: 12).offset(x: -10, y: -4)
                    Capsule().fill(pal.dusk).frame(width: 26, height: 3).offset(x: 6, y: 8)
                } else {
                    HStack(spacing: 0) { Pal.dark.bg; Pal.light.bg }.clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .frame(width: 64, height: 42)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? P.text : P.line, lineWidth: on ? 2 : 1))
            Text(name).font(sans(11)).foregroundStyle(on ? P.text : P.secondary)
        }
    }
}
