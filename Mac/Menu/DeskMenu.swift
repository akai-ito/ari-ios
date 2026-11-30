import AppKit
import AriKit
import SwiftUI

/// The Desk, compact, in Kumo's menu bar window: the moon or the sun, Kumo and its line, what's
/// for you, last night, today's dotted thread, Ask Kumo and Open Kumo. "2 for you" in the main
/// window opens the same.
struct DeskMenu: View {
    let model: KumoModel

    @Environment(Dreams.self) private var dreams: Dreams?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @State private var opened: DeskCard?

    var body: some View {
        Group {
            if let session = model.session {
                TimelineView(.everyMinute) { context in
                    desk(session, now: DeskClock.now(context.date))
                }
            } else {
                VStack(spacing: 12) {
                    Text("Connect Kumo to your box first.")
                        .font(.callout)
                        .foregroundStyle(.ariSecondary)
                    Button("Open Kumo") { show() }
                }
                .padding(24)
            }
        }
        .frame(width: 360)
        .background(Color.ariBackground)
        .sheet(item: $opened) { card in
            if let session = model.session {
                ScrollView {
                    DeskCardView(card: card) {
                        try await session.answer(card.id, $0)
                    }
                    .padding(18)
                }
                .frame(width: 420, height: 520)
                .background(Color.ariBackground)
                .environment(
                    \.deskItems,
                    DeskItems(
                        card: { id in
                            session.desk?.waiting.first { $0.id == id }.map { .waiting($0) }
                                ?? .settled
                        },
                        answer: { try await session.answer($0, $1) })
                )
                .overlay(alignment: .topTrailing) {
                    Button("Done") { opened = nil }
                        .keyboardShortcut(.cancelAction)
                        .padding(12)
                }
            }
        }
    }

    private func desk(_ session: Session, now: Date) -> some View {
        let desk = session.desk
        let asleep = DreamReading.asleep(now: now, state: dreams?.state)
        let sky = DreamReading.sky(now: now, state: dreams?.state)
        let waiting = desk?.waiting ?? []
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                ZStack(alignment: .topLeading) {
                    Group {
                        if asleep {
                            SleepingKumo(
                                size: 64, dreaming: dreams?.dreaming != nil, zs: sky == .none)
                        } else {
                            KumoFace(
                                mood: FaceMood(desk?.line?.mood), size: 64,
                                glance: waiting.isEmpty ? nil : CGPoint(x: 3.6, y: 0.2))
                        }
                    }
                    .padding(.leading, 26)
                    .padding(.top, 10)
                    if sky != .none { SkyGlyph(sky: sky, side: 26) }
                }
                Spacer()
                if !waiting.isEmpty {
                    Text("\(waiting.count) for you")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.ariBone)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.ariBone.opacity(0.17)))
                }
            }
            if let line = desk?.line {
                Text(line.text)
                    .font(.system(.title3, design: .serif))
                    .italic(DeskScreen.isQuote(line.text))
                    .foregroundStyle(.ariText)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            if !waiting.isEmpty {
                label("For you").padding(.top, 18)
                ForEach(waiting.prefix(4)) { card in
                    Button {
                        opened = card
                    } label: {
                        HStack(spacing: 11) {
                            DotGlyph(symbol: CardLook.symbol(card.kind), side: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(card.title)
                                    .font(.system(.callout, design: .serif).weight(.semibold))
                                    .foregroundStyle(.ariText)
                                    .lineLimit(1)
                                Text(CardLook.name(card.kind))
                                    .font(.caption)
                                    .foregroundStyle(.ariTertiary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2)
                                .foregroundStyle(.ariTertiary)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let dream = dreams?.latest, !dream.lines.isEmpty,
                DreamReading.leadsWithDream(dream, now: now)
            {
                HStack(spacing: 6) {
                    label("Last night")
                    Text("· dreamt at \(dream.endedAt.date.formatted(DeskTime.time))")
                        .font(.caption2)
                        .foregroundStyle(.ariTertiary)
                }
                .padding(.top, 16)
                ForEach(Array(dream.lines.prefix(3).enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Circle().fill(Color.ariBone.opacity(0.8)).frame(width: 4, height: 4)
                        Text(line.text)
                            .font(.callout)
                            .foregroundStyle(line.undone ? .ariTertiary : .ariText)
                            .lineLimit(2)
                    }
                    .padding(.vertical, 2)
                }
            }
            label("Today").padding(.top, 16)
            let today = DayReading.group(on: now, desk: desk, now: now)
            let tomorrow = DayReading.group(
                on: Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now, desk: desk,
                now: now)
            DayThread(
                events: DayReading.knots(today), tomorrow: DayReading.knots(tomorrow).first,
                now: now)
            Button {
                dismiss()
                KumoDelegate.shared?.quick.show()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bubble.left")
                    Text("Ask \(LeadName.current)")
                    Spacer()
                    KeyCap(text: QuickShortcut.current.label)
                }
                .font(.callout)
                .foregroundStyle(.ariTertiary)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(.ariField, in: .rect(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.ariLine, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            HStack {
                Button("Open \(LeadName.current)") { show() }
                    .buttonStyle(.plain)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.ariSecondary)
                Spacer()
                Button {
                    dismiss()
                    NSApp.activate()
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.ariTertiary)
                .accessibilityLabel("Settings")
            }
            .padding(.top, 12)
        }
        .padding(18)
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.ariTertiary)
            .padding(.bottom, 6)
    }

    private func show() {
        dismiss()
        NSApp.activate()
        openWindow(id: KumoWindow.main)
    }
}

/// Kumo in the menu bar: its pebble in dots, with a dot beside it when something waits for you.
struct MenuBarPebble: View {
    let model: KumoModel

    var body: some View {
        let waiting = !(model.session?.desk?.waiting.isEmpty ?? true)
        Image(nsImage: Self.pebble(dot: waiting))
            .accessibilityLabel(
                waiting ? "\(LeadName.current), something waits for you" : LeadName.current)
    }

    /// The halftone pebble, its eyes left open, as a template the menu bar tints.
    static func pebble(dot: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            let centre = CGPoint(x: 9, y: 8)
            let (across, down, step, radius) = (8.4, 6.6, 2.1, 0.72)
            var y = centre.y - down + step / 2
            while y < centre.y + down {
                var x = centre.x - across + step / 2
                while x < centre.x + across {
                    let dx = (x - centre.x) / across
                    let dy = (y - centre.y) / down
                    // Two eyes, a little below the middle, are where no dots are.
                    let eye = [-3.0, 3.0].contains { side in
                        let ex = (x - centre.x - side) / 1.3
                        let ey = (y - centre.y + 0.6) / 2.1
                        return ex * ex + ey * ey < 1
                    }
                    if dx * dx + dy * dy < 1, !eye {
                        NSBezierPath(
                            ovalIn: CGRect(
                                x: x - radius, y: y - radius, width: radius * 2,
                                height: radius * 2)
                        ).fill()
                    }
                    x += step
                }
                y += step
            }
            if dot { NSBezierPath(ovalIn: CGRect(x: 17, y: 10.5, width: 4.5, height: 4.5)).fill() }
            return true
        }
        image.isTemplate = true
        return image
    }
}
