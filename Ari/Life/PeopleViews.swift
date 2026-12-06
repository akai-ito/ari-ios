import AriKit
import Contacts
import MapKit
import SwiftUI

// MARK: - A face

/// Someone's photo: the one your server keeps from their card, else the phone's own from Contacts
/// when Contacts is allowed, else their initial.
struct PersonPhoto: View {
    let name: String
    let photo: PhotoName?
    var side: CGFloat = 42
    /// Their card, for finding them in the phone's Contacts.
    var card: ContactUID?

    @Environment(LifePeople.self) private var people: LifePeople?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Circle().fill(Color.ariField)
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: side * 0.42, design: .serif).weight(.semibold))
                    .foregroundStyle(.ariSecondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: "\(photo?.rawValue ?? "")|\(card?.rawValue ?? "")") {
            if let photo, let data = await people?.photo(photo),
                let found = await Pictures.decoded(data, side: side)
            {
                image = found
            } else {
                #if os(iOS)
                    if let data = await PhoneContacts.photo(card: card, name: name) {
                        image = await Pictures.decoded(data, side: side)
                    }
                #endif
            }
        }
    }
}

/// A few faces, overlapping.
struct PhotoStack: View {
    struct Face: Identifiable {
        let id: PersonID
        let name: String
        let photo: PhotoName?
        var card: ContactUID?
    }

    let faces: [Face]
    var side: CGFloat = 26

    init(people: [PersonSummary], side: CGFloat = 26) {
        faces = people.map { Face(id: $0.id, name: $0.name, photo: $0.photo, card: $0.contact) }
        self.side = side
    }

    init(companions: [PlaceCompanion], side: CGFloat = 26) {
        faces = companions.map { Face(id: $0.person, name: $0.name, photo: $0.photo) }
        self.side = side
    }

    var body: some View {
        HStack(spacing: -side * 0.32) {
            ForEach(faces) { face in
                PersonPhoto(name: face.name, photo: face.photo, side: side, card: face.card)
                    .overlay { Circle().stroke(Color.ariSurface, lineWidth: 2) }
            }
        }
    }
}

// MARK: - Your people

/// Your people: the calm list by circle in your order, or the circles as orbits around you.
struct PeopleView: View {
    @Environment(LifePeople.self) private var people: LifePeople?
    @Environment(LifeFinder.self) private var finder
    @AppStorage("peopleAsOrbits") private var orbits = false
    @State private var ordering = false

