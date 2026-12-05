import AriKit
import SwiftUI

/// What Kumo did while working: while it works, its latest step with a breathing dot; once done, a
/// line saying how much it did, which opens to every step.
struct TrailRow: View {
    let turn: Wire.Turn
    let steps: [Wire.Step]

    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    if working {
                        WorkingDot()
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    Text(summary)
                        .lineLimit(1)
                }
                .font(.footnote)
                .foregroundStyle(.ariSecondary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(steps.isEmpty)
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(steps, id: \.id) { step in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: Self.symbol(step))
                                .frame(width: 16)
                                .foregroundStyle(step.state == .failed ? .ariText : .ariTertiary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title).foregroundStyle(.ariSecondary)
                                if let detail = step.detail, !detail.isEmpty {
                                    Text(detail).foregroundStyle(.ariTertiary).lineLimit(3)
                                }
                            }
                        }
                        .font(.footnote)
                    }
                }
                .padding(.leading, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    private var working: Bool { turn.state != .ended }

    private var summary: String {
        if working {
            if let status = turn.status, !status.isEmpty { return status }
            return steps.last(where: { $0.state == .running })?.title ?? "Thinking…"
        }
        if turn.outcome == .failed { return turn.error ?? "Something went wrong" }
        let count = steps.filter { $0.kind != .thinking }.count
        return count == 0 ? "Thought it through" : "Did \(count) thing\(count == 1 ? "" : "s")"
    }

    static func symbol(_ step: Wire.Step) -> String {
        switch step.kind {
        case .webSearch: "magnifyingglass"
        case .command: "terminal"
        case .fileChange: "doc.badge.ellipsis"
        case .plan: "list.bullet"
        case .wait: "hourglass"
        case .imageView: "photo"
        case .compacting: "arrow.down.right.and.arrow.up.left"
        case .thinking: "brain"
        default: "wrench.and.screwdriver"
        }
    }
}

/// A dot that breathes while Kumo works, at a slow, cheap pace, and stills under Reduce Motion.
struct WorkingDot: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: still)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate
            Circle()
                .fill(.ariText)
                .frame(width: 7, height: 7)
                .opacity(still ? 0.8 : 0.4 + 0.5 * (0.5 + 0.5 * sin(phase * 3)))
        }
        .frame(width: 10)
    }
}

/// Kumo asking you something in the middle of its work: its options as buttons; whatever you send
/// next in the thread answers it too.
struct AskRow: View {
    let ask: Wire.Ask

    @Environment(Sync.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ask.question)
                .font(.ariBody)
                .foregroundStyle(.ariText)
            if !ask.options.isEmpty {
                FlowButtons(options: ask.options) { option in
                    sync.send(
                        Wire.NewMessage(
                            id: "msg-\(UUID().uuidString.lowercased())", thread: ask.thread,
                            text: option))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.ariLine)
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

/// Options as capsules that wrap onto more lines when they don't fit.
struct FlowButtons: View {
    let options: [String]
    let choose: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(options, id: \.self) { option in
                Button(option) { choose(option) }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ariSurface, in: Capsule())
                    .buttonStyle(.plain)
            }
        }
    }
}

/// Lays its children out in rows, wrapping when the width runs out.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var line: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += line + spacing
                x = 0
                line = 0
            }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + line)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var line: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += line + spacing
                x = bounds.minX
                line = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}
