import AriKit
import SwiftUI

// MARK: - Going on

/// Going on: matters, projects and goals as threads beside time, the dotted line being today. A
/// small Kumo sits on a thread it's on right now: what In motion used to show. A tap opens the
/// thing itself.
struct GoingOnView: View {
    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?
    @Environment(Motions.self) private var motions: Motions?
    @Environment(LifeFinder.self) private var finder
    @Environment(\.motionOpener) private var opener

    var body: some View {
        let threads = summaries?.goingOn ?? []
        let axis = Axis(today: finder.today)
        LifeScroll(spacing: 16, refresh: { await refresh() }) {
            LifeTitle(title: "Going on", subtitle: "Matters, projects, goals · the line is today")
                .padding(.top, 4)
            if threads.isEmpty {
                quiet
            } else {
                MonthAxis(axis: axis)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(GoingOnThread.Group.known, id: \.self) { group in
                        let rows = threads.filter { $0.group.shown == group }
                        if !rows.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                SectionHead(text: group.title)
                                ForEach(rows) { thread in row(thread, axis) }
                            }
                        }
                    }
                }
                .overlay { NowLine(axis: axis) }
            }
            if let done = motions?.done, !done.isEmpty {
                NavigationLink(value: LifeRoute.history) {
                    HStack(spacing: 4) {
                        Text("Ended · \(done.count)")
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                    .font(.footnote)
                    .foregroundStyle(.ariTertiary)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .task { await refresh() }
    }

    private func refresh() async {
        async let ended: Void = motions?.refresh() ?? ()
        await summaries?.refreshGoingOn()
        await ended
    }

    @ViewBuilder
    private func row(_ thread: GoingOnThread, _ axis: Axis) -> some View {
        if let id = thread.motion {
            Button {
                opener.open?(id, "going \(id.rawValue)")
            } label: {
                GoingRow(thread: thread, axis: axis)
            }
            .buttonStyle(.plain)
        } else if let address = thread.page {
            NavigationLink(value: LifeRoute.page(address)) { GoingRow(thread: thread, axis: axis) }
                .buttonStyle(.plain)
        } else {
            GoingRow(thread: thread, axis: axis)
        }
    }

    @ViewBuilder
    private var quiet: some View {
        if case .failed(let error) = summaries?.goingOnLoad {
            LifeQuiet(text: "Couldn't load what's going on: \(error.plainWords)")
        } else if summaries?.goingOnLoad == .loading {
            ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
        } else {
            LifeQuiet(
                text:
                    "Nothing going on yet. When \(LeadName.current) keeps something going with you, like a trip, a role or a training block, it's here, beside time."
            )
        }
    }
}

/// Four months across the page: the one before this, this one and the two after.
struct Axis {
    let from: String
    let to: String
    let today: String

    init(today: String) {
        self.today = today
        let month = LifeCalendar.range(.month, around: today).from
        let before = LifeCalendar.range(.month, around: LifeCalendar.adding(-1, to: month)).from
        from = before
        var end = month
        for _ in 0..<3 {
            end = LifeCalendar.adding(32, to: LifeCalendar.range(.month, around: end).from)
        }
        to = LifeCalendar.range(.month, around: end).from
    }

    var span: Double { Double(max(LifeCalendar.distance(from: from, to: to), 1)) }

    func x(_ day: String, _ width: CGFloat) -> CGFloat {
        CGFloat(Double(LifeCalendar.distance(from: from, to: day)) / span) * width
    }

    var months: [String] {
        (0..<4).map { i in
            var day = from
            for _ in 0..<i {
                day = LifeCalendar.range(.month, around: LifeCalendar.adding(32, to: day)).from
            }
            return day
        }
    }
}

private struct MonthAxis: View {
    let axis: Axis

    var body: some View {
        GeometryReader { geometry in
            ForEach(axis.months, id: \.self) { month in
                Text(LifeCalendar.format(month, "MMM"))
                    .font(.caption2)
                    .foregroundStyle(.ariTertiary)
                    .position(x: axis.x(month, geometry.size.width) + 14, y: 6)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

private struct NowLine: View {
    let axis: Axis

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                let x = axis.x(axis.today, geometry.size.width)
                var y: CGFloat = 0
                while y < geometry.size.height {
                    path.addEllipse(in: CGRect(x: x - 0.7, y: y, width: 1.4, height: 1.4))
                    y += 5
                }
            }
            .fill(Color.ariSecondary.opacity(0.45))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct GoingRow: View {
    let thread: GoingOnThread
    let axis: Axis

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                DotGlyph(symbol: symbol, side: 26)
                Text(thread.title).font(.ariName).foregroundStyle(.ariText).lineLimit(1)
                Spacer()
                if let status = thread.status {
                    Text(status).font(.caption).lineLimit(1).foregroundStyle(
                        thread.working ? Color.ariText : .ariTertiary)
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    GoThread(thread: thread, axis: axis)
                    if thread.working {
                        KumoFace(mood: .focused, size: 22, still: true)
                            .position(
                                x: axis.x(axis.today, geometry.size.width) + 16,
                                y: geometry.size.height / 2)
                    }
                }
            }
            .frame(height: 14)
            if let line = thread.line {
                Text(line)
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(.ariSecondary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        if let kind = thread.kind { return MotionSymbol.name(for: kind) }
        return thread.group.shown == .goals ? "flag.fill" : "hammer.fill"
    }
}

private struct GoThread: View {
    let thread: GoingOnThread
    let axis: Axis

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2
            let start = max(0, axis.x(thread.began, size.width))
            let now = axis.x(axis.today, size.width)
            let end = thread.ends.map { min(size.width, axis.x($0, size.width)) } ?? size.width
            context.fill(
                Rings.dotted(from: start, to: now, y: y, every: 4, radius: 1),
                with: .color(.ariSecondary.opacity(0.7)))
            context.fill(
                Rings.dotted(from: now + 7, to: end, y: y, every: 7, radius: 0.8),
                with: .color(.ariTertiary.opacity(0.55)))
            for mark in thread.marks {
                let knot = LifeCalendar.day(mark.at.date)
                let p = axis.x(knot, size.width)
                guard p >= 0 else { continue }
                let lit = knot == axis.today && thread.working
                let r: CGFloat = lit ? 4 : 2.6
                context.fill(
                    Path(ellipseIn: CGRect(x: p - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(lit ? .ariText : .ariSecondary))
            }
            // Steps still to come, hollow, between today and the end; done ones are its marks.
            let ahead = thread.steps.filter { !$0.isDone }
            for index in ahead.indices {
                let p = now + (end - now) * CGFloat(index + 1) / CGFloat(ahead.count + 1)
                context.stroke(
                    Path(ellipseIn: CGRect(x: p - 3.2, y: y - 3.2, width: 6.4, height: 6.4)),
                    with: .color(.ariTertiary), lineWidth: 1.1)
            }
            if let ends = thread.ends, axis.x(ends, size.width) < size.width - 30 {
                // An end within the months shown: a ring where it falls.
                Rings.now(at: CGPoint(x: end, y: y), radius: 4.5, in: &context, color: .ariBone)
            } else if let ends = thread.ends {
                let label = context.resolve(
                    Text(LifeCalendar.format(ends, "d MMM")).font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.ariSecondary))
                let width = label.measure(in: size).width
                context.fill(
                    Path(
                        roundedRect: CGRect(
                            x: size.width - width - 22, y: y - 8, width: width + 22, height: 16),
                        cornerRadius: 8), with: .color(.ariBackground))
                context.draw(label, at: CGPoint(x: size.width - 14 - width / 2, y: y))
                Rings.now(
                    at: CGPoint(x: size.width - 4.5, y: y), radius: 4.5, in: &context,
                    color: .ariBone)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Made

/// Made for you: the guides, comparisons, menus and how-tos Kumo made, newest first, each with its
/// cover, then the documents it showed you.
struct MadeView: View {
    let open: (MadeID) -> Void

    @Environment(MadePages.self) private var made: MadePages?
    @Environment(LifeFinder.self) private var finder
    @State private var document: ShownFile?

    var body: some View {
        let all = made?.all ?? []
        let cutoff = LifeCalendar.adding(-30, to: finder.today)
        let lately = all.filter { LifeCalendar.day($0.changedAt.date) >= cutoff }
        let kept = all.filter { LifeCalendar.day($0.changedAt.date) < cutoff }
        LifeScroll(spacing: 18, refresh: { await made?.refresh() }) {
            LifeTitle(
                title: "Made for you",
                subtitle: all.isEmpty ? nil : "Guides, comparisons, menus · \(all.count) so far"
            )
            .padding(.top, 4)
            if !lately.isEmpty {
                SectionHead(text: "Lately")
                MadeGrid(pages: lately, open: open)
            }
            if !kept.isEmpty {
                SectionHead(text: "Kept")
                MadeGrid(pages: kept, open: open)
            }
            if let documents = made?.documents, !documents.isEmpty {
                SectionHead(text: "Documents")
                VStack(spacing: 0) {
                    ForEach(documents) { file in
                        Button {
                            document = file
                        } label: {
                            DocumentShelfRow(file: file)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
            }
            if all.isEmpty, made?.documents.isEmpty ?? true {
                if case .failed(let error) = made?.load {
                    LifeQuiet(text: "Couldn't reach your server: \(error.plainWords)")
                } else {
                    LifeQuiet(
                        text:
                            "Nothing yet. When \(LeadName.current) makes you a page, such as a guide for a visit, it's kept here."
                    )
                }
            }
        }
        .task { await made?.refresh() }
        .sheet(item: $document) { file in
            DocumentViewer(file: file, version: file.latest)
                .presentationDetents([.large])
                .preferredColorScheme(.dark)
                .tint(.ariText)
        }
    }
}

private struct MadeGrid: View {
    let pages: [Made]
    let open: (MadeID) -> Void

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            alignment: .leading, spacing: 16
        ) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                Button {
                    open(page.id)
                } label: {
                    MadeTile(page: page, accent: index)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct MadeTile: View {
    let page: Made
    let accent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Color.ariSurface
                if let cover = page.cover {
                    FoundPhoto(photo: cover, longest: 400, creditOnTap: false)
                } else {
                    KindCover(kind: MadeKind(page), accent: accent)
                }
            }
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(page.title)
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .foregroundStyle(.ariText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let kind = MadeKind(page).title
        let when =
            page.forDay.map { LifeCalendar.format($0, "EEE d MMM") }
            ?? LifeCalendar.format(page.changedAt.date, "d MMM")
        return "\(kind) · \(when)"
    }
}

/// What sort of page it is, read from its words until pages say: it picks the cover drawn for it.
enum MadeKind {
    case guide, comparison, menu, steps

    init(_ page: Made) {
        let words = (page.title + " " + page.summary).lowercased()
        if ["side by side", " vs ", "compar", "which "].contains(where: words.contains) {
            self = .comparison
        } else if ["menu", "dinner", "recipe", "lunch"].contains(where: words.contains) {
            self = .menu
        } else if ["how to", "how-to", "steps", "fix", "bleed"].contains(where: words.contains) {
            self = .steps
        } else {
            self = .guide
        }
    }

    var title: String {
        switch self {
        case .guide: "Guide"
        case .comparison: "Comparison"
        case .menu: "Menu"
        case .steps: "How-to"
        }
    }
}

/// A cover drawn in dots for a kind of page: a route for a guide, cards side by side for a
/// comparison, a menu card, a list of steps.
private struct KindCover: View {
    let kind: MadeKind
    let accent: Int

    var body: some View {
        switch kind {
        case .menu:
            VStack(spacing: 5) {
                DotRule(count: 3)
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(Color.ariSecondary.opacity(0.5)).frame(
                        width: [70, 90, 50][i], height: 3)
                }
                DotRule(count: 3)
            }
        default:
            Canvas { context, size in
                switch kind {
                case .comparison: Self.comparison(&context, size, lit: accent % 3)
                case .steps: Self.steps(&context, size)
                default: Self.route(&context, size, loop: accent % 2 == 1)
                }
            }
        }
    }

    private static func route(_ context: inout GraphicsContext, _ size: CGSize, loop: Bool) {
        var points: [CGPoint] = []
        for i in 0...40 {
            let t = CGFloat(i) / 40
            if loop {
                let a = t * 2 * .pi * 0.92 - .pi / 2
                let shrink = 1 - 0.25 * t
                points.append(
                    CGPoint(
                        x: size.width * 0.5 + cos(a) * size.width * 0.3 * shrink,
                        y: size.height * 0.52 + sin(a) * size.height * 0.32 * shrink))
            } else {
                points.append(
                    CGPoint(
                        x: size.width * (0.12 + 0.76 * t),
                        y: size.height * (0.72 - 0.44 * t + sin(t * .pi * 2.2) * 0.22)))
            }
        }
        var dots = Path()
        for (a, b) in zip(points, points.dropFirst()) {
            let length = hypot(b.x - a.x, b.y - a.y)
            var at: CGFloat = 0
            while at < length {
                let p = CGPoint(
                    x: a.x + (b.x - a.x) * at / length, y: a.y + (b.y - a.y) * at / length)
                dots.addEllipse(in: CGRect(x: p.x - 1.2, y: p.y - 1.2, width: 2.4, height: 2.4))
                at += 4.2
            }
        }
        context.fill(dots, with: .color(.ariSecondary.opacity(0.8)))
        for (i, k) in [0, 18, 40].enumerated() {
            let p = points[k]
            let r: CGFloat = i == 1 ? 5 : 3.6
            context.fill(
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                with: .color(i == 1 ? lampColor : .ariBone))
        }
    }

    private static func comparison(_ context: inout GraphicsContext, _ size: CGSize, lit: Int) {
        let w = size.width / 4
        for c in 0..<3 {
            let rect = CGRect(
                x: w * 0.5 + CGFloat(c) * w * 1.08, y: size.height * 0.18, width: w * 0.86,
                height: size.height * 0.64)
            let isLit = c == lit
            context.stroke(
                Path(roundedRect: rect, cornerRadius: 8), with: .color(isLit ? .ariBone : .ariLine),
                lineWidth: isLit ? 1.4 : 1)
            var dots = Path()
            for row in 0..<4 {
                let filled = isLit ? 5 : 3 + (row + c) % 2
                for k in 0..<5 {
                    let p = CGPoint(
                        x: rect.minX + 9 + CGFloat(k) * (rect.width - 18) / 4,
                        y: rect.minY + 14 + CGFloat(row) * (rect.height - 28) / 3)
                    let r: CGFloat = k < filled ? 1.7 : 1
                    dots.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }
            }
            context.fill(dots, with: .color(isLit ? .ariBone : .ariTertiary.opacity(0.7)))
        }
    }

    private static func steps(_ context: inout GraphicsContext, _ size: CGSize) {
        for i in 0..<6 {
            let y = size.height * 0.2 + CGFloat(i) * size.height * 0.12
            let x = size.width * 0.28
            let dot = CGRect(x: x - 3.5, y: y - 3.5, width: 7, height: 7)
            if i < 2 {
                context.fill(Path(ellipseIn: dot), with: .color(.ariBone))
            } else {
                context.stroke(Path(ellipseIn: dot), with: .color(.ariTertiary), lineWidth: 1)
            }
            let end = x + 12 + size.width * (0.3 + 0.12 * CGFloat((i * 7) % 3))
            context.fill(
                Rings.dotted(from: x + 12, to: end, y: y, every: 4, radius: 1),
                with: .color(i < 2 ? .ariSecondary : .ariTertiary.opacity(0.6)))
        }
    }
}
