import AriKit
import SwiftUI

/// Your places, most time first.
struct PlacesSection: View {
    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync

    var body: some View {
        let places = store.places.values.sorted { $0.hours > $1.hours }
        LazyVStack(spacing: 0) {
            if places.isEmpty {
                Text("Places fill in as your phone sends where you've been.")
                    .font(.footnote)
                    .foregroundStyle(.ariTertiary)
                    .padding(20)
            }
            ForEach(places, id: \.id) { place in
                NavigationLink(value: LifeRoute.place(place.id)) {
                    LifeRow(
                        title: (place.home ? "⌂ " : "") + place.shownName,
                        detail: place.guess.map { "The map suggests \($0.name)" } ?? place.locality,
                        trailing: "\(Int(place.hours.rounded())) h")
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            await sync.refresh { ito async throws(ItoProblem) in _ = try await ito.listPlaces() }
        }
    }
}

/// A place: Kumo's line on it, its visits, and editing it.
struct PlacePageView: View {
    let id: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @State private var page: Wire.PlacePage?
    @State private var editing = false
    @State private var splitting = false
    @State private var wrong: Wire.Visit?

    var body: some View {
        let place = store.places[id] ?? page?.place
        List {
            if let line = page?.line {
                Text(line).font(.system(.title3, design: .serif)).listRowSeparator(.hidden)
            }
            if let place {
                Section {
                    LabeledContent("Kind", value: place.kind.rawValue.capitalized)
                    LabeledContent(
                        "Time there",
                        value: "\(Int(place.hours.rounded())) h over \(place.visits) visits")
                    if let guess = place.guess, place.name == nil {
                        LabeledContent("The map suggests", value: guess.name)
                    }
                }
            }
            Section("Visits") {
                ForEach(page?.visits ?? [], id: \.id) { visit in
                    VisitLine(
                        visit: visit,
                        place: visit.arrivedAt.formatted(
                            .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    )
                    .swipeActions {
                        Button("Wrong place?") { wrong = visit }.tint(.ariLine)
                    }
                }
            }
        }
        .navigationTitle(place?.shownName ?? "Place")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit", systemImage: "pencil") { editing = true }
                    Button("Split into two", systemImage: "square.split.2x1") { splitting = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task(id: store.places[id]) { page = try? await sync.ito.placePage(place: id) }
        .sheet(isPresented: $editing) {
            if let place { PlaceEditSheet(place: place).presentationDetents([.large]) }
        }
        .sheet(isPresented: $splitting) {
            SplitSheet(id: id, visits: page?.visits ?? [])
        }
        .sheet(item: $wrong) { visit in
            WrongPlaceSheet(visit: visit, from: id).presentationDetents([.medium, .large])
        }
    }
}

extension Wire.Visit: Identifiable {}

/// A place's name, its kind from a grid, whether it's your one home, or that it isn't a place.
private struct PlaceEditSheet: View {
    let place: Wire.Place

    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind = Wire.PlaceKind.unknown
    @State private var home = false
    @State private var sending = DeskSending()

    private let kinds: [Wire.PlaceKind] = Wire.PlaceKind.allCases.filter { $0 != .unknown }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField(place.guess?.name ?? place.appleName ?? "Name it", text: $name)
                }
                Section("Kind") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))], spacing: 8) {
                        ForEach(kinds, id: \.self) { option in
                            Button(option.rawValue.capitalized) { kind = option }
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(
                                    kind == option ? Color.ariText : Color.ariSurface, in: Capsule()
                                )
                                .foregroundStyle(kind == option ? Color.ariBackground : .ariText)
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Toggle("My home", isOn: $home)
                } footer: {
                    Text(
                        "Your one home: trips and days away are worked out from it. Naming another place Home doesn't change it."
                    )
                }
                Section {
                    Button("This isn't a place", role: .destructive) {
                        save(Wire.PlaceEdit(notAPlace: true))
                    }
                } footer: {
                    Text(
                        "Such as a station you change at: it leaves your places, and visits there stay unnamed."
                    )
                }
                if let problem = sending.problem { Text(problem).foregroundStyle(.ariSecondary) }
            }
            .navigationTitle("Edit place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        save(
                            Wire.PlaceEdit(
                                name: trimmed.isEmpty ? nil : trimmed,
                                kind: kind == place.kind ? nil : kind,
                                home: home == place.home ? nil : home))
                    }
                }
            }
            .onAppear {
                name = place.name ?? ""
                kind = place.kind
                home = place.home
            }
        }
    }

    private func save(_ edit: Wire.PlaceEdit) {
        let ito = sync.ito
        let id = place.id
        Task {
            if await sending.send("save", { _ = try await ito.editPlace(edit, place: id) }) {
                dismiss()
            }
        }
    }
}

/// A place that was really two: choose the visits that belong to the other.
private struct SplitSheet: View {
    let id: String
    let visits: [Wire.Visit]

    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var name = ""
    @State private var sending = DeskSending()

    var body: some View {
        NavigationStack {
            List(selection: $chosen) {
                Section {
                    TextField("The other place's name", text: $name)
                } footer: {
                    Text("Choose the visits that were at the other place. Nothing is lost.")
                }
                Section("Visits") {
                    ForEach(visits, id: \.id) { visit in
                        VisitLine(
                            visit: visit,
                            place: visit.arrivedAt.formatted(
                                .dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    }
                }
                if let problem = sending.problem { Text(problem).foregroundStyle(.ariSecondary) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Split into two")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Split") {
                        let ito = sync.ito
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        let split = Wire.PlaceSplit(
                            visits: Array(chosen), name: trimmed.isEmpty ? nil : trimmed)
                        Task {
                            if await sending.send(
                                "split", { _ = try await ito.splitPlace(split, place: id) })
                            {
                                dismiss()
                            }
                        }
                    }
                    .disabled(chosen.isEmpty || chosen.count == visits.count)
                }
            }
        }
    }
}

/// Wrong place? Choose where a visit really was, or say it was next door: a new place at its own
/// spot, whose name the map can guess.
private struct WrongPlaceSheet: View {
    let visit: Wire.Visit
    let from: String

    @Environment(Store.self) private var store
    @Environment(Sync.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var sending = DeskSending()

    var body: some View {
        let nearby = store.places.values.filter { $0.id != from }
            .sorted { distance($0) < distance($1) }
            .prefix(6)
        NavigationStack {
            List {
                Section {
                    Button {
                        move(Wire.VisitEdit(place: nil))
                    } label: {
                        Label("Next door: somewhere new", systemImage: "mappin.and.ellipse")
                    }
                } footer: {
                    Text("A new place at this visit's own spot. Ito asks the map for its name.")
                }
                Section("It was at") {
                    ForEach(Array(nearby), id: \.id) { place in
                        Button {
                            move(Wire.VisitEdit(place: place.id))
                        } label: {
                            LabeledContent(place.shownName, value: "\(Int(distance(place))) m")
                        }
                    }
                }
                if let problem = sending.problem { Text(problem).foregroundStyle(.ariSecondary) }
            }
            .navigationTitle("Wrong place?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func distance(_ place: Wire.Place) -> Double {
        let dy = (place.latitude - visit.latitude) * 111_000
        let dx = (place.longitude - visit.longitude) * 111_000 * cos(visit.latitude * .pi / 180)
        return (dx * dx + dy * dy).squareRoot()
    }

    private func move(_ edit: Wire.VisitEdit) {
        let ito = sync.ito
        let id = visit.id
        Task {
            if await sending.send("move", { _ = try await ito.moveVisit(edit, visit: id) }) {
                dismiss()
            }
        }
    }
}
