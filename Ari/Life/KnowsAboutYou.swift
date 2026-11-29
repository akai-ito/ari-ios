import AriKit
import MapKit
import SwiftUI

/// What tapping Kumo on the Desk opens: what Kumo knows about you, in its own words to you.
/// Portrait, How to help you, your tastes and what it learnt lately, then Getting to know you. A
/// tap on a line puts it right, through Kumo; everything Kumo keeps is one tap further.
struct KnowsAboutYouPage: View {
    let session: Session
    let mood: FaceMood

    @Environment(UnderstandingYou.self) private var understanding: UnderstandingYou?
    /// Life is hidden to show Ito to someone: what Kumo knows stays out of sight.
    @Environment(\.hidesYou) private var hidesYou
    @Environment(LifeSummaries.self) private var summaries: LifeSummaries?
    @State private var correcting: Correction?

    var body: some View {
        ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    header
                    OfflineLine()
                    if hidesYou {
                        LifeQuiet(
                            text:
                                "Life is hidden on this iPhone, and what I know about you with it.")
                    } else if let about = summaries?.aboutYou {
                        known(about)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    knowYou
                    if !hidesYou { everything }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .frame(maxWidth: Rhythm.column, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(.ariBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $correcting) {
            PutItRight(correction: $0)
                .presentationDetents([.height(320)])
                .presentationBackground(.ariSurface)
                .presentationDragIndicator(.visible)
        }
        .task { await understanding?.refresh() }
        .task { await summaries?.refreshAboutYou() }
    }

    private var everything: some View {
        NavigationLink(value: DeskRoute.everything) {
            HStack(spacing: 4) {
                Text("Everything I keep")
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(.footnote)
            .foregroundStyle(.ariTertiary)
        }
        .buttonStyle(.plain)
        .padding(.top, 10)
    }

    private var header: some View {
        HStack(spacing: 14) {
            KumoFace(mood: mood, size: 52, still: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("What I know about you")
                    .font(.ariHeading).foregroundStyle(.ariText)
                    .accessibilityAddTraits(.isHeader)
                Text("Yours to read. Tap a line to put it right.")
                    .font(.caption).foregroundStyle(.ariTertiary)
            }
        }
    }

    @ViewBuilder
    private func known(_ about: AboutYou) -> some View {
        if let portrait = about.portrait {
            SectionHead(text: "Portrait")
            Button {
                correcting = Correction(line: portrait.text, page: portrait.address)
            } label: {
                Text(portrait.text)
                    .font(.ariBody)
                    .foregroundStyle(.ariText)
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        if let helping = about.helping {
            SectionHead(text: "How to help you")
            VStack(alignment: .leading, spacing: 7) {
                ForEach(helping.lines, id: \.self) { line in
                    Button {
                        correcting = Correction(line: line, page: helping.address)
                    } label: {
                        KnownLine(text: line)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if !about.tastes.isEmpty {
            SectionHead(text: "Your tastes")
            WrappingStack(spacing: 7) {
                ForEach(about.tastes, id: \.self) { taste in
                    Button {
                        correcting = Correction(line: taste.text, page: taste.address)
                    } label: {
                        Text(taste.text)
                            .font(.footnote)
                            .foregroundStyle(.ariText)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .overlay { Capsule().stroke(Color.ariLine, lineWidth: 1) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if !about.learnt.isEmpty {
            SectionHead(text: "Lately I learnt")
            VStack(alignment: .leading, spacing: 7) {
                ForEach(about.learnt.prefix(3)) { line in
                    Button {
                        correcting = Correction(line: line.text, page: line.address)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Circle().fill(Color.ariBone).frame(width: 4, height: 4).offset(y: -3)
                            Text(line.text)
                                .font(.system(.subheadline, design: .serif))
                                .foregroundStyle(.ariText)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Text(Self.when(line.at)).font(.caption).foregroundStyle(.ariTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if about.portrait == nil, about.helping == nil, about.learnt.isEmpty {
            LifeQuiet(
                text: "I'm only starting to learn about you. What I learn shows here, in my words.")
        }
    }

    private var knowYou: some View {
        let open = understanding?.current?.questions.count ?? summaries?.aboutYou?.toAsk ?? 0
        let tracks = understanding?.current?.tracks ?? summaries?.aboutYou?.tracks ?? []
        return VStack(alignment: .leading, spacing: 11) {
            NavigationLink(value: DeskRoute.knowYou) {
                HStack {
                    SectionHead(
                        text: open > 0
                            ? "Getting to know you · \(open) to ask" : "Getting to know you")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
                        .foregroundStyle(.ariTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            ForEach(tracks) { track in
                NavigationLink(value: DeskRoute.track(track.id)) { TrackRow(track: track) }
                    .buttonStyle(.plain)
            }
        }
    }

    static func when(_ time: Timestamp) -> String {
        let today = LifeCalendar.day(DeskClock.now())
        let day = LifeCalendar.day(time.date)
        let ago = LifeCalendar.distance(from: day, to: today)
        return ago <= 0
            ? "today"
            : ago < 7 ? LifeCalendar.format(day, "EEE") : LifeCalendar.format(day, "d MMM")
    }
}

/// A line to put right, and the page it's from.
private struct Correction: Identifiable {
    let line: String
    let page: PageAddress
    var id: String { "\(page.rawValue) \(line)" }
}

/// Putting a line right: you say what's wrong, and Kumo changes what it keeps.
private struct PutItRight: View {
    let correction: Correction
    private var line: String { correction.line }

    @Environment(\.askKumo) private var askKumo
    @Environment(\.dismiss) private var dismiss
    @State private var words = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Put it right").font(.ariHeading).foregroundStyle(.ariText)
            Text("“\(line)”")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(.ariSecondary)
                .lineLimit(3)
            TextField("What's wrong, or what's true instead", text: $words, axis: .vertical)
                .focused($focused)
                .lineLimit(2...4)
                .padding(12)
                .background(
                    Color.ariField, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack {
                Spacer()
                Button("Send to \(LeadName.current)") {
                    askKumo?(
                        "You keep this about me in \(correction.page.rawValue): “\(line)”. That's not right: \(words)"
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(.ariBone)
                .foregroundStyle(.ariBackground)
                .disabled(
                    words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || askKumo == nil)
            }
        }
        .padding(22)
        .onAppear { focused = true }
    }
}

// MARK: - Kumo on the map: places Kumo can't name yet

/// The places Kumo can't name yet, as a deck: Kumo stands on the spot and asks what it was.
struct PlaceQuestionDeck: View {
    let questions: [Question]
    let ownWords: (Question) -> Void

    @Environment(UnderstandingYou.self) private var understanding: UnderstandingYou?
    @Environment(LifePlaces.self) private var places: LifePlaces?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHead(text: "Places I can't name yet · \(questions.count)")
            if let filed = filedLately {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "checkmark").font(.caption.weight(.bold))
                    Text(filed).font(.system(.footnote, design: .serif))
                }
                .foregroundStyle(.ariSecondary)
            }
            Deck(count: questions.count) { index in
                let question = questions[index]
                PlaceQuestionCard(
                    question: question, index: index, count: questions.count,
                    confirming: understanding?.confirming[question.id]?.words,
                    unsent: understanding?.unsent[question.id],
                    answer: { reply in understanding?.send(question.id, reply) },
                    ownWords: { ownWords(question) },
                    notAPlace: {
                        guard let place = question.place?.place, let places else { return }
                        understanding?.handled(question.id, saying: "Not a place") {
                            () throws(RequestError) in
                            guard await places.notAPlace(place) else {
                                throw RequestError.network(.cannotConnectToHost)
                            }
                        }
                    },
                    skip: { understanding?.setAside(question.id) })
            }
            Text("Swipe for the next one. No rush: I'll ask in passing too, one at a time.")
                .font(.footnote)
                .foregroundStyle(.ariTertiary)
        }
    }

    /// What Kumo took from the place you named last, within the hour.
    private var filedLately: String? {
        let hour = Date.now.addingTimeInterval(-3600)
        return understanding?.settled.first {
            $0.kind == .place && $0.changedAt.date > hour && $0.filed != nil
        }?.filed
    }
}

private struct PlaceQuestionCard: View {
    let question: Question
    let index: Int
    let count: Int
    /// What you just answered, while the card confirms it.
    let confirming: String?
    /// Why your last answer didn't get through.
    let unsent: RequestError?
    let answer: (QuestionReply) -> Void
    let ownWords: () -> Void
    let notAPlace: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .top) {
                if let ask = question.place {
                    let spot = CLLocationCoordinate2D(
                        latitude: ask.latitude, longitude: ask.longitude)
                    LifeMapView(
                        scene: MapScene(
                            region: MKCoordinateRegion(
                                center: .init(
                                    latitude: ask.latitude + 0.0012, longitude: ask.longitude),
                                span: .init(latitudeDelta: 0.008, longitudeDelta: 0.012)),
                            glows: [
                                MapScene.Glow(id: ask.place.rawValue, coordinate: spot, weight: 0.5)
                            ],
                            kumo: spot, kumoMood: .bright, kumoSize: 62),
                        interactive: false)
                }
                SpeechLine(text: question.missing)
                    .padding(.top, 16)
                    .padding(.horizontal, 16)
            }
            .frame(height: 236)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 14) {
                if let ask = question.place {
                    Text(Self.when(ask)).font(.caption).foregroundStyle(.ariTertiary)
                }
                if let confirming {
                    Confirmed(words: confirming)
                } else {
                    if let unsent { UnsentLine(error: unsent) }
                    WrappingStack(spacing: 8) {
                        ForEach(question.options, id: \.self) { option in
                            Button {
                                answer(QuestionReply(picked: [option]))
                            } label: {
                                Chip(text: option)
                            }
                            .buttonStyle(.plain)
                        }
                        Button(action: ownWords) { Chip(text: "Something else…") }
                            .buttonStyle(.plain)
                    }
                    DeckFoot(
                        ways: [("Not a place", notAPlace), ("Skip", skip)], index: index,
                        count: count)
                }
            }
            .animation(.smooth(duration: 0.25), value: confirming)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color.ariSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// "Last Tuesday · 19:40 to 21:40 · off Dalry Road".
    static func when(_ ask: PlaceAsk) -> String {
        let today = LifeCalendar.day(DeskClock.now())
        let day = LifeCalendar.day(ask.arrivedAt.date)
        let ago = LifeCalendar.distance(from: day, to: today)
        let name =
            ago == 0
            ? "Today"
            : ago == 1
                ? "Yesterday"
                : ago < 7
                    ? LifeCalendar.format(day, "EEEE")
                    : ago < 14
                        ? "Last \(LifeCalendar.format(day, "EEEE"))"
                        : LifeCalendar.format(day, "d MMMM")
        let times =
            ask.departedAt.map {
                "\(LifeCalendar.clock(ask.arrivedAt)) to \(LifeCalendar.clock($0))"
            }
            ?? "since \(LifeCalendar.clock(ask.arrivedAt))"
        let near =
            ask.street.map {
                "off \($0.replacingOccurrences(of: #"^\d+\s+"#, with: "", options: .regularExpression))"
            }
            ?? ask.appleName
        return [name, times, near].compactMap(\.self).joined(separator: " · ")
    }
}

// MARK: - People Kumo isn't sure about

/// "Is this Omar from your contacts?": a deck of the people Kumo couldn't link on its own, each
/// with the cards that could be them.
struct ContactQuestionDeck: View {
    let questions: [Question]

    @Environment(UnderstandingYou.self) private var understanding: UnderstandingYou?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHead(text: "People I'm not sure about · \(questions.count)")
            Deck(count: questions.count) { index in
                let question = questions[index]
                ContactQuestionCard(
                    question: question, index: index, count: questions.count,
                    confirming: understanding?.confirming[question.id]?.words,
                    unsent: understanding?.unsent[question.id]
                ) { reply, words in
                    if let reply {
                        understanding?.send(question.id, reply, saying: words)
                    } else {
                        understanding?.setAside(question.id)
                    }
                }
            }
            Text("I link the ones I'm sure of on my own. I only ask when two could fit.")
                .font(.footnote)
                .foregroundStyle(.ariTertiary)
        }
    }
}

private struct ContactQuestionCard: View {
    let question: Question
    let index: Int
    let count: Int
    let confirming: String?
    let unsent: RequestError?
    /// An answer and what it says, or `nil` to skip.
    let answer: (QuestionReply?, String?) -> Void

    var body: some View {
        let contact = question.contact
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .top) {
                MentionsBackdrop(words: Self.words(question.understood))
                KumoOnMap(size: 62, mood: .bright).padding(.top, 96)
                SpeechLine(
                    text: question.missing.isEmpty
                        ? "Is this \(contact?.name ?? "them") from your contacts?"
                        : question.missing
                )
                .padding(.top, 16)
                .padding(.horizontal, 16)
            }
            .frame(height: 196)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous))
            VStack(alignment: .leading, spacing: 12) {
                if !question.understood.isEmpty {
                    Text(question.understood).font(.caption).foregroundStyle(.ariTertiary)
                }
                if let confirming {
                    Confirmed(words: confirming)
                } else {
                    if let unsent { UnsentLine(error: unsent) }
                    HStack(spacing: 10) {
                        ForEach(contact?.candidates ?? [], id: \.uid) { candidate in
                            Button {
                                answer(
                                    QuestionReply(picked: [candidate.uid.rawValue]), candidate.name)
                            } label: {
                                CandidateCard(candidate: candidate)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    DeckFoot(
                        ways: [
                            ("Neither", { answer(QuestionReply(noneFit: true), "Neither") }),
                            (
                                "Not in my contacts",
                                { answer(QuestionReply(notInContacts: true), nil) }
                            ),
                            ("Skip", { answer(nil, nil) }),
                        ], index: index, count: count)
                }
            }
            .animation(.smooth(duration: 0.25), value: confirming)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Color.ariSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// The words Kumo heard the name with, from "Mentioned 14 times: five-a-side, Orrin's, Lisbon.".
    static func words(_ understood: String) -> [String] {
        guard let colon = understood.firstIndex(of: ":") else { return [] }
        return understood[understood.index(after: colon)...]
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }
            .filter { !$0.isEmpty }
    }
}

/// Where Kumo met the name: the words it was said with, faint, in a field of dots.
private struct MentionsBackdrop: View {
    let words: [String]
    private static let spots: [(CGFloat, CGFloat)] = [
        (0.16, 0.5), (0.82, 0.46), (0.2, 0.83), (0.8, 0.82), (0.5, 0.97),
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.ariField
                Dots(step: 7, size: 0.22).opacity(0.18)
                    .frame(width: geometry.size.width * 1.6, height: geometry.size.width * 1.6)
                ForEach(Array(words.prefix(5).enumerated()), id: \.offset) { index, word in
                    Text(word)
                        .font(.system(.footnote, design: .serif).italic())
                        .foregroundStyle(.ariSecondary.opacity(0.7))
                        .position(
                            x: geometry.size.width * Self.spots[index].0,
                            y: geometry.size.height * Self.spots[index].1)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct CandidateCard: View {
    let candidate: ContactCandidate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PersonPhoto(name: candidate.name, photo: candidate.photo, side: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.ariText)
                    .lineLimit(1)
                Text(
                    candidate.hint.replacingOccurrences(
                        of: " · ", with: "\n", options: [], range: nil)
                )
                .font(.caption).foregroundStyle(.ariTertiary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ariField, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(
                Color.ariLine, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("This is them")
    }
}

// MARK: - Answered at once

/// What a card shows the moment you answer: a tick and your words, before it moves on.
struct Confirmed: View {
    let words: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.ariBone)
            VStack(alignment: .leading, spacing: 3) {
                Text(words.isEmpty ? "Got it" : words)
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(.ariText)
                    .lineLimit(2)
                Text("Got it, thank you. On to the next.")
                    .font(.footnote)
                    .foregroundStyle(.ariTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .leading)))
        .accessibilityElement(children: .combine)
        .sensoryFeedback(.success, trigger: words)
    }
}

/// Why an answer didn't get through, over the question asking again.
struct UnsentLine: View {
    let error: RequestError

    var body: some View {
        Text("Couldn't send that: \(error.plainWords) Try again.")
            .font(.footnote)
            .foregroundStyle(.ariSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - A deck of cards

/// Cards side by side, one at a time, the next waiting at the edge.
private struct Deck<Card: View>: View {
    let count: Int
    @ViewBuilder let card: (Int) -> Card

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(0..<count, id: \.self) { index in
                    card(index).containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .contentMargins(.trailing, count > 1 ? 34 : 0)
        .padding(.trailing, count > 1 ? -20 : 0)
    }
}

/// The gentle ways out of a card, and where it is in the deck.
private struct DeckFoot: View {
    let ways: [(String, () -> Void)]
    let index: Int
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(ways.enumerated()), id: \.offset) { i, way in
                if i > 0 { Text("·").foregroundStyle(.ariTertiary) }
                Button(way.0, action: way.1).font(.footnote).foregroundStyle(.ariTertiary)
                    .buttonStyle(.plain)
            }
            Spacer()
            if count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<min(count, 6), id: \.self) { i in
                        Circle().fill(i == index ? Color.ariBone : Color.ariLine).frame(
                            width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
        }
    }
}
