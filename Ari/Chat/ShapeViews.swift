import AriKit
import MapKit
import SwiftUI

/// An `ari:` block in a reply, drawn as what it is: a place, a table, picks, a number, an event, a
/// thing in motion, a page Kumo made, a person, a file or a Desk card.
struct ShapeView: View {
    let shape: ReplyShape

    var body: some View {
        switch shape {
        case .place(let place): PlaceShape(place: place)
        case .choices(let choices): ChoicesShape(options: choices.options)
        case .images(let images): ImagesShape(images: images.images)
        case .motion(let line): MotionShape(id: line.motion)
        case .picks(let picks): PicksShape(picks: picks)
        case .table(let table): TableShape(table: table)
        case .number(let number): NumberShape(number: number)
        case .event(let event): EventShape(event: event)
        case .desk(let item): DeskShape(card: item.card)
        case .person(let person): LinkShape(symbol: "person", title: person.page, link: person.page)
        case .made(let made): MadeShape(id: made.made)
        case .file(let file):
            LinkShape(symbol: "doc", title: "File, version \(file.version)", link: nil)
        }
    }
}

/// While Kumo writes a block: a quiet card the size of a small one, so nothing jumps when it lands.
struct ShapePlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.ariSurface.opacity(0.6))
            .frame(height: 64)
    }
}

/// A card's frame: a thin outline with room inside.
private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.ariLine))
    }
}

private struct PlaceShape: View {
    let place: ReplyShape.Place

    var body: some View {
        Card {
            if let lat = place.lat, let lon = place.lon {
                let at = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                Map(
                    initialPosition: .region(
                        MKCoordinateRegion(
                            center: at, latitudinalMeters: 600, longitudinalMeters: 600)),
                    interactionModes: []
                ) {
                    Marker(place.name, coordinate: at)
                }
                .frame(height: 140)
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
            }
            Text(place.name).font(.headline).foregroundStyle(.ariText)
            if let address = place.address {
                Text(address).font(.footnote).foregroundStyle(.ariSecondary)
            }
            if let note = place.note { Text(note).font(.footnote).foregroundStyle(.ariSecondary) }
            if let url = place.url {
                Link("Open", destination: url).font(.footnote.weight(.semibold))
            }
        }
    }
}

private struct ChoicesShape: View {
    let options: [String]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(options, id: \.self) { option in
                Text(option)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .overlay(Capsule().strokeBorder(.ariLine))
            }
        }
    }
}

private struct ImagesShape: View {
    let images: [Photo]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(images, id: \.attachment) { photo in
                    AttachmentImage(id: photo.attachment)
                        .frame(width: 180, height: 130)
                        .clipShape(.rect(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel(photo.alt)
                }
            }
        }
    }
}

private struct MotionShape: View {
    let id: String
    @Environment(Store.self) private var store

    var body: some View {
        if let motion = store.motions[id] {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.ariTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(motion.title).font(.subheadline.weight(.semibold)).foregroundStyle(
                        .ariText)
                    Text(motion.summary).font(.footnote).foregroundStyle(.ariSecondary).lineLimit(2)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct PicksShape: View {
    let picks: ReplyShape.Picks

    var body: some View {
        Card {
            if let title = picks.title { Text(title).font(.headline).foregroundStyle(.ariText) }
            ForEach(Array(picks.picks.enumerated()), id: \.offset) { index, pick in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)").font(.footnote.monospacedDigit()).foregroundStyle(
                        .ariTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pick.name).font(.subheadline.weight(.semibold)).foregroundStyle(
                            .ariText)
                        if let detail = pick.detail {
                            Text(detail).font(.footnote).foregroundStyle(.ariSecondary)
                        }
                        Text(pick.why).font(.footnote).foregroundStyle(.ariSecondary)
                    }
                }
            }
        }
    }
}

private struct TableShape: View {
    let table: ReplyShape.Table

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("")
                    ForEach(table.columns, id: \.self) { column in
                        Text(column).font(.caption.weight(.semibold)).foregroundStyle(.ariTertiary)
                    }
                }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.name).font(.subheadline.weight(.semibold)).foregroundStyle(
                                .ariText)
                            if let verdict = row.verdict {
                                Text(verdict.label).font(.caption2).foregroundStyle(.ariSecondary)
                            }
                        }
                        ForEach(Array(row.values.enumerated()), id: \.offset) { _, value in
                            Text(value).font(.subheadline).foregroundStyle(.ariSecondary)
                        }
                    }
                }
            }
            .padding(14)
        }
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.ariLine))
    }
}

private struct NumberShape: View {
    let number: ReplyShape.KeyNumber

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(number.value).font(.system(.largeTitle, design: .serif)).foregroundStyle(.ariText)
            Text(number.label).font(.footnote.weight(.semibold)).foregroundStyle(.ariSecondary)
            if let context = number.context {
                Text(context).font(.footnote).foregroundStyle(.ariTertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct EventShape: View {
    let event: ReplyShape.CalendarEvent

    var body: some View {
        Card {
            HStack(spacing: 12) {
                VStack(spacing: 0) {
                    Text(event.start, format: .dateTime.month(.abbreviated)).font(
                        .caption2.weight(.semibold))
                    Text(event.start, format: .dateTime.day()).font(.title3.weight(.semibold))
                }
                .foregroundStyle(.ariText)
                .frame(width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ariText)
                    Text(
                        event.allDay
                            ? "All day" : event.start.formatted(date: .omitted, time: .shortened)
                    )
                    .font(.footnote).foregroundStyle(.ariSecondary)
                    if let place = event.place {
                        Text(place).font(.footnote).foregroundStyle(.ariTertiary)
                    }
                }
                Spacer()
                if event.onCalendar {
                    Image(systemName: "checkmark.circle").foregroundStyle(.ariTertiary)
                }
            }
        }
    }
}

private struct DeskShape: View {
    let card: String
    @Environment(Store.self) private var store

    var body: some View {
        if let found = store.cards[card] {
            Card {
                Text(found.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ariText)
                if let text = found.text {
                    Text(text).font(.footnote).foregroundStyle(.ariSecondary)
                }
                Text("On your Desk").font(.caption).foregroundStyle(.ariTertiary)
            }
        }
    }
}

private struct MadeShape: View {
    let id: String
    @Environment(Store.self) private var store

    var body: some View {
        if let made = store.made[id] {
            Card {
                Text(made.title).font(.headline).foregroundStyle(.ariText)
                Text(made.summary).font(.footnote).foregroundStyle(.ariSecondary).lineLimit(3)
            }
        }
    }
}

private struct LinkShape: View {
    let symbol: String
    let title: String
    let link: String?

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline)
            .foregroundStyle(.ariSecondary)
    }
}

/// An attachment's picture, read from the server off the main thread and kept while Ito runs.
struct AttachmentImage: View {
    let id: String
    @Environment(Sync.self) private var sync
    @State private var image: Image?

    var body: some View {
        ZStack {
            Rectangle().fill(.ariSurface)
            if let image { image.resizable().scaledToFill() }
        }
        .task(id: id) { image = await Pictures.image(id, from: sync.ito) }
    }
}