    var body: some View {
        LifeScroll(spacing: 18, refresh: { await people?.refresh() }) {
            LifeTitle(title: "Your people", subtitle: subtitle) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.smooth(duration: 0.3)) { orbits.toggle() }
                    } label: {
                        Image(systemName: orbits ? "list.bullet" : "circle.circle")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.ariSecondary)
                            .frame(width: 32, height: 32)
                            .background(Color.ariField, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(orbits ? "Show as a list" : "Show as orbits")
                    Button {
                        ordering = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text("Order")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.ariSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.ariField, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
            if let all = people?.people, all.count > 0 {
                if orbits {
                    OrbitsView(circles: all.circles, today: finder.today)
                } else {
                    ForEach(all.circles) { circle in
                        CircleBlock(circle: circle, today: finder.today)
                    }
                }
                NavigationLink(value: LifeRoute.contacts) {
                    HStack {
                        Image(systemName: "person.text.rectangle")
                        Text("Contacts · \(all.linked) of \(all.count) linked")
                        Spacer()
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                    .font(.footnote)
                    .foregroundStyle(.ariTertiary)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            } else if case .failed(let error) = people?.load {
                LifeQuiet(text: "Couldn't reach your server: \(error.title)")
            } else if people?.load == .loaded {
                LifeQuiet(
                    text:
                        "No one yet. As you talk about people, \(LeadName.current) keeps a page for each, linked to your contacts."
                )
            } else {
                ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
            }
        }
        .task { await people?.refresh() }
        #if DEBUG
            .task { if LifeStills.screen == "order" { ordering = true } }
        #endif
        .sheet(isPresented: $ordering) {
            CircleOrderSheet()
                .presentationDetents([.height(610), .large])
                .presentationBackground(Color.ariSurface)
                .presentationDragIndicator(.visible)
        }
    }

    private var subtitle: String? {
        guard let all = people?.people else { return nil }
        let order = orbits ? "closest in the middle" : "in your order"
        return "\(all.count) \(all.count == 1 ? "person" : "people") · \(order)"
    }
}

/// A circle: its first few as rows, the rest as faces and names, all one tap away.
private struct CircleBlock: View {
    let circle: PeopleCircle
    let today: String
    @State private var open = false

    var body: some View {
        let shown =
            open || circle.people.count <= 4 ? circle.people : Array(circle.people.prefix(3))
        let rest = circle.people.dropFirst(shown.count)
        VStack(alignment: .leading, spacing: 12) {
            SectionHead(
                text: circle.people.count > 1
                    ? "\(circle.name) · \(circle.people.count)" : circle.name)
            if !circle.others || open {
                ForEach(shown) { person in
                    NavigationLink(value: LifeRoute.person(person.id)) {
                        PersonRow(person: person, today: today)
                    }
                    .buttonStyle(.plain)
                }
            }
            if circle.others && !open || !rest.isEmpty {
                Button {
                    withAnimation(.smooth(duration: 0.3)) { open = true }
                } label: {
                    HStack(spacing: 12) {
                        PhotoStack(
                            people: Array((circle.others ? circle.people : Array(rest)).prefix(2))
                        )
                        .frame(width: 42, alignment: .leading)
                        Text(moreWords(circle.others ? circle.people[...] : rest))
                            .font(.footnote)
                            .foregroundStyle(.ariTertiary)
                            .lineLimit(1)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func moreWords(_ rest: ArraySlice<PersonSummary>) -> String {
        let names = rest.prefix(2).map(\.name)
        let more = rest.count - names.count
        return names.joined(separator: ", ") + (more > 0 ? " and \(more) more" : "")
    }
}

/// Someone in the list: photo, name, when you last saw them, and what's coming up, amber when soon.
struct PersonRow: View {
    let person: PersonSummary
    let today: String

    var body: some View {
        HStack(spacing: 12) {
            PersonPhoto(name: person.name, photo: person.photo, side: 42, card: person.contact)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.ariName).foregroundStyle(.ariText).lineLimit(1)
                // When you last saw them, once the server says; it never claims you haven't.
                if let seen = person.lastSeen {
                    Text(LifeReading.lastSeen(seen, today: today))
                        .font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
                } else if let gist = person.gist {
                    Text(gist).font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if let next = person.comingUp.first {
                let soon = LifeReading.soon(next, today: today)
                // Their own name left out, and the date kept whole: only the title is cut short.
                let words = LifeReading.comingUpWords(next, today: today, name: person.name)
                HStack(spacing: 0) {
                    if soon {
                        Circle().fill(lampColor).frame(width: 6, height: 6).padding(.trailing, 6)
                    }
                    Text(words.title).lineLimit(1).truncationMode(.tail)
                    Text(words.separator + words.when).lineLimit(1).fixedSize()
                }
                .font(.caption)
                .foregroundStyle(soon ? Color.ariText : .ariTertiary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Orbits

/// You in the middle and each circle a ring, closest first: the order is the distance. Faces seen
/// lately are full and bright; those drifting are faded and dashed; amber means something's coming
/// up.
private struct OrbitsView: View {
    let circles: [PeopleCircle]
    let today: String

    var body: some View {
        let rings = Array(circles.filter { !$0.others }.prefix(4))
        let everyone = circles.flatMap(\.people)
        let coming = everyone.flatMap { person in person.comingUp.map { (person, $0) } }
            .filter { LifeReading.soon($0.1, today: today) }
            .sorted { $0.1.day < $1.1.day }
        VStack(alignment: .leading, spacing: 16) {
            OrbitRings(rings: rings, today: today).frame(height: 360)
            // Who's drifting, in Kumo's words, from when you last saw them: the closest circles.
            if let drift = LifeReading.drift(rings.prefix(2).flatMap(\.people), today: today) {
                KumoSays(mood: .calm, text: drift, size: 30)
            }
            if !coming.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHead(text: "Coming up")
                    ForEach(Array(coming.prefix(5).enumerated()), id: \.offset) { _, item in
                        NavigationLink(value: LifeRoute.person(item.0.id)) {
                            Moment(
                                when: Self.when(item.1.day, today: today),
                                text: item.1.kind == .birthday
                                    ? "\(item.0.name)'s birthday" : item.1.title)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private static func when(_ day: String, today: String) -> String {
        let days = LifeCalendar.distance(from: today, to: day)
        return days == 0 ? "Today" : days == 1 ? "Tomorrow" : LifeCalendar.format(day, "EEE d MMM")
    }
}

private struct OrbitRings: View {
    let rings: [PeopleCircle]
    let today: String

    /// Where each ring's name sits on it: up and to the right.
    private static let labelAngle = -62.0 * .pi / 180
    private static let nameFont = UIFont.systemFont(ofSize: 10)

    var body: some View {
        GeometryReader { geometry in
            let c = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let outer = min(geometry.size.width, geometry.size.height) / 2 - 18
            let radii = (0..<max(rings.count, 1)).map {
                outer * CGFloat($0 + 1) / CGFloat(max(rings.count, 1)) * 0.95
            }
            let shown = rings.map { Array($0.people.prefix(8)) }
            let placed = angles(shown, radii: radii, centre: c, size: geometry.size)
            ZStack {
                Canvas { context, _ in
                    for (i, r) in radii.enumerated() {
                        var dots = Path()
                        let count = Int(2 * .pi * r / 6)
                        for k in 0..<count {
                            let a = Double(k) / Double(count) * 2 * .pi
                            let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                            dots.addEllipse(
                                in: CGRect(x: p.x - 0.9, y: p.y - 0.9, width: 1.8, height: 1.8))
                        }
                        context.fill(
                            dots, with: .color(.ariSecondary.opacity(0.55 - Double(i) * 0.08)))
                    }
                    Rings.now(at: c, radius: 6, in: &context)
                }
                Text("you").font(.caption2).foregroundStyle(.ariTertiary).position(
                    x: c.x, y: c.y + 15)
                ForEach(Array(rings.enumerated()), id: \.offset) { i, ring in
                    Text(ring.name.lowercased())
                        .font(.caption2)
                        .foregroundStyle(.ariTertiary)
                        .padding(.horizontal, 4)
                        .background(Color.ariBackground)
                        .position(Self.labelPoint(ring: i, radii: radii, centre: c))
                    ForEach(Array(shown[i].enumerated()), id: \.element.id) { k, person in
                        let spot = placed[i][k]
                        let p = CGPoint(
                            x: c.x + cos(spot.angle) * radii[i],
                            y: c.y + sin(spot.angle) * radii[i])
                        let recent = !LifeReading.drifted(person.lastSeen, today: today)
                        NavigationLink(value: LifeRoute.person(person.id)) {
                            OrbitFace(
                                person: person, recent: recent,
                                soon: person.comingUp.contains {
                                    LifeReading.soon($0, today: today)
                                })
                        }
                        .buttonStyle(.plain)
                        .position(p)
                        Text(Self.firstName(person))
                            .font(.system(size: 10))
                            .foregroundStyle(recent ? Color.ariSecondary : .ariTertiary)
                            .padding(.horizontal, 3)
                            .background(Color.ariBackground.opacity(0.8), in: Capsule())
                            .position(
                                x: p.x,
                                y: p.y + Self.face(person, recent).nameOffset(above: spot.nameAbove)
                            )
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    private static func firstName(_ person: PersonSummary) -> String {
        person.name.split(separator: " ").first.map(String.init) ?? person.name
    }

    /// A face's size and its name's, for laying them out.
    private static func face(_ person: PersonSummary, _ recent: Bool) -> OrbitLayout.Face {
        let name = (firstName(person) as NSString).size(withAttributes: [.font: nameFont])
        return OrbitLayout.Face(
            side: recent ? 36 : 28,
            name: CGSize(width: ceil(name.width) + 8, height: ceil(name.height) + 2))
    }

    private static func labelPoint(ring: Int, radii: [CGFloat], centre c: CGPoint) -> CGPoint {
        CGPoint(x: c.x + cos(labelAngle) * radii[ring], y: c.y + sin(labelAngle) * radii[ring])
    }

    /// Each face's angle, every ring turned so faces and names keep off each other, the rings'
    /// names, you in the middle and the edges.
    private func angles(
        _ shown: [[PersonSummary]], radii: [CGFloat], centre c: CGPoint, size: CGSize
    ) -> [[OrbitLayout.Spot]] {
        let faces = shown.map { people in
            people.map { Self.face($0, !LifeReading.drifted($0.lastSeen, today: today)) }
        }
        let caption = UIFont.preferredFont(forTextStyle: .caption2)
        let labels = rings.indices.map { i in
            let text = (rings[i].name.lowercased() as NSString).size(withAttributes: [
                .font: caption
            ])
            let p = Self.labelPoint(ring: i, radii: radii, centre: c)
            return CGRect(
                x: p.x - text.width / 2 - 6, y: p.y - text.height / 2 - 2, width: text.width + 12,
                height: text.height + 4)
        }
        let you = CGRect(x: c.x - 16, y: c.y - 9, width: 32, height: 34)
        return OrbitLayout.spots(
            rings: faces, radii: radii, centre: c, bounds: CGRect(origin: .zero, size: size),
            avoiding: labels + [you])
    }
}

private struct OrbitFace: View {
    let person: PersonSummary
    let recent: Bool
    let soon: Bool

    var body: some View {
        let side: CGFloat = recent ? 36 : 28
        PersonPhoto(name: person.name, photo: person.photo, side: side, card: person.contact)
            .opacity(recent ? 1 : 0.45)
            .overlay {
                Circle().stroke(
                    recent ? Color.ariBackground : Color.ariSecondary,
                    style: StrokeStyle(lineWidth: recent ? 3 : 1, dash: recent ? [] : [1.5, 3]))
            }
            .overlay(alignment: .topTrailing) {
                if soon {
                    Circle().fill(lampColor).frame(width: 9, height: 9)
                        .overlay { Circle().stroke(Color.ariBackground, lineWidth: 2) }
                        .offset(x: 2, y: -2)
                }
            }
            .accessibilityLabel(person.name)
    }
}

// MARK: - Your circles' order

/// Your circles: hold and drag one into place, closest first. The same order drives the list, the
/// orbits and people everywhere.
struct CircleOrderSheet: View {
    @Environment(LifePeople.self) private var people: LifePeople?
    @Environment(\.dismiss) private var dismiss
    @State private var names: [String] = []
    @State private var adding = false
    @State private var newName = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Your circles").font(.ariHeading).foregroundStyle(.ariText)
                Spacer()
                Button("Done") { save() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.ariText)
            }
            Text("Hold and drag. Closest first: this is the order I'll use for people everywhere.")
                .font(.footnote)
                .foregroundStyle(.ariSecondary)
            if let problem { Text(problem).font(.footnote).foregroundStyle(.ariSecondary) }
            List {
                ForEach(names, id: \.self) { name in
                    let circle = people?.people?.circles.first { $0.name == name }
                    HStack(spacing: 12) {
                        Text(name).font(.ariName).foregroundStyle(.ariText)
                        Text("\(circle?.people.count ?? 0)").font(.caption).foregroundStyle(
                            .ariTertiary)
                        Spacer()
                        PhotoStack(people: Array((circle?.people ?? []).prefix(3)))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 54)
                    .background(
                        Color.ariField, in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .onMove { names.move(fromOffsets: $0, toOffset: $1) }
                Button {
                    newName = ""
                    adding = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus")
                        Text("New circle")
                        Spacer()
                        Text("Five-a-side? Book club?").foregroundStyle(.ariTertiary)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.ariSecondary)
                    .padding(14)
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.ariLine, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    }
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            #if os(iOS)
                .environment(\.editMode, .constant(.active))
            #endif
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .onAppear { names = people?.people?.circles.map(\.name) ?? [] }
        .alert("New circle", isPresented: $adding) {
            TextField("Its name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, !names.contains(name) else { return }
                let others = names.firstIndex {
                    people?.people?.circles.first(where: { $0.others })?.name == $0
                }
                names.insert(name, at: others ?? names.count)
            }
        }
    }

    private func save() {
        guard let people, names != people.people?.circles.map(\.name) else { return dismiss() }
        Task {
            if await people.reorder(names) {
                dismiss()
            } else {
                problem = "Your server didn't take the new order."
            }
        }
    }
}

// MARK: - A person's page

/// Someone's page: their photo and circle, Contact card, a quiet row of one-tap actions, what's
/// coming up, what Kumo knows, moments together and the places you share.
struct PersonPageView: View {
    let id: PersonID

    @Environment(LifePeople.self) private var people: LifePeople?
    @Environment(LifePlaces.self) private var places: LifePlaces?
    @Environment(LifeFinder.self) private var finder
    @State private var card: ContactMatch.Facts?
    @State private var problem: String?

    var body: some View {
        let page = people?.pages[id]
        let person = page?.person ?? people?.summary(id)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let person {
                    header(person, page)
                    ReachRow(card: page?.card)
                    if !person.comingUp.isEmpty { coming(person) }
                }
                if let page {
                    let known = LifeReading.knownLines(page.markdown)
                    if !known.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            SectionHead(text: "What I know")
                            ForEach(known.prefix(6), id: \.self) { KnownLine(text: $0) }
                            NavigationLink(value: LifeRoute.page(page.page)) {
                                HStack(spacing: 4) {
                                    Text("Their page")
                                    Image(systemName: "chevron.right").imageScale(.small)
                                }
                                .font(.footnote).foregroundStyle(.ariTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !page.moments.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            SectionHead(text: "Together lately")
                            ForEach(page.moments.prefix(5), id: \.self) { moment in
                                let row = Moment(
                                    when: LifeCalendar.format(moment.day, "EEE d MMM"),
                                    text: moment.text)
                                if let address = moment.page {
                                    NavigationLink(value: LifeRoute.page(address)) { row }
                                        .buttonStyle(.plain)
                                } else {
                                    row
                                }
                            }
                            if let together = page.together, together.days > 0 {
                                Text(
                                    "\(together.days) days together since \(LifeCalendar.format(together.since, "MMMM"))"
                                )
                                .font(.caption).foregroundStyle(.ariTertiary)
                            }
                        }
                    }
                    if !page.places.isEmpty { shared(page.places) }
                } else if let problem {
                    LifeQuiet(text: problem)
                } else {
                    ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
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
        #if os(iOS)
            .contactCard(for: $card)
        #endif
        .task {
            do {
                let page = try await people?.page(id)
                for place in page?.places ?? [] {
                    if let id = place.placeID { _ = try? await places?.page(id) }
                }
                #if DEBUG
                    if LifeStills.screen == "card", let found = page?.card, let uid = found.uid {
                        card = ContactMatch.Facts(
                            id: uid.rawValue, names: [found.name],
                            phones: found.orderedPhones, emails: found.orderedEmails)
                    }
                #endif
            } catch {
                problem =
                    "Couldn't open their page: \((error as? ItoProblem)?.title ?? "your server didn't answer.")"
            }
        }
    }

    private func header(_ person: PersonSummary, _ page: PersonPage?) -> some View {
        HStack(spacing: 16) {
            PersonPhoto(
                name: person.name, photo: page?.card?.photo ?? person.photo, side: 84,
                card: page?.card?.uid ?? person.contact)
            VStack(alignment: .leading, spacing: 4) {
                Text(person.name).font(.ariTitle).foregroundStyle(.ariText)
                    .accessibilityAddTraits(.isHeader)
                Text(LifeReading.role(person)).font(.subheadline).foregroundStyle(.ariSecondary)
                if let found = page?.card, let uid = found.uid {
                    Button {
                        card = ContactMatch.Facts(
                            id: uid.rawValue, names: [found.name],
                            phones: found.orderedPhones, emails: found.orderedEmails)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "person.text.rectangle")
                            Text("Contact card")
                            Image(systemName: "chevron.right").font(.caption2)
                        }
                        .font(.footnote)
                        .foregroundStyle(.ariTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func coming(_ person: PersonSummary) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(person.comingUp, id: \.self) { item in
                    let soon = LifeReading.soon(item, today: finder.today)
                    HStack(spacing: 6) {
                        if soon { Circle().fill(lampColor).frame(width: 6, height: 6) }
                        Text(LifeReading.comingUp(item, today: finder.today, name: person.name))
                            .font(.footnote)
                            .foregroundStyle(soon ? Color.ariText : .ariSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.ariSurface, in: Capsule())
                }
            }
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
        .contentMargins(.horizontal, 20)
    }

    @ViewBuilder
    private func shared(_ shared: [SharedPlace]) -> some View {
        let known = shared.compactMap { item in item.placeID.flatMap { places?.pages[$0]?.place } }
        VStack(alignment: .leading, spacing: 10) {
            SectionHead(text: "Places you share")
            if !known.isEmpty {
                MapCard(
                    scene: MapScene(
                        region: .around(
                            known.map(CLLocationCoordinate2D.init), pad: 2.2, least: 0.02)!,
                        glows: known.map {
                            MapScene.Glow(id: $0.id.rawValue, coordinate: .init($0), weight: 0.8)
                        },
                        labels: known.map { MapScene.Label(text: $0.title, coordinate: .init($0)) }),
                    height: 124)
            }
            HStack(spacing: 8) {
                ForEach(shared, id: \.self) { item in
                    if let id = item.placeID {
                        NavigationLink(value: LifeRoute.place(id)) { Chip(text: item.title) }
                            .buttonStyle(.plain)
                    } else if let page = item.page {
                        NavigationLink(value: LifeRoute.page(page)) { Chip(text: item.title) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Call, Message, FaceTime, Email, Directions: quiet, one tap each, and iOS does the rest. A way
/// there's nothing for is dimmed, never hidden, so the row stays put.
private struct ReachRow: View {
    let card: ContactCard?

    var body: some View {
        let actions = ReachLinks.actions(
            phones: card?.orderedPhones ?? [], emails: card?.orderedEmails ?? [],
            address: card?.addresses.first?.line)
        HStack(spacing: 0) {
            ForEach(actions, id: \.action) { item in
                let label = VStack(spacing: 5) {
                    Image(systemName: item.action.symbol)
                        .font(.system(size: 14))
                        .foregroundStyle(.ariSecondary)
                        .frame(width: 38, height: 38)
                        .background(Color.ariField, in: Circle())
                    Text(item.action.title).font(.caption2).foregroundStyle(.ariTertiary)
                }
                .frame(maxWidth: .infinity)
                if let url = item.url {
                    Link(destination: url) { label }
                } else {
                    label.opacity(0.35).accessibilityHint("Not on their card")
                }
            }
        }
    }
}

// MARK: - People's Contacts

/// How People reaches your contacts: the cards on your box over iCloud, this phone's Contacts for
/// opening a card, and the people Kumo isn't sure about.
struct ContactsSettingsView: View {
    @Environment(LifePeople.self) private var people: LifePeople?
    @Environment(UnderstandingYou.self) private var understanding: UnderstandingYou?
    @State private var status = CNContactStore.authorizationStatus(for: .contacts)

    var body: some View {
        let unsure = (understanding?.open ?? []).filter {
            $0.kind == .contact && $0.contact != nil
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                LifeTitle(title: "Contacts", subtitle: "How \(LeadName.current) knows who's who")
                if let all = people?.people {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHead(text: "On your box")
                        Text(
                            "\(all.linked) of \(all.count) people are linked to a card in your iCloud Contacts."
                        )
                        .font(.ariBody).foregroundStyle(.ariText)
                        HoursDots(
                            fraction: Double(all.linked) / Double(max(all.count, 1)), count: 12)
                        Text(
                            "Your box reads your iCloud Contacts with the iCloud connection, and links the ones it's sure of on its own. Nothing in Contacts changes without asking."
                        )
                        .font(.footnote).foregroundStyle(.ariTertiary)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SectionHead(text: "On this iPhone")
                    Text(phoneWords).font(.ariBody).foregroundStyle(.ariText)
                    Text(
                        "Contact card opens Apple's own card for someone, found once by their number, address and name."
                    )
                    .font(.footnote).foregroundStyle(.ariTertiary)
                    if status == .notDetermined {
                        Button("Allow Contacts") {
                            Task {
                                _ = try? await CNContactStore().requestAccess(for: .contacts)
                                status = CNContactStore.authorizationStatus(for: .contacts)
                            }
                        }
                        .buttonStyle(.borderedProminent).tint(.ariBone).foregroundStyle(
                            .ariBackground)
                    } else if status == .denied || status == .restricted {
                        #if os(iOS)
                            Button("Open iOS Settings", action: PlacesAsk.openSettings)
                                .buttonStyle(.bordered).tint(.ariText)
                        #endif
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SectionHead(text: "People I'm not sure about")
                    Text(
                        unsure.isEmpty
                            ? "None right now. I only ask when two cards could fit."
                            : "\(unsure.count) waiting in Getting to know you, behind \(LeadName.current) on the Desk."
                    )
                    .font(.ariBody).foregroundStyle(.ariText)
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
        .task { await understanding?.refresh() }
    }

    private var phoneWords: String {
        switch status {
        case .authorized, .limited: "Ito can open your contacts' cards."
        case .denied, .restricted:
            "Ito can't see this phone's contacts, so Contact card can't open."
        default: "Ito hasn't asked for this phone's contacts yet."
        }
    }
}
