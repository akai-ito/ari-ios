import AppKit
import SwiftUI

// MARK: Window chrome (macOS 26: inset glass sidebar, glass toolbar controls)

struct TrafficLights: View {
    var active = true
    var body: some View {
        HStack(spacing: 8) {
            ForEach([hex(0xFF5F57), hex(0xFEBC2E), hex(0x28C840)], id: \.self) { c in
                Circle().fill(active ? c : P.line).frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Color.black.opacity(0.18), lineWidth: 0.5))
            }
        }
    }
}

struct MacWindow<Side: View, Main: View>: View {
    var sidebarWidth: CGFloat = 272
    @ViewBuilder var side: Side
    @ViewBuilder var main: Main
    var body: some View {
        HStack(spacing: 0) {
            side
                .frame(width: sidebarWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(P.sidebar))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(P.rim, lineWidth: 1))
                .padding(8)
            main.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(P.bg)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(P.dark ? 0.13 : 0.5), lineWidth: 1))
    }
}

// MARK: Sidebar

struct ThreadItem {
    let title: String
    let latest: String
    let time: String
    var glyph: String? = nil
    var fresh = false
    var done = false
}

enum Place: String { case main, journal, places, people, made, reflect }

struct Sidebar: View {
    var selected: Place
    var mainLatest = "Kiln can hold the table till 20:00."
    var mainTime = "16:44"
    var groups: [(String, [ThreadItem])] = tuesdayThreads

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                TrafficLights()
                Spacer()
                sym("sidebar.left", 14, P.tertiary)
                sym("square.and.pencil", 14, P.tertiary)
            }
            .padding(.horizontal, 14).frame(height: 46)

            HStack(spacing: 7) {
                sym("magnifyingglass", 12, P.tertiary)
                Text("Search everything").font(sans(13)).foregroundStyle(P.tertiary)
                Spacer()
                KeyCap(t: "⌘F")
            }
            .padding(.horizontal, 9).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 9).fill(P.glass))
            .padding(.horizontal, 10).padding(.bottom, 10)

            mainRow.padding(.horizontal, 8)

            ForEach(groups.indices, id: \.self) { g in
                sectionLabel(groups[g].0).padding(.leading, 18).padding(.top, 14).padding(.bottom, 4)
                ForEach(groups[g].1.indices, id: \.self) { i in
                    ThreadRow(item: groups[g].1[i], selected: selected == .reflect && g == 0 && i == 0)
                        .padding(.horizontal, 8)
                }
            }

            Spacer(minLength: 10)

            sectionLabel("Life").padding(.leading, 18).padding(.bottom, 4)
            LifeRow(title: "Journal", symbol: "book.closed", selected: selected == .journal)
            LifeRow(title: "Places", symbol: "globe.europe.africa", selected: selected == .places)
            LifeRow(title: "People", symbol: "person.2", selected: selected == .people)
            LifeRow(title: "Made", symbol: "square.stack", selected: selected == .made)
                .padding(.bottom, 12)
        }
    }

    var mainRow: some View {
        HStack(spacing: 10) {
            Kumo(size: 26, glow: 0.9, eyeColor: selected == .main ? hex(0x2A2E33) : P.sidebar)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Kumo").font(sans(13.5, .semibold)).foregroundStyle(P.text)
                    Spacer()
                    Text(mainTime).font(sans(11)).foregroundStyle(P.tertiary)
                }
                Text(mainLatest).font(sans(12)).foregroundStyle(P.secondary).lineLimit(1)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 9).fill(selected == .main ? (P.dark ? hex(0x2A2E33) : hex(0xE2DBCF)) : Color.clear))
    }
}

struct ThreadRow: View {
    let item: ThreadItem
    var selected = false
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Group {
                if item.done {
                    sym("checkmark", 9, P.tertiary, .bold)
                } else {
                    Circle().stroke(P.secondary, lineWidth: 1.2).frame(width: 9, height: 9)
                }
            }
            .frame(width: 12, height: 16)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(item.title).font(sans(13, .medium)).foregroundStyle(item.done ? P.tertiary : P.text).lineLimit(1)
                    if let g = item.glyph { sym(g, 10, P.tertiary) }
                    if item.fresh { Circle().fill(P.text).frame(width: 5, height: 5) }
                    Spacer(minLength: 4)
                    Text(item.time).font(sans(11)).foregroundStyle(P.tertiary)
                }
                Text(item.latest).font(sans(12)).foregroundStyle(P.tertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(selected ? (P.dark ? hex(0x2A2E33) : hex(0xE2DBCF)) : Color.clear))
    }
}

