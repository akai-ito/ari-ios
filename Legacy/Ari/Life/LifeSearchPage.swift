import AriKit
import MapKit
import SwiftUI

/// Searching your life: the sections step aside, and the answer takes the page. Kumo first, then
/// the day, the place, the people, what's going on, pages Kumo made and messages.
struct LifeSearchPage: View {
    @Environment(LifeSearch.self) private var search: LifeSearch?
    @Environment(LifeFinder.self) private var finder
    @Environment(\.openInChat) private var openInChat
    @Environment(\.openThread) private var openThread
    @Environment(\.motionOpener) private var opener
    @State private var made: MadeID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LifeSearchField()
                switch search?.state ?? .unavailable {
                case .idle:
                    LifeQuiet(
                        text:
                            "Ask about a day, a place or someone: “dinner with Omar”, “when was I last in Lisbon”."
                    )
                case .searching:
                    ProgressView().tint(.ariSecondary).frame(maxWidth: .infinity).padding(.top, 30)
                case .unavailable:
                    LifeQuiet(text: "Your server can't search yet: it needs its update.")
                case .failed(let error):
                    LifeQuiet(text: "Couldn't search: \(error.plainWords)")
                case .found(let found):
                    if found.isEmpty {
                        LifeQuiet(text: "Nothing I can find for that.")
                    } else {
                        results(found)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 120)
            .frame(maxWidth: Rhythm.column, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ariBackground)
        .fullScreenCover(item: $made) { MadePageView(id: $0) }
    }

    /// "A friend · last seen Friday".
    static func seen(_ person: PersonSummary, today: String) -> String {
        let circle = LifeReading.role(person).components(separatedBy: " · ").first ?? person.circle
        guard person.lastSeen != nil else { return circle }
        let when = LifeReading.lastSeen(person.lastSeen, today: today).components(
            separatedBy: " · ")[0]
        let relative = ["This", "Today", "Tonight", "Yesterday", "Not"].contains {
            when.hasPrefix($0)
        }
        return "\(circle) · last seen \(relative ? when.lowercased() : when)"
    }

    @ViewBuilder
    private func results(_ found: SearchAnswer) -> some View {
        if let answer = found.answer {
            KumoSays(mood: .bright, text: answer, size: 36)
        }
        if let day = found.days.first {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: "The day")
                dayCard(day)
                if found.days.count > 1 {
                    let others = found.days.dropFirst().map {
                        LifeCalendar.format($0.day, "d MMMM")
                    }
                    Button {
                        open(found.days[1].day)
                    } label: {
                        Text(
                            "And \(Self.times(others.count)) before: \(others.joined(separator: ", "))."
                        )
                        .font(.caption)
                        .foregroundStyle(.ariTertiary)
                        .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if let place = found.places.first {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: found.places.count > 1 ? "The places" : "The place")
                NavigationLink(value: LifeRoute.place(place.id)) { placeCard(place) }
                    .buttonStyle(.plain)
                ForEach(found.places.dropFirst()) { other in
                    NavigationLink(value: LifeRoute.place(other.id)) {
                        PlaceRow(place: other, most: place.hours)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if !found.people.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: "The people")
                ForEach(found.people) { person in
                    NavigationLink(value: LifeRoute.person(person.id)) { personRow(person) }
                        .buttonStyle(.plain)
                }
            }
        }
        if !found.goingOn.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: "Going on")
                ForEach(found.goingOn) { thread in
                    if let motion = thread.motion {
                        Button {
                            opener.open?(motion, "found \(motion.rawValue)")
                        } label: {
                            line(thread.title, thread.status ?? thread.line)
                        }
                        .buttonStyle(.plain)
                    } else if let page = thread.page {
                        NavigationLink(value: LifeRoute.page(page)) {
                            line(thread.title, thread.status ?? thread.line)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        if !found.made.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: "Made for you")
                ForEach(found.made) { page in
                    Button {
                        made = page.id
                    } label: {
                        line(page.title, page.summary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if !found.messages.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHead(text: "In your chats")
                ForEach(found.messages, id: \.message) { message in
                    Button {
                        if let thread = message.thread {
                            openThread?(thread)
                        } else {
                            openInChat?(message.position)
                        }
                    } label: {
                        Moment(
                            when: LifeCalendar.format(message.at.date, "d MMM"),
                            text: (message.yours ? "You: " : "") + message.excerpt)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func open(_ day: String) {
        withAnimation(.smooth(duration: 0.3)) {
            finder.day = day
            finder.zoom = .day
            finder.section = .days
            finder.searching = false
        }
    }

    private func dayCard(_ day: SearchDay) -> some View {
        Button {
            open(day.day)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(LifeCalendar.format(day.day, "EEEE d MMMM"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.ariText)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.ariTertiary)
                }
                if let thread = day.thread { DayStrip(stops: DayStrip.hours(thread)) }
                Text(day.gist ?? day.excerpt)
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(.ariSecondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .background(
                Color.ariSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func placeCard(_ place: Place) -> some View {
        let point = CLLocationCoordinate2D(place)
        return MapCard(
            scene: MapScene(
                region: MKCoordinateRegion(
                    center: point, span: .init(latitudeDelta: 0.02, longitudeDelta: 0.03)),
                glows: [MapScene.Glow(id: place.id.rawValue, coordinate: point, weight: 0.6)],
                labels: [
                    MapScene.Label(
                        text: [place.title, place.locality].compactMap(\.self).joined(
                            separator: " · "),
                        coordinate: point, below: false, strong: true)
                ],
                selected: point),
            height: 150)
    }

    private func personRow(_ person: PersonSummary) -> some View {
        HStack(spacing: 12) {
            PersonPhoto(name: person.name, photo: person.photo, side: 42, card: person.contact)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.ariName).foregroundStyle(.ariText)
                Text(Self.seen(person, today: finder.today))
                    .font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.ariTertiary)
        }
        .contentShape(Rectangle())
    }

    private func line(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.ariName).foregroundStyle(.ariText)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private static func times(_ count: Int) -> String {
        switch count {
        case 1: "once"
        case 2: "twice"
        default: "\(count) times"
        }
    }
}
