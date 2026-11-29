import AppKit
import SwiftUI

// MARK: 4 · Reading and looking back, in the same window

struct LifeWindow<List: View, Detail: View>: View {
    var selected: Place
    var listWidth: CGFloat = 300
    var hasList = true
    @ViewBuilder var list: List
    @ViewBuilder var detail: Detail
    var body: some View {
        MacWindow {
            Sidebar(selected: selected)
        } main: {
            HStack(spacing: 0) {
                if hasList {
                    list.frame(width: listWidth).frame(maxHeight: .infinity, alignment: .top)
                    Rectangle().fill(P.line.opacity(0.6)).frame(width: 1)
                }
                detail.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

struct ListHeader: View {
    let title: String
    let sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(serif(24, .semibold)).foregroundStyle(P.text)
            Text(sub).font(sans(12)).foregroundStyle(P.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
    }
}

func rowFill(_ on: Bool) -> some View {
    RoundedRectangle(cornerRadius: 10).fill(on ? (P.dark ? hex(0x23272C) : hex(0xE9E2D6)) : Color.clear)
}

// 4a · The journal

struct JournalStill: View {
    struct Day { let day: String; let title: String; let knots: [Double] }
    let days: [Day] = [
        Day(day: "Tue 24", title: "The final, then Kiln", knots: [7.5, 11, 14, 19.75]),
        Day(day: "Mon 23", title: "Shelves up, and a late one", knots: [9, 13, 18, 23]),
        Day(day: "Sun 22", title: "A long run and a slow lunch", knots: [8, 12.5, 16]),
        Day(day: "Sat 21", title: "Five-a-side, then chips in the rain", knots: [10, 13, 20]),
        Day(day: "Fri 20", title: "Ceramics with Mira", knots: [9, 18.5]),
        Day(day: "Thu 19", title: "Orrin's with Omar", knots: [9, 12, 19.5]),
        Day(day: "Wed 18", title: "Dinner for Mira's parents", knots: [9, 14, 19]),
        Day(day: "Tue 17", title: "Northwind's panel", knots: [9, 11, 15]),
        Day(day: "Mon 16", title: "Rain all day; the boiler", knots: [8, 17]),
    ]

    var body: some View {
        LifeWindow(selected: .journal) {
            VStack(alignment: .leading, spacing: 2) {
                ListHeader(title: "Journal", sub: "Written each night while you sleep")
                sectionLabel("November").padding(.horizontal, 20).padding(.bottom, 4)
                ForEach(days.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(days[i].day).font(sans(11.5, .semibold)).foregroundStyle(P.tertiary)
                            Spacer()
                        }
                        Text(days[i].title).font(serif(15)).foregroundStyle(P.text).lineLimit(1)
                        DayThread(knots: days[i].knots.map { .init(at: $0, label: "") }, labels: false)
                            .scaleEffect(x: 1, y: 0.8)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(rowFill(i == 0))
                    .padding(.horizontal, 8)
                }
            }
        } detail: {
            VStack(spacing: 0) {
                ContentToolbar {
                    Glass { sym("chevron.left", 12) }
                    Glass { sym("chevron.right", 12, P.tertiary.opacity(0.5)) }
                } trail: {
                    Glass { HStack(spacing: 6) { sym("map", 12); Text("On the map").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                    Glass { sym("square.and.arrow.up", 12) }
                }
                ScrolledToEnd(fade: 90, top: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Tuesday 24 November").font(serif(34, .semibold)).foregroundStyle(P.text)
                        Text("Edinburgh  ·  6 places  ·  with Leo and Mira").font(sans(13)).foregroundStyle(P.tertiary).padding(.top, 6)
                        DayThread(knots: [
                            .init(at: 7.5, label: "07:30 Run"), .init(at: 11, label: "11:00 Prep"),
                            .init(at: 14, label: "14:00 The final"), .init(at: 19.75, label: "19:45 Kiln with Mira"),
                        ], from: 6, to: 24.5)
                        .padding(.top, 26).padding(.bottom, 30)

                        Text("You ran with Leo before the rain and talked about Lisbon most of the way round the Meadows. He's in for March; Omar is still a maybe.\n\nThe final was at two. You came out smiling and said the migration story landed, the one we cut down on Sunday. They'll write by Friday. You didn't say how you felt about that, only that you were hungry.\n\nKiln with Mira at quarter to eight, a little late. The clay pot noodles again, and a plan for her birthday that she doesn't know about yet.")
                            .font(serif(18)).foregroundStyle(P.text).lineSpacing(9)
                            .fixedSize(horizontal: false, vertical: true)

                        sectionLabel("Moments").padding(.top, 34).padding(.bottom, 10)
                        moment("07:30", "figure.run", "The Meadows loop", "5.2 km with Leo, 31 min")
                        moment("14:00", "building.2", "Northwind, Quayside", "The final · 1 h 40")
                        moment("19:45", "fork.knife", "Kiln", "Dinner with Mira · the noodles, again")

                        sectionLabel("From the chat").padding(.top, 26).padding(.bottom, 10)
                        HStack(spacing: 8) {
                            chip("Three stories for the final  ›")
                            chip("Dinner tonight  ›")
                        }
                        Text("Written at 04:00 on Wednesday").font(sans(11.5)).foregroundStyle(P.tertiary).padding(.top, 26)
                    }
                    .frame(width: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                }
            }
        }
    }

    func moment(_ time: String, _ symbol: String, _ title: String, _ meta: String) -> some View {
        HStack(spacing: 14) {
            Text(time).font(sans(12.5).monospacedDigit()).foregroundStyle(P.tertiary).frame(width: 42, alignment: .leading)
            DotMono(symbol: symbol, side: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(serif(15.5, .semibold)).foregroundStyle(P.text)
                Text(meta).font(sans(12)).foregroundStyle(P.tertiary)
            }
            Spacer()
        }
        .padding(.vertical, 5)
    }
}

// 4b · The year globe

struct GlobeStill: View {
    var body: some View {
        LifeWindow(selected: .places, hasList: false) {
            EmptyView()
        } detail: {
            VStack(spacing: 0) {
                ZStack {
                    ContentToolbar {
                        Text("Places").font(sans(15, .semibold)).foregroundStyle(P.text)
                    } trail: {
                        Glass { HStack(spacing: 6) { sym("magnifyingglass", 12); Text("Find a place").font(sans(12.5)).foregroundStyle(P.tertiary) } }
                    }
                    HStack(spacing: 2) {
                        ForEach(["Day", "Week", "Month", "Year"], id: \.self) { t in
                            Text(t).font(sans(12.5, .medium)).foregroundStyle(t == "Year" ? P.text : P.secondary)
                                .frame(width: 64, height: 24)
                                .background(Capsule().fill(t == "Year" ? (P.dark ? hex(0x30353B) : hex(0xE0D8CB)) : .clear))
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(P.glass))
                    .overlay(Capsule().stroke(P.rim, lineWidth: 1))
                }
                HStack(alignment: .center, spacing: 40) {
                    Globe().frame(width: 600, height: 600)
                    yearColumn.frame(width: 360)
                }
                .frame(maxHeight: .infinity)
                .padding(.bottom, 20)
            }
        }
    }

    var yearColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("2026").font(serif(40, .semibold)).foregroundStyle(P.text)
            Text("Your year so far").font(sans(13)).foregroundStyle(P.tertiary).padding(.top, 2)
            KumoSays(text: "Mostly Edinburgh, and three times away. Japan was the long one; Florence is next, in seventeen days.", size: 17)
                .padding(.top, 18)

            sectionLabel("Away").padding(.top, 28).padding(.bottom, 10)
            trip("Japan", "2–14 May  ·  12 days  ·  with Mira", solid: true)
            trip("Florence", "11–14 Dec  ·  in 17 days  ·  with Mira", solid: false)
            trip("Lisbon", "March  ·  planned  ·  Leo, and Omar's a maybe", solid: false, faint: true)

            sectionLabel("Where the days went").padding(.top, 26).padding(.bottom, 10)
            bar("Edinburgh", "316 days", 1.0)
            bar("Japan", "12", 0.12)
            bar("Glasgow", "6", 0.07)
            bar("London", "4", 0.05)
        }
    }

    func trip(_ name: String, _ meta: String, solid: Bool, faint: Bool = false) -> some View {
        HStack(spacing: 12) {
            DotMono(symbol: "airplane", side: 32).opacity(faint ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(serif(16, .semibold)).foregroundStyle(P.text.opacity(faint ? 0.75 : 1))
                Text(meta).font(sans(12)).foregroundStyle(P.tertiary)
            }
            Spacer()
            sym("chevron.right", 10, P.tertiary)
        }
        .padding(.vertical, 5)
    }

    func bar(_ name: String, _ v: String, _ share: Double) -> some View {
        HStack(spacing: 10) {
            Text(name).font(sans(13)).foregroundStyle(P.text).frame(width: 84, alignment: .leading)
            HStack(spacing: 2.5) {
                ForEach(0..<max(1, Int(share * 26)), id: \.self) { _ in Circle().fill(P.bone.opacity(0.85)).frame(width: 4, height: 4) }
            }
            Spacer()
            Text(v).font(sans(12.5).monospacedDigit()).foregroundStyle(P.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// A halftone globe: land in bone dots, sea in faint ones, the year's flights as dotted arcs.
struct Globe: View {
    let lat0 = 44.0 * .pi / 180
    let lon0 = 58.0 * .pi / 180

    var body: some View {
        Canvas { c, area in
            let R = min(area.width, area.height) / 2 - 6
            let cx = area.width / 2, cy = area.height / 2
            c.fill(Path(ellipseIn: CGRect(x: cx - R - 30, y: cy - R - 30, width: 2 * R + 60, height: 2 * R + 60)),
                   with: .radialGradient(Gradient(colors: [P.bone.opacity(0.07), .clear]), center: CGPoint(x: cx, y: cy), startRadius: R * 0.8, endRadius: R + 30))
            let step: CGFloat = 7.2
            var land = Path(), sea = Path(), home = Path()
            var y = cy - R
            while y <= cy + R {
                var x = cx - R
                while x <= cx + R {
                    let px = Double((x - cx) / R), py = Double(-(y - cy) / R)
                    let rho2 = px * px + py * py
                    if rho2 < 1 {
                        let z = (1 - rho2).squareRoot()
                        let lat = asin(z * sin(lat0) + py * cos(lat0))
                        var lon = lon0 + atan2(px, z * cos(lat0) - py * sin(lat0))
                        if lon > .pi { lon -= 2 * .pi }
                        let edge = CGFloat(0.35 + 0.65 * z)
                        let latD = lat * 180 / .pi, lonD = lon * 180 / .pi
                        if isLand(lonD, latD) {
                            let r = step * 0.34 * edge
                            let near = hypot(lonD + 3.2, (latD - 56) * 1.6) < 2.6
                            let rect = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
                            if near { home.addEllipse(in: rect) } else { land.addEllipse(in: rect) }
                        } else {
                            let r = step * 0.13 * edge
                            sea.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                        }
                    }
                    x += step
                }
                y += step
            }
            c.fill(sea, with: .color(P.bone.opacity(0.24)))
            c.stroke(Path(ellipseIn: CGRect(x: cx - R, y: cy - R, width: 2 * R, height: 2 * R)), with: .color(P.bone.opacity(0.14)), lineWidth: 1)
            c.fill(land, with: .color(P.bone.opacity(0.7)))
            c.fill(home, with: .color(P.amber))

            let edinburgh = (-3.19, 55.95), tokyo = (139.69, 35.69), florence = (11.25, 43.77), lisbon = (-9.14, 38.72)
            arc(c, R, cx, cy, edinburgh, tokyo, gap: 0.006, color: P.bone, size: 1.6, lift: 0.16)
            arc(c, R, cx, cy, edinburgh, florence, gap: 0.04, color: P.bone.opacity(0.9), size: 1.4, lift: 0.05)
            arc(c, R, cx, cy, edinburgh, lisbon, gap: 0.06, color: P.bone.opacity(0.5), size: 1.3, lift: 0.04)
            for (place, name, warm) in [(edinburgh, "Edinburgh", true), (tokyo, "Japan", true), (florence, "Florence", false), (lisbon, "Lisbon", false)] {
                guard let p = project(place.0, place.1, R, cx, cy, 1) else { continue }
                if warm {
                    c.fill(Path(ellipseIn: CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)),
                           with: .radialGradient(Gradient(colors: [P.amber.opacity(0.55), .clear]), center: p, startRadius: 0, endRadius: 22))
                }
                c.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(warm ? P.amber : P.bone))
                let label = c.resolve(Text(name).font(sans(12, .semibold)).foregroundStyle(P.text))
                let size = label.measure(in: CGSize(width: 200, height: 40))
                let at = CGPoint(x: p.x + (name == "Lisbon" ? -size.width - 12 : 10), y: p.y + (name == "Florence" ? 4 : -size.height - 2))
                let box = CGRect(x: at.x - 6, y: at.y - 2, width: size.width + 12, height: size.height + 4)
                c.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(P.bg.opacity(0.75)))
                c.draw(label, at: at, anchor: .topLeading)
            }
        }
    }

    func vec(_ lon: Double, _ lat: Double) -> (Double, Double, Double) {
        let la = lat * .pi / 180, lo = lon * .pi / 180
        return (cos(la) * cos(lo), cos(la) * sin(lo), sin(la))
    }

    func project(_ lon: Double, _ lat: Double, _ R: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ k: Double) -> CGPoint? {
        let la = lat * .pi / 180, lo = lon * .pi / 180
        let cosc = sin(lat0) * sin(la) + cos(lat0) * cos(la) * cos(lo - lon0)
        guard cosc > -0.05 else { return nil }
        let x = cos(la) * sin(lo - lon0) * k
        let y = (cos(lat0) * sin(la) - sin(lat0) * cos(la) * cos(lo - lon0)) * k
        return CGPoint(x: cx + R * CGFloat(x), y: cy - R * CGFloat(y))
    }

    func arc(_ c: GraphicsContext, _ R: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ a: (Double, Double), _ b: (Double, Double), gap: Double, color: Color, size: CGFloat, lift: Double) {
        let va = vec(a.0, a.1), vb = vec(b.0, b.1)
        let dot = va.0 * vb.0 + va.1 * vb.1 + va.2 * vb.2
        let omega = acos(max(-1, min(1, dot)))
        var p = Path()
        var t = 0.0
        while t <= 1 {
            let s1 = sin((1 - t) * omega) / sin(omega), s2 = sin(t * omega) / sin(omega)
            let v = (s1 * va.0 + s2 * vb.0, s1 * va.1 + s2 * vb.1, s1 * va.2 + s2 * vb.2)
            let lat = asin(v.2) * 180 / .pi, lon = atan2(v.1, v.0) * 180 / .pi
            let k = 1 + lift * sin(.pi * t)
            if let pt = project(lon, lat, R, cx, cy, k) {
                p.addEllipse(in: CGRect(x: pt.x - size, y: pt.y - size, width: 2 * size, height: 2 * size))
            }
            t += gap
        }
        c.fill(p, with: .color(color))
    }

    func isLand(_ lon: Double, _ lat: Double) -> Bool {
        for poly in World.water where inside(poly, lon, lat) { return false }
        for poly in World.land where inside(poly, lon, lat) { return true }
        return false
    }

    func inside(_ poly: [(Double, Double)], _ x: Double, _ y: Double) -> Bool {
        var hit = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let (xi, yi) = poly[i], (xj, yj) = poly[j]
            if (yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi { hit.toggle() }
            j = i
        }
        return hit
    }
}

// 4c · A person's page

struct PersonStill: View {
    struct Person { let name: String; let sub: String; let letter: String }
    let groups: [(String, [Person])] = [
        ("Close", [Person(name: "Mira", sub: "Birthday · Tue 8 Dec", letter: "M"), Person(name: "Leo", sub: "Run tomorrow", letter: "L"), Person(name: "Mum", sub: "Here 19 Dec", letter: "M")]),
        ("Friends", [Person(name: "Omar", sub: "Five-a-side · Tuesdays", letter: "O"), Person(name: "Tilly", sub: "Back on the 3rd", letter: "T"), Person(name: "Jonah", sub: "Not since September", letter: "J")]),
        ("Work", [Person(name: "Sam at Halcyon", sub: "Wrote today", letter: "S"), Person(name: "Clara Voss", sub: "Northwind", letter: "C")]),
    ]

    var body: some View {
        LifeWindow(selected: .people) {
            VStack(alignment: .leading, spacing: 0) {
                ListHeader(title: "People", sub: "48 from your contacts, in your circles")
                ForEach(groups.indices, id: \.self) { g in
                    sectionLabel(groups[g].0).padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 4)
                    ForEach(groups[g].1.indices, id: \.self) { i in
                        let p = groups[g].1[i]
                        HStack(spacing: 11) {
                            DotMono(letter: p.letter, side: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).font(serif(15, .semibold)).foregroundStyle(P.text)
                                Text(p.sub).font(sans(12)).foregroundStyle(P.tertiary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(rowFill(p.name == "Omar"))
                        .padding(.horizontal, 8)
                    }
                }
            }
        } detail: {
            VStack(spacing: 0) {
                ContentToolbar {
                    EmptyView()
                } trail: {
                    Glass { HStack(spacing: 6) { sym("person.crop.square", 12); Text("Contact card").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                    Glass { sym("ellipsis", 13) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 22) {
                        DotMono(letter: "O", side: 92)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Omar").font(serif(38, .semibold)).foregroundStyle(P.text)
                            Text("A friend  ·  five-a-side").font(sans(14)).foregroundStyle(P.secondary)
                            HStack(spacing: 8) {
                                Glass { HStack(spacing: 6) { sym("message", 12); Text("Message").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                                Glass { HStack(spacing: 6) { sym("video", 12); Text("FaceTime").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                                Glass { HStack(spacing: 6) { sym("envelope", 12); Text("Email").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                            }
                            .padding(.top, 8)
                        }
                    }

                    HStack(spacing: 14) {
                        Kumo(size: 26, glow: 1, gaze: CGPoint(x: 1.5, y: 1.5), eyeColor: P.surface)
                        Text("Thursday's free after 18:30, and Orrin's has the fig thing back. Shall I ask him?")
                            .font(serif(16.5)).foregroundStyle(P.text)
                        Spacer()
                        chip("Ask Omar", filled: true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(P.surface))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(P.line, lineWidth: 1))
                    .padding(.top, 26)

                    HStack(alignment: .top, spacing: 36) {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionLabel("What I know").padding(.bottom, 10)
                            ForEach(["Plays five-a-side in Dalry on Tuesdays.", "Vegetarian. Always orders the fig thing.", "Wants to come to Lisbon if work lets him.", "Became an uncle in October."], id: \.self) { t in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Circle().fill(P.bone).frame(width: 4, height: 4).offset(y: -3)
                                    Text(t).font(serif(16)).foregroundStyle(P.text)
                                }
                                .padding(.vertical, 4)
                            }
                            Text("His page  ›").font(sans(13)).foregroundStyle(P.secondary).padding(.top, 6)

                            sectionLabel("Together lately").padding(.top, 28).padding(.bottom, 10)
                            together("Sat 21 Nov", "Five-a-side, then chips in the rain.")
                            together("Thu 19 Nov", "Orrin's. The best fig thing all month.")
                            together("Sat 7 Nov", "Orrin's with Leo; you stayed till close.")
                            Text("9 days together since August").font(sans(12)).foregroundStyle(P.tertiary).padding(.top, 8)
                        }
                        .frame(width: 400, alignment: .leading)

                        VStack(alignment: .leading, spacing: 0) {
                            sectionLabel("Places you share").padding(.bottom, 10)
                            SharedMap().frame(height: 220)
                            sectionLabel("Coming up").padding(.top, 26).padding(.bottom, 10)
                            HStack(spacing: 8) {
                                chip("Lisbon, a maybe · 6 Mar")
                                chip("Five-a-side · Tue")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 30)
                }
                .padding(.horizontal, 56).padding(.top, 18)
                Spacer()
            }
        }
    }

    func together(_ date: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(date).font(sans(12.5).monospacedDigit()).foregroundStyle(P.tertiary).frame(width: 78, alignment: .leading)
            Text(text).font(serif(15.5)).foregroundStyle(P.text)
        }
        .padding(.vertical, 4)
    }
}

/// No map tiles: a dotted sketch of the town with the places you share glowing warm.
struct SharedMap: View {
    var body: some View {
        Canvas { c, a in
            var grid = Path()
            var y: CGFloat = 6
            while y < a.height {
                var x: CGFloat = 6
                while x < a.width {
                    grid.addEllipse(in: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4))
                    x += 9
                }
                y += 9
            }
            c.fill(grid, with: .color(P.bone.opacity(0.12)))
            var streets = Path()
            streets.move(to: CGPoint(x: 0, y: a.height * 0.7))
            streets.addCurve(to: CGPoint(x: a.width, y: a.height * 0.35), control1: CGPoint(x: a.width * 0.3, y: a.height * 0.5), control2: CGPoint(x: a.width * 0.6, y: a.height * 0.6))
            streets.move(to: CGPoint(x: a.width * 0.35, y: 0))
            streets.addCurve(to: CGPoint(x: a.width * 0.5, y: a.height), control1: CGPoint(x: a.width * 0.45, y: a.height * 0.4), control2: CGPoint(x: a.width * 0.3, y: a.height * 0.6))
            c.stroke(streets, with: .color(P.bone.opacity(0.35)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 4]))
            for (pt, name) in [(CGPoint(x: a.width * 0.62, y: a.height * 0.42), "Orrin's · 6 visits"), (CGPoint(x: a.width * 0.28, y: a.height * 0.72), "Five-a-side · Dalry")] {
                c.fill(Path(ellipseIn: CGRect(x: pt.x - 40, y: pt.y - 40, width: 80, height: 80)),
                       with: .radialGradient(Gradient(colors: [P.amber.opacity(0.55), .clear]), center: pt, startRadius: 0, endRadius: 40))
                c.fill(Path(ellipseIn: CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)), with: .color(P.amber))
                let label = c.resolve(Text(name).font(sans(11.5, .semibold)).foregroundStyle(P.text))
                let s = label.measure(in: CGSize(width: 200, height: 30))
                let box = CGRect(x: pt.x - s.width / 2 - 7, y: pt.y + 9, width: s.width + 14, height: s.height + 5)
                c.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(P.bg.opacity(0.85)))
                c.draw(label, at: CGPoint(x: pt.x, y: pt.y + 11.5), anchor: .top)
            }
            let ed = c.resolve(Text("Edinburgh").font(sans(10.5, .medium)).foregroundStyle(P.tertiary))
            c.draw(ed, at: CGPoint(x: 12, y: 10), anchor: .topLeading)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(P.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(P.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// 4d · A made page

struct MadeStill: View {
    struct Item { let kind: ThumbKind; let title: String; let meta: String }
    let items: [Item] = [
        Item(kind: .rooms, title: "Your guide to the gallery", meta: "Guide · today"),
        Item(kind: .stories, title: "Three stories for the final", meta: "Page · today"),
        Item(kind: .route, title: "Lisbon for three", meta: "Guide · 26 Nov"),
        Item(kind: .compare, title: "Running shoes, side by side", meta: "Comparison · 22 Nov"),
        Item(kind: .menu, title: "Dinner for Mira's parents", meta: "Menu · 18 Nov"),
        Item(kind: .classes, title: "Ceramics classes", meta: "Comparison · 16 Nov"),
    ]

    var body: some View {
        LifeWindow(selected: .made) {
            VStack(alignment: .leading, spacing: 2) {
                ListHeader(title: "Made for you", sub: "Guides, comparisons, menus · 6 so far")
                ForEach(items.indices, id: \.self) { i in
                    HStack(spacing: 12) {
                        Thumb(kind: items[i].kind).frame(width: 66, height: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(items[i].title).font(serif(14.5, .semibold)).foregroundStyle(P.text).lineLimit(2)
                            Text(items[i].meta).font(sans(11.5)).foregroundStyle(P.tertiary)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .background(rowFill(i == 0))
                    .padding(.horizontal, 8)
                }
            }
        } detail: {
            VStack(spacing: 0) {
                ContentToolbar {
                    EmptyView()
                } trail: {
                    Glass { HStack(spacing: 6) { sym("bubble.left", 12); Text("Gallery guide").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                    Glass { sym("square.and.arrow.up", 12) }
                }
                ScrolledToEnd(fade: 90, top: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        GalleryPlan().frame(height: 210)
                        Text("GUIDE  ·  FLORENCE  ·  SATURDAY MORNING").font(sans(11, .semibold)).kerning(0.6).foregroundStyle(P.tertiary).padding(.top, 26)
                        Text("Your guide to the gallery").font(serif(34, .semibold)).foregroundStyle(P.text).padding(.top, 6)
                        Text("3 rooms  ·  3 things to spot  ·  about 90 minutes").font(sans(13)).foregroundStyle(P.secondary).padding(.top, 4)
                        Text("Go at opening and start on the left: you'll reach the big room before the tour groups do. Mira gets the bench by the window.")
                            .font(serif(18)).foregroundStyle(P.text).lineSpacing(8).padding(.top, 20)
                            .fixedSize(horizontal: false, vertical: true)
                        room(1, "The early panels", "Gold that still stands up off the wood. Walk slowly; it changes as you move.", "a very small dog in the corner of the third panel.")
                        room(2, "The big room", "Sit for ten minutes before you look at anything properly. It's worth it.", "the painter's own face, half hidden in the crowd on the right.")
                        room(3, "The late portraits", "Quick in, quick out, then the café on the terrace.", "the green sleeve Mira will say looks like Tilly's coat.")
                    }
                    .frame(width: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                }
            }
        }
    }

    func room(_ n: Int, _ title: String, _ text: String, _ spot: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(sans(12, .bold)).foregroundStyle(P.bg).frame(width: 22, height: 22).background(Circle().fill(n == 2 ? P.amber : P.bone))
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(serif(19, .semibold)).foregroundStyle(P.text)
                Text(text).font(serif(16)).foregroundStyle(P.text).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    sym("eye", 11, P.bone)
                    Text("Spot: " + spot).font(sans(13)).foregroundStyle(P.secondary)
                }
                .padding(.top, 2)
            }
        }
        .padding(.top, 24)
    }
}

/// The gallery's three rooms in dots, with the walking route through them.
struct GalleryPlan: View {
    var body: some View {
        Canvas { c, a in
            let rooms = [CGRect(x: a.width * 0.06, y: a.height * 0.18, width: a.width * 0.26, height: a.height * 0.64),
                         CGRect(x: a.width * 0.37, y: a.height * 0.12, width: a.width * 0.28, height: a.height * 0.76),
                         CGRect(x: a.width * 0.70, y: a.height * 0.18, width: a.width * 0.24, height: a.height * 0.64)]
            for r in rooms {
                c.stroke(Path(roundedRect: r, cornerRadius: 8), with: .color(P.bone.opacity(0.5)),
                         style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.5, 5]))
            }
            var route = Path()
            route.move(to: CGPoint(x: a.width * 0.02, y: a.height * 0.7))
            route.addCurve(to: CGPoint(x: a.width * 0.51, y: a.height * 0.5), control1: CGPoint(x: a.width * 0.2, y: a.height * 0.95), control2: CGPoint(x: a.width * 0.3, y: a.height * 0.3))
            route.addCurve(to: CGPoint(x: a.width * 0.97, y: a.height * 0.4), control1: CGPoint(x: a.width * 0.7, y: a.height * 0.7), control2: CGPoint(x: a.width * 0.8, y: a.height * 0.2))
            c.stroke(route, with: .color(P.bone.opacity(0.8)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [0.5, 6]))
            let knots = [CGPoint(x: a.width * 0.16, y: a.height * 0.66), CGPoint(x: a.width * 0.51, y: a.height * 0.5), CGPoint(x: a.width * 0.6, y: a.height * 0.62), CGPoint(x: a.width * 0.83, y: a.height * 0.38)]
            for (i, k) in knots.enumerated() {
                c.fill(Path(ellipseIn: CGRect(x: k.x - 7, y: k.y - 7, width: 14, height: 14)), with: .color(i == 1 ? P.amber : P.bone))
            }
            let bench = c.resolve(Text("the bench").font(sans(11)).foregroundStyle(P.tertiary))
            c.draw(bench, at: CGPoint(x: a.width * 0.51, y: a.height * 0.5 - 14), anchor: .bottom)
        }
        .background(RoundedRectangle(cornerRadius: 18).fill(P.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(P.line, lineWidth: 1))
    }
}