struct LifeRow: View {
    let title: String
    let symbol: String
    var selected = false
    var body: some View {
        HStack(spacing: 10) {
            sym(symbol, 13, P.bone).frame(width: 20)
            Text(title).font(sans(13, .medium)).foregroundStyle(P.text)
            Spacer()
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? (P.dark ? hex(0x2A2E33) : hex(0xE2DBCF)) : Color.clear))
        .padding(.horizontal, 8)
    }
}

let tuesdayThreads: [(String, [ThreadItem])] = [
    ("Today", [
        ThreadItem(title: "Dinner tonight", latest: "That's what I'd get for two.", time: "16:02", fresh: true),
        ThreadItem(title: "Gallery guide", latest: "3 rooms in walking order · 3 to spot", time: "15:26", glyph: "doc.text"),
        ThreadItem(title: "Three stories for the final", latest: "Cut the middle of the second one.", time: "09:12", glyph: "doc.text"),
    ]),
    ("Yesterday", [
        ThreadItem(title: "Spare room shelves", latest: "The desk comes on Thursday.", time: "21:30"),
        ThreadItem(title: "Mira's birthday", latest: "The ceramics class, booked for two.", time: "18:05"),
    ]),
    ("Sunday", [
        ThreadItem(title: "Running shoes", latest: "Three pairs, side by side", time: "11:40", glyph: "doc.text"),
        ThreadItem(title: "Lisbon in March", latest: "Leo's in, Omar's a maybe.", time: "10:15"),
    ]),
    ("Last week", [
        ThreadItem(title: "Mum's Christmas visit", latest: "Trains booked for the 19th.", time: "Fri"),
        ThreadItem(title: "Halcyon prep", latest: "Sam's notes, ready for 11:00.", time: "Thu", glyph: "doc.text"),
        ThreadItem(title: "Boiler reminder", latest: "Fixed, so I dropped Friday's reminder.", time: "Thu", done: true),
    ]),
]

// MARK: Toolbar

struct ContentToolbar<Lead: View, Trail: View>: View {
    var kumo: Kumo? = nil
    @ViewBuilder var lead: Lead
    @ViewBuilder var trail: Trail
    var body: some View {
        ZStack {
            HStack(spacing: 10) {
                lead
                Spacer()
                trail
            }
            if let kumo { kumo }
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
    }
}

// MARK: Conversation pieces

struct KumoSays: View {
    let text: String
    var size: CGFloat = 16
    var body: some View {
        Text(text).font(serif(size)).foregroundStyle(P.text).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct YouSay: View {
    let text: String
    var body: some View {
        HStack {
            Spacer(minLength: 140)
            Text(text).font(sans(14.5)).foregroundStyle(P.text).lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 15).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(P.surface))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(P.line, lineWidth: 1))
        }
    }
}

struct Elbow: View {
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 1, y: 0))
            p.addLine(to: CGPoint(x: 1, y: 11))
            p.addLine(to: CGPoint(x: 12, y: 11))
        }
        .stroke(P.tertiary.opacity(0.8), lineWidth: 1)
        .frame(width: 14, height: 14)
    }
}

struct ThreadLine: View {
    var name: String? = nil
    var latest: String
    var fresh = false
    var body: some View {
        HStack(spacing: 8) {
            Elbow().offset(y: -5)
            HStack(spacing: 7) {
                Circle().stroke(P.secondary, lineWidth: 1.2).frame(width: 9, height: 9)
                if let name {
                    Text(name).font(sans(13, .semibold)).foregroundStyle(P.text)
                    if fresh { Circle().fill(P.text).frame(width: 4, height: 4) }
                }
                Text(latest).font(sans(13)).foregroundStyle(P.secondary).lineLimit(1)
                sym("chevron.right", 9, P.tertiary)
            }
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(P.surface))
            .overlay(Capsule().stroke(P.line, lineWidth: 1))
            Spacer()
        }
    }
}

