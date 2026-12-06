import AriKit
import SwiftUI

// MARK: - Going on

/// Going on: what's in motion, as In motion had it. The same six sections in the same order every
/// time, like rooms in a home, each loud inside: Kumo puts what matters most now first and
/// largest, what stopped mattering folds into "+ N quieter", and an empty section stays in its
/// place as one quiet line, so nothing moves. Then projects and goals Kumo keeps as pages, and
/// History, where ended things go. A tap opens the thing itself.
struct GoingOnView: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?
    @Environment(\.motionOpener) private var opener
    @State private var appeared = false
    @State private var problem: ItoProblem?

    var body: some View {
        let motions = Array(store.motions.values)
        let going = motions.filter { $0.status != .done }
        let done = motions.filter { $0.status == .done }
        LifeScroll(spacing: 18, refresh: { await refresh() }) {
            LifeTitle(title: "Going on", subtitle: "What's in motion, by kind")
                .padding(.top, 4)
            if !motions.isEmpty {
                let sections = InMotionReading.sections(going)
                VStack(alignment: .leading, spacing: 34) {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                        MotionSectionView(
                            section: section, details: sync.motionPages.details,
                            space: opener.namespace
                        )
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 14)
                        .animation(
                            .smooth(duration: 0.45).delay(0.05 * Double(index)), value: appeared)
                    }
                }
                .padding(.top, 6)
            } else {
                quiet
            }
            if !pages.isEmpty { kept }
            if !InMotionReading.history(done).isEmpty {
                HistoryLink(done: done).padding(.top, 4)
            }
        }
        .onAppear { appeared = true }
        .task { await refresh() }
        // The leads draw from what's in each thing, read as the section shows it.
        .task(id: going.map(\.id)) { await sync.motionPages.keepCurrent(going.map(\.id)) }
    }

    private func refresh() async {
        async let going: Void = summaries?.refreshGoingOn() ?? ()
        let store = store
        do throws(ItoProblem) {
            let read = try await sync.ito.listMotion()
            store.take(read)
            problem = nil
        } catch {
            problem = error
        }
        await going
    }

    /// Projects and goals Kumo keeps as pages rather than as things in motion.
    private var pages: [GoingOnThread] {
        (summaries?.goingOn ?? []).filter { $0.motion == nil && $0.page != nil }
    }

    private var kept: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Projects and goals").font(.ariHeading).foregroundStyle(.ariText)
                    .accessibilityAddTraits(.isHeader)
                AccentRule()
            }
            VStack(spacing: 0) {
                ForEach(pages) { thread in
                    if thread.id != pages.first?.id { Hairline().padding(.leading, 16) }
                    if let address = thread.page {
                        NavigationLink(value: LifeRoute.page(address)) { KeptRow(thread: thread) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
        }
        .padding(.top, 8)
    }

    /// What shows while there's nothing in motion to list.
    @ViewBuilder
    private var quiet: some View {
        if let problem, !store.hasRead(.motion) {
            VStack(alignment: .leading, spacing: 12) {
                LifeQuiet(text: "Couldn't load what's in motion: \(problem.title)")
                Button("Try again") { Task { await refresh() } }
                    .buttonStyle(.bordered)
                    .tint(.ariText)
            }
        } else if !store.hasRead(.motion) {
            ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
        } else {
            LifeQuiet(
                text:
                    "Nothing in motion yet. When \(LeadName.current) keeps something going with you, like a trip, a role or a training block, it lives here, and \(LeadName.current) keeps it current as you talk."
            )
        }
    }
}

/// A project or goal kept as a page: its glyph, its name and where it is.
private struct KeptRow: View {
    let thread: GoingOnThread

    var body: some View {
        HStack(spacing: 12) {
            DotGlyph(symbol: thread.group.shown == .goals ? "flag.fill" : "hammer.fill", side: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(thread.title).font(.headline).foregroundStyle(.ariText).lineLimit(1)
                if let line = thread.status ?? thread.line {
                    Text(line).font(.subheadline).foregroundStyle(.ariSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.ariTertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One section: its serif title over the accent's hairline, then the loudest thing big with the
/// rest as rows under it, and what's quieter one tap away. Type only: the pipelines, weeks and
/// rows are the pictures. Empty, it's one quiet line.
private struct MotionSectionView: View {
    let section: InMotionReading.Section
    let details: [String: MotionDetail]
    let space: Namespace.ID?

    var body: some View {
        if section.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(section.kind.name).font(.ariHeading).foregroundStyle(.ariTertiary)
                    Spacer(minLength: 8)
                    Text("nothing right now").font(.footnote).foregroundStyle(.ariTertiary)
                }
                AccentRule(quiet: true)
            }
            .opacity(0.8)
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: LifeRoute.motions(section.kind)) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(section.kind.name).font(.ariHeading).foregroundStyle(.ariText)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 8)
                            if let trailing {
                                Text(trailing).font(.footnote).foregroundStyle(.ariTertiary)
                            }
                            Image(systemName: "chevron.right").font(.caption)
                                .foregroundStyle(.ariTertiary)
                        }
                        AccentRule()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Everything in \(section.kind.name)")
                if section.lead != nil || !section.rows.isEmpty {
                    VStack(spacing: 0) {
                        if let lead = section.lead {
                            MotionLead(motion: lead, detail: details[lead.id], space: space)
                        }
                        ForEach(section.rows) { motion in
                            Hairline().padding(.leading, 16)
                            MotionRow(motion: motion, detail: details[motion.id], space: space)
                        }
                    }
                    .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
                }
                if !section.quieter.isEmpty {
                    NavigationLink(value: LifeRoute.motions(section.kind)) {
                        QuieterLink(text: quieterText)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// "3 going", "week 1 of 8", "1 coming".
    private var trailing: String? {
        let shown = (section.lead.map { [$0] } ?? []) + section.rows
        switch section.kind {
        case .body:
            if let lead = section.lead, case .body(let block)? = details[lead.id]?.content {
                return BodyReading.weekLine(of: block)?.lowercased()
            }
            return shown.isEmpty ? nil : "\(shown.count) going"
        case .trips:
            return shown.isEmpty ? nil : "\(shown.count) coming"
        default:
            return shown.isEmpty ? nil : "\(shown.count) going"
        }
    }

    /// "+ 4 quieter", or for one, what it is: "+ 1 quieter: Japan in spring".
    private var quieterText: String {
        let quiet = section.quieter
        if quiet.count == 1, let only = quiet.first { return "+ 1 quieter: \(only.title)" }
        return section.kind == .career
            ? "+ \(quiet.count) quieter leads" : "+ \(quiet.count) quieter"
    }
}

/// Everything in a section, loudest first, the quiet ones too: a kind's own page, such as the
/// career pipeline or the coach's view, with its leads drawn big.
struct MotionSectionPage: View {
    let section: MotionSection

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.motionOpener) private var opener

    var body: some View {
        let going = store.motions.values.filter { $0.status != .done }
        let found = InMotionReading.sections(Array(going)).first { $0.kind == section }
        let details = sync.motionPages.details
        let all = found?.all ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                LifeTitle(title: section.name, subtitle: subtitle(all))
                if all.isEmpty {
                    LifeQuiet(text: "Nothing in \(section.name.lowercased()) right now.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(all) { motion in
                            if motion.id != all.first?.id { Hairline().padding(.leading, 16) }
                            if motion.id == found?.lead?.id {
                                MotionLead(
                                    motion: motion, detail: details[motion.id],
                                    space: opener.namespace)
                            } else {
                                MotionRow(
                                    motion: motion, detail: details[motion.id],
                                    space: opener.namespace, source: "list")
                            }
                        }
                    }
                    .background(.ariSurface, in: .rect(cornerRadius: 20, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            if let read = try? await sync.ito.listMotion() { store.take(read) }
        }
    }

    private func subtitle(_ all: [Wire.Motion]) -> String? {
        guard !all.isEmpty else { return nil }
        let quiet = all.filter { $0.salience == .quiet }.count
        return quiet > 0 ? "\(all.count) going · \(quiet) quiet" : "\(all.count) going"
    }
}

/// The way to History: how each ended thing ended, as marks.
private struct HistoryLink: View {
    let done: [Wire.Motion]

    var body: some View {
        let ended = InMotionReading.history(done).flatMap(\.items)
        NavigationLink(value: LifeRoute.history) {
            HStack(spacing: 12) {
                Text("History").font(.ariHeading).foregroundStyle(.ariSecondary)
                HStack(spacing: 4) {
                    ForEach(ended.prefix(10)) { motion in
                        OutcomeMark(outcome: motion.outcome, side: 9)
                    }
                }
                Spacer(minLength: 8)
                Text("\(ended.count) ended").font(.footnote).foregroundStyle(.ariTertiary)
                    .fixedSize()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.ariTertiary)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(.ariSurface.opacity(0.55), in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("History, \(ended.count) ended")
    }
}

// MARK: - Made

/// Made for you: the guides, comparisons, menus and how-tos Kumo made, newest first, each with its
/// cover, then the documents it showed you.
struct MadeView: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(LifeFinder.self) private var finder
    @State private var document: Wire.ShownFile?
    @State private var problem: ItoProblem?

    var body: some View {
        let all = store.made.values.sorted { ($0.changedAt, $0.id) > ($1.changedAt, $1.id) }
        let documents = store.files.values.sorted { ($0.changedAt, $0.id) > ($1.changedAt, $1.id) }
        let cutoff = LifeCalendar.adding(-30, to: finder.today)
        let lately = all.filter { LifeCalendar.day($0.changedAt) >= cutoff }
        let kept = all.filter { LifeCalendar.day($0.changedAt) < cutoff }
        LifeScroll(spacing: 18, refresh: { await refresh() }) {
            LifeTitle(
                title: "Made for you",
                subtitle: all.isEmpty ? nil : "Guides, comparisons, menus · \(all.count) so far"
            )
            .padding(.top, 4)
            if !lately.isEmpty {
                SectionHead(text: "Lately")
                MadeGrid(pages: lately)
            }
            if !kept.isEmpty {
                SectionHead(text: "Kept")
                MadeGrid(pages: kept)
            }
            if !documents.isEmpty {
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
            if all.isEmpty, documents.isEmpty {
                if let problem {
                    LifeQuiet(text: "Couldn't reach your server: \(problem.title)")
                } else {
                    LifeQuiet(
                        text:
                            "Nothing yet. When \(LeadName.current) makes you a page, such as a guide for a visit, it's kept here."
                    )
                }
            }
        }
        .task { await refresh() }
        .sheet(item: $document) { file in
            DocumentViewer(file: file, version: file.latest)
                .presentationDetents([.large])
                .preferredColorScheme(.dark)
                .tint(.ariText)
        }
    }

    /// Reads the pages and the files again, into the store.
    private func refresh() async {
        do throws(ItoProblem) {
            let made = try await sync.ito.listMade()
            let files = try await sync.ito.listFiles()
            store.take(made)
            store.take(files)
            problem = nil
        } catch {
            problem = error
        }
    }
}

private struct MadeGrid: View {
    let pages: [Wire.Made]

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            alignment: .leading, spacing: 16
        ) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                MadeRowButton(id: page.id) {
                    MadeTile(page: page, accent: index)
                }
            }
        }
    }
}

private struct MadeTile: View {
    let page: Wire.Made
    let accent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Color.ariSurface
                if let cover = page.cover.flatMap(Photo.init) {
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
            ?? LifeCalendar.format(page.changedAt, "d MMM")
        return "\(kind) · \(when)"
    }
}

/// What sort of page it is, read from its words until pages say: it picks the cover drawn for it.
enum MadeKind {
    case guide, comparison, menu, steps

    init(_ page: Wire.Made) {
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
