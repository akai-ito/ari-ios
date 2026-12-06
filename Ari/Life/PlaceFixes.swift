import AriKit
import SwiftUI

// Putting a place right, from its page: what kind of place it is and whether it's your home, a
// place that was really two, and a visit that was somewhere else. Each goes to the server and
// shows once it takes it.

/// What kind of place it is, from the kinds as chips, and whether it's your one home.
struct PlaceKindSheet: View {
    let place: Place

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(\.dismiss) private var dismiss
    @State private var kind = PlaceKind.unknown
    @State private var home = false
    @State private var sending = DeskSending()

    private static let kinds = PlaceKind.allCases.filter { $0 != .unknown && $0 != .home }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHead(title: "What it is", action: "Save", busy: sending.isSending) { save() }
            WrappingStack(spacing: 8) {
                ForEach(Self.kinds, id: \.self) { option in
                    Button {
                        kind = option
                    } label: {
                        Chip(text: option.rawValue.capitalized, lit: kind == option)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == option ? .isSelected : [])
                }
            }
            Toggle(isOn: $home) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("My home").font(.ariName).foregroundStyle(.ariText)
                    Text("Your one home: trips and days away are worked out from it.")
                        .font(.footnote).foregroundStyle(.ariTertiary)
                }
            }
            .tint(.ariBone)
            if let problem = sending.problem {
                Text(problem).font(.footnote).foregroundStyle(.ariSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .onAppear {
            kind = place.kind == .home ? .unknown : place.kind
            home = place.kind == .home
        }
    }

    private func save() {
        let wasHome = place.kind == .home
        let edit = Wire.PlaceEdit(
            kind: kind == place.kind || kind == .unknown ? nil : kind,
            home: home == wasHome ? nil : home, notAPlace: false)
        guard edit.kind != nil || edit.home != nil, let places else { return dismiss() }
        let id = place.id
        Task {
            if await sending.send(
                "save", failure: "Couldn't change it",
                {
                    try await places.edit(id, edit)
                })
            {
                dismiss()
            }
        }
    }
}

/// A place that was really two: the visits that were at the other, and its name if you know it.
struct PlaceSplitSheet: View {
    let id: PlaceID
    let visits: [PlaceVisit]

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var name = ""
    @State private var sending = DeskSending()

    var body: some View {
        let movable = visits.filter { $0.id != nil }
        VStack(alignment: .leading, spacing: 14) {
            SheetHead(
                title: "Split into two", action: "Split", busy: sending.isSending,
                disabled: chosen.isEmpty || chosen.count == movable.count
            ) { split() }
            Text("Choose the visits that were at the other place. Nothing is lost.")
                .font(.footnote).foregroundStyle(.ariSecondary)
            TextField("The other place's name, if you know it", text: $name)
                .padding(12)
                .background(
                    Color.ariField, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(movable, id: \.id) { visit in
                        if let id = visit.id {
                            Button {
                                if chosen.remove(id) == nil { chosen.insert(id) }
                            } label: {
                                VisitChoice(visit: visit, chosen: chosen.contains(id))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(chosen.contains(id) ? .isSelected : [])
                        }
                    }
                }
                .background(.ariField.opacity(0.5), in: .rect(cornerRadius: 16, style: .continuous))
            }
            if let problem = sending.problem {
                Text(problem).font(.footnote).foregroundStyle(.ariSecondary)
            }
        }
        .padding(22)
    }

    private func split() {
        guard let places else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let (id, visits) = (id, Array(chosen))
        Task {
            if await sending.send(
                "split", failure: "Couldn't split it",
                {
                    try await places.split(
                        id, visits: visits, name: trimmed.isEmpty ? nil : trimmed)
                })
            {
                dismiss()
            }
        }
    }
}

/// A visit, to choose: when, for how long, and a tick once chosen.
private struct VisitChoice: View {
    let visit: PlaceVisit
    let chosen: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(chosen ? Color.ariBone : .ariTertiary)
            Text(visit.arrivedAt.map { LifeCalendar.format($0, "EEE d MMM · HH:mm") } ?? "A visit")
                .font(.subheadline).foregroundStyle(.ariText)
            Spacer()
            Text(LifeReading.duration(minutes: visit.minutes))
                .font(.subheadline.monospacedDigit()).foregroundStyle(.ariSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// A visit that was somewhere else: the places near it, nearest first, or next door, a new place
/// at its own spot whose name the phone's map can guess.
struct WrongPlaceSheet: View {
    let visit: PlaceVisit
    let from: PlaceID

    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(\.dismiss) private var dismiss
    @State private var sending = DeskSending()

    var body: some View {
        let nearby = (places?.all ?? []).filter { $0.id != from }
            .sorted { distance($0) < distance($1) }
            .prefix(6)
        VStack(alignment: .leading, spacing: 14) {
            SheetHead(title: "Where were you?", action: nil, busy: sending.isSending) {}
            Text(
                visit.arrivedAt.map { "Your visit on \(LifeCalendar.format($0, "EEEE d MMMM"))." }
                    ?? "This visit."
            )
            .font(.footnote).foregroundStyle(.ariSecondary)
            VStack(spacing: 0) {
                Button {
                    move(to: nil)
                } label: {
                    HStack(spacing: 12) {
                        DotGlyph(symbol: "mappin.and.ellipse", side: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Next door: somewhere new").font(.ariName)
                                .foregroundStyle(.ariText)
                            Text("A new place at this visit's own spot.")
                                .font(.caption).foregroundStyle(.ariTertiary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                ForEach(Array(nearby)) { place in
                    Hairline().padding(.leading, 56)
                    Button {
                        move(to: place.id)
                    } label: {
                        HStack(spacing: 12) {
                            DotGlyph(symbol: PlaceSymbol.name(for: place.kind), side: 30)
                            Text(place.title).font(.ariName).foregroundStyle(.ariText)
                                .lineLimit(1)
                            Spacer()
                            Text(LifeReading.distance(metres: Int(distance(place))))
                                .font(.caption.monospacedDigit()).foregroundStyle(.ariTertiary)
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(.ariField.opacity(0.5), in: .rect(cornerRadius: 16, style: .continuous))
            if let problem = sending.problem {
                Text(problem).font(.footnote).foregroundStyle(.ariSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .disabled(sending.isSending)
    }

    /// Metres from the visit, as the crow flies.
    private func distance(_ place: Place) -> Double {
        guard let latitude = visit.latitude, let longitude = visit.longitude else { return 0 }
        let dy = (place.latitude - latitude) * 111_000
        let dx = (place.longitude - longitude) * 111_000 * cos(latitude * .pi / 180)
        return (dx * dx + dy * dy).squareRoot()
    }

    private func move(to place: PlaceID?) {
        guard let places, let id = visit.id else { return }
        let from = from
        Task {
            if await sending.send(
                "move", failure: "Couldn't move it",
                {
                    try await places.move(visit: id, from: from, to: place)
                })
            {
                dismiss()
            }
        }
    }
}

/// A sheet's heading, with Cancel and the action that sends it.
private struct SheetHead: View {
    let title: String
    let action: String?
    let busy: Bool
    var disabled = false
    let perform: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .foregroundStyle(.ariSecondary)
            Spacer()
            Text(title).font(.ariHeading).foregroundStyle(.ariText)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let action {
                if busy {
                    ProgressView().tint(.ariSecondary)
                } else {
                    Button(action, action: perform)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.ariText)
                        .disabled(disabled)
                        .opacity(disabled ? 0.4 : 1)
                }
            } else {
                Text("Cancel").hidden()
            }
        }
    }
}