struct MadeCard: View {
    let kind: ThumbKind
    let title: String
    let meta: String
    let foot: String
    var body: some View {
        HStack(spacing: 14) {
            Thumb(kind: kind).frame(width: 128, height: 84)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    sym("doc.text", 10, P.tertiary)
                    Text("Page").font(sans(11, .medium)).foregroundStyle(P.tertiary)
                }
                Text(title).font(serif(17, .semibold)).foregroundStyle(P.text)
                Text(meta).font(sans(12.5)).foregroundStyle(P.secondary)
                Text(foot).font(sans(11.5)).foregroundStyle(P.tertiary)
            }
            Spacer()
            chip("Open ›", filled: true)
        }
        .padding(10).padding(.trailing, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(P.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(P.line, lineWidth: 1))
    }
}

struct Approval: View {
    let quote: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(quote).font(sans(13.5)).foregroundStyle(P.secondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .frame(maxWidth: 520, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(P.surface))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(P.line, lineWidth: 1))
            HStack(spacing: 8) {
                chip("Send it", filled: true)
                chip("Change it")
                chip("Not now")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InMotion: View {
    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle().fill(P.bone.opacity(0.15)).frame(width: 24, height: 24)
                sym("airplane", 11, P.bone)
            }
            Text("Florence").font(sans(13, .semibold)).foregroundStyle(P.text)
            Text("·  11–14 Dec  ·").font(sans(13)).foregroundStyle(P.secondary)
            Text("4").font(sans(13, .semibold)).foregroundStyle(P.text)
            Text("to do  ·  +1").font(sans(13)).foregroundStyle(P.secondary)
            Spacer()
            sym("chevron.up", 11, P.tertiary)
        }
        .padding(.horizontal, 8).padding(.trailing, 6).frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 12).fill(P.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(P.line, lineWidth: 1))
    }
}

struct Caret: View {
    var height: CGFloat = 18
    var body: some View { RoundedRectangle(cornerRadius: 1).fill(P.bone).frame(width: 2, height: height) }
}

struct Composer: View {
    let draft: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            (Text(draft) + Text(" ▏").foregroundColor(P.bone))
                .font(sans(14.5)).foregroundStyle(P.text).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 16) {
                sym("plus", 14, P.secondary)
                sym("mic", 14, P.secondary)
                Spacer()
                Text("Return for a new line").font(sans(11)).foregroundStyle(P.tertiary)
                HStack(spacing: 4) { KeyCap(t: "⌘↩"); Text("sends").font(sans(11)).foregroundStyle(P.tertiary) }
                Divider().frame(height: 16)
                HStack(spacing: 5) {
                    sym("arrow.up.left.and.arrow.down.right", 11, P.secondary)
                    Text("Reflect").font(sans(12, .medium)).foregroundStyle(P.secondary)
                    KeyCap(t: "⇧⌘R")
                }
                ZStack {
                    Circle().fill(P.text).frame(width: 28, height: 28)
                    sym("arrow.up", 13, P.bg, .bold)
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(P.field))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(P.line, lineWidth: 1))
    }
}

/// Bottom-aligned scroll content that fades out under the toolbar.
struct ScrolledToEnd<C: View>: View {
    var fade: CGFloat = 70
    var top = false
    @ViewBuilder var content: C
    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: top ? .top : .bottom)
            .clipped()
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top ? 1 : fade)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: top ? fade : 1)
                })
    }
}

// MARK: The desktop around the quick window, notifications and the Desk

struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [hex(0x1C2433), hex(0x2B2530), hex(0x3A2C26)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(hex(0x5B6E8C).opacity(0.45)).frame(width: 900).blur(radius: 160).offset(x: -420, y: -300)
            Circle().fill(hex(0xC98A55).opacity(0.35)).frame(width: 800).blur(radius: 170).offset(x: 480, y: 340)
            Circle().fill(hex(0x8C6E9C).opacity(0.25)).frame(width: 600).blur(radius: 150).offset(x: 300, y: -260)
        }
    }
}

struct MenuBar: View {
    var app = "Xcode"
    var items = ["File", "Edit", "View", "Find", "Navigate", "Editor", "Product", "Window", "Help"]
    var clock = "Tue 24 Nov  15:10"
    var kumoActive = false
    var kumoBadge = false
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 20) {
                sym("apple.logo", 14, .white)
                Text(app).font(sans(13, .bold)).foregroundStyle(.white)
                ForEach(items, id: \.self) {
                    Text($0).font(sans(13)).foregroundStyle(.white.opacity(0.92))
                }
            }
            Spacer()
            HStack(spacing: 18) {
                MenuKumo(badge: kumoBadge)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5).fill(kumoActive ? Color.white.opacity(0.22) : .clear))
                sym("battery.75percent", 15, .white)
                sym("wifi", 13, .white)
                sym("magnifyingglass", 13, .white)
                sym("switch.2", 13, .white)
                Text(clock).font(sans(13, .medium)).foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 26)
        .background(Color.black.opacity(0.18))
    }
}

/// Another app, so the quick window has something to float over.
struct EditorWindow: View {
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack { TrafficLights(active: false); Spacer() }.padding(.horizontal, 14).frame(height: 46)
                ForEach(Array(["Runner", "  Sources", "    App.swift", "    RoutePlanner.swift", "    PaceChart.swift", "    Splits.swift", "    Weather.swift", "  Tests", "    RoutePlannerTests.swift", "  Package.swift"].enumerated()), id: \.offset) { i, f in
                    Text(f).font(sans(12.5)).foregroundStyle(i == 3 ? Color.white : Color.white.opacity(0.65))
                        .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(i == 3 ? Color.white.opacity(0.1) : .clear))
                        .padding(.horizontal, 6)
                }
                Spacer()
            }
            .frame(width: 240)
            .background(hex(0x232327))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text("RoutePlanner.swift").font(sans(13, .semibold)).foregroundStyle(.white.opacity(0.9))
                    Spacer()
                }
                .padding(.horizontal, 16).frame(height: 46)
                .background(hex(0x2A2A2F))
                CodeView().padding(.top, 10)
                Spacer()
            }
            .background(hex(0x1F1F24))
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 30, y: 14)
    }
}

struct CodeView: View {
    let lines = [
        "import Foundation",
        "",
        "/// Picks a loop that fits the time you have and the weather coming.",
        "struct RoutePlanner {",
        "    let routes: [Route]",
        "    let forecast: Forecast",
        "",
        "    func best(for minutes: Int, at start: Date) -> Route? {",
        "        let dry = forecast.dryWindow(from: start)",
        "        return routes",
        "            .filter { $0.minutes(at: .easy) <= minutes }",
        "            .filter { dry.contains($0.finish(from: start)) }",
        "            .max(by: { $0.score < $1.score })",
        "    }",
        "",
        "    // TODO: prefer the canal when it's windy",
        "    func splits(for route: Route, pace: Pace) -> [Split] {",
        "        route.segments.map { segment in",
        "            Split(name: segment.name, seconds: pace.seconds(over: segment.metres))",
        "        }",
        "    }",
        "}",
        "",
        "extension Route {",
        "    var score: Double { shade * 0.3 + (isLoop ? 1 : 0) - hills * 0.2 }",
        "}",
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(lines.indices, id: \.self) { i in
                HStack(spacing: 18) {
                    Text("\(i + 1)").font(.system(size: 12.5, design: .monospaced)).foregroundStyle(.white.opacity(0.3)).frame(width: 26, alignment: .trailing)
                    colored(lines[i])
                }
            }
        }
        .padding(.leading, 10)
    }

    func colored(_ line: String) -> Text {
        let mono = Font.system(size: 12.5, design: .monospaced)
        if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
            return Text(line).font(mono).foregroundColor(hex(0x7F8C98))
        }
        let keywords: Set<String> = ["import", "struct", "let", "var", "func", "return", "extension", "in", "for", "at"]
        var out = Text("")
        var word = ""
        func flush() {
            guard !word.isEmpty else { return }
            let color: Color
            if keywords.contains(word) { color = hex(0xFF7AB2) }
            else if word.first?.isUppercase == true { color = hex(0x9EF1DD) }
            else if word.first?.isNumber == true { color = hex(0xD9C97C) }
            else { color = hex(0xDFDFE0) }
            out = out + Text(word).font(mono).foregroundColor(color)
            word = ""
        }
        for ch in line {
            if ch.isLetter || ch.isNumber || ch == "$" {
                word.append(ch)
            } else {
                flush()
                out = out + Text(String(ch)).font(mono).foregroundColor(hex(0xDFDFE0))
            }
        }
        flush()
        return out
    }
}

struct Desktop<C: View>: View {
    var menu: MenuBar
    @ViewBuilder var content: C
    var body: some View {
        ZStack(alignment: .top) {
            Wallpaper()
            content
            menu
        }
    }
}
