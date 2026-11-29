#if DEBUG
    import SwiftUI
    import UIKit

    /// Stills for covers on pages Kumo made that have no photo: four directions, each on the Made
    /// grid among photo covers and on a page's header. `ARI_COVERS=<direction>-<grid|page>` opens
    /// one without a server, and `ARI_COVERS_PHOTOS` names a folder holding `lisbon.jpg`,
    /// `kyoto.jpg` and `walk.jpg` for the photo covers. The pages and people are made up.
    enum CoversSketch: String {
        case typeGrid = "type-grid"
        case typePage = "type-page"
        case halftoneGrid = "halftone-grid"
        case halftonePage = "halftone-page"
        case kumoGrid = "kumo-grid"
        case kumoPage = "kumo-page"
        case peekGrid = "peek-grid"
        case peekPage = "peek-page"

        static let current = ProcessInfo.processInfo.environment["ARI_COVERS"].flatMap(
            Self.init(rawValue:))

        var direction: CoverDirection {
            switch self {
            case .typeGrid, .typePage: .type
            case .halftoneGrid, .halftonePage: .halftone
            case .kumoGrid, .kumoPage: .kumo
            case .peekGrid, .peekPage: .peek
            }
        }

        var isPage: Bool { rawValue.hasSuffix("-page") }
    }

    enum CoverDirection {
        /// One word from the title, set big in New York, cropped by the edge, with a lamp full stop.
        case type
        /// A halftone picture of what it's about, in Kumo's dots.
        case halftone
        /// Kumo, small, with a prop that hints at the page.
        case kumo
        /// The page itself on a paper card, peeking up: its first lines.
        case peek
    }

    // MARK: - Samples

    enum CoverKind {
        case guide, list, comparison, menu, steps, document

        var title: String {
            switch self {
            case .guide: "Guide"
            case .list: "List"
            case .comparison: "Comparison"
            case .menu: "Menu"
            case .steps: "How-to"
            case .document: "Document"
            }
        }
    }

    /// A deep, quiet ground for a cover, warm or cool, with a light of the same hue.
    struct CoverTint {
        let ground: Color
        let light: Color

        static let clay = CoverTint(
            ground: Color(red: 0.30, green: 0.21, blue: 0.18),
            light: Color(red: 0.94, green: 0.76, blue: 0.64))
        static let sage = CoverTint(
            ground: Color(red: 0.19, green: 0.24, blue: 0.21),
            light: Color(red: 0.80, green: 0.87, blue: 0.77))
        static let dusk = CoverTint(
            ground: Color(red: 0.17, green: 0.20, blue: 0.27),
            light: Color(red: 0.77, green: 0.82, blue: 0.93))
        static let ochre = CoverTint(
            ground: Color(red: 0.30, green: 0.25, blue: 0.16),
            light: Color(red: 0.95, green: 0.85, blue: 0.62))
        static let plum = CoverTint(
            ground: Color(red: 0.25, green: 0.19, blue: 0.24),
            light: Color(red: 0.90, green: 0.78, blue: 0.87))
    }

    struct CoverSample: Identifiable {
        let id: String
        let title: String
        let kind: CoverKind
        let when: String
        var photo: String?
        /// The word a typographic cover is set from: Kumo would choose it when it makes the page.
        var word = ""
        var tint = CoverTint.clay

        /// The same page on the app's own surface.
        var plain: CoverSample {
            var page = self
            page.tint = CoverTint(ground: .ariSurface, light: .ariSecondary)
            return page
        }
    }

    enum CoverSamples {
        static let lisbon = CoverSample(
            id: "lisbon", title: "Lisbon for three", kind: .guide, when: "Wed 26 Nov",
            photo: "lisbon")
        static let quotes = CoverSample(
            id: "quotes", title: "Quotes to keep", kind: .list, when: "24 Nov", word: "Quotes",
            tint: .plum)
        static let shoes = CoverSample(
            id: "shoes", title: "Running shoes, side by side", kind: .comparison, when: "21 Nov",
            word: "Shoes", tint: .dusk)
        static let dinner = CoverSample(
            id: "dinner", title: "Dinner for Mira's parents", kind: .menu, when: "Sat 22 Nov",
            word: "Dinner", tint: .clay)
        static let kyoto = CoverSample(
            id: "kyoto", title: "Kyoto, slowly", kind: .guide, when: "17 Nov", photo: "kyoto")
        static let radiators = CoverSample(
            id: "radiators", title: "Bleeding the radiators", kind: .steps, when: "12 Nov",
            word: "Radiators", tint: .ochre)
        static let pentlands = CoverSample(
            id: "pentlands", title: "The Pentlands on Sunday", kind: .guide, when: "Sun 26 Oct",
            photo: "walk")
        static let letter = CoverSample(
            id: "letter", title: "Letter to the letting agent", kind: .document, when: "20 Oct",
            word: "Letter", tint: .sage)

        static let lately = [lisbon, quotes, shoes, dinner, kyoto, radiators]
        static let kept = [pentlands, letter]
    }

    // MARK: - Root

    struct CoversRoot: View {
        let sketch: CoversSketch

        var body: some View {
            Group {
                if sketch.isPage {
                    CoversPage(direction: sketch.direction, page: CoverSamples.dinner)
                } else {
                    TabView(selection: .constant(2)) {
                        Tab("Desk", systemImage: "rectangle.grid.1x2", value: 0) {
                            Color.ariBackground
                        }
                        Tab("Chat", systemImage: "bubble.left", value: 1) { Color.ariBackground }
                        Tab(
                            "Life",
                            systemImage: "point.bottomleft.forward.to.point.topright.scurvepath",
                            value: 2
                        ) {
                            CoversGrid(direction: sketch.direction)
                        }
                    }
                }
            }
            .tint(.ariText)
        }
    }

    // MARK: - The grid

    struct CoversGrid: View {
        let direction: CoverDirection

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        SketchSearchField()
                        SectionsRow(section: .constant(.made))
                    }
                    LifeTitle(title: "Made for you", subtitle: "Guides, comparisons, menus · 8 so far")
                        .padding(.top, 4)
                    SectionHead(text: "Lately")
                    grid(CoverSamples.lately)
                    SectionHead(text: "Kept")
                    grid(CoverSamples.kept)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .background(Color.ariBackground)
        }

        private func grid(_ pages: [CoverSample]) -> some View {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                alignment: .leading, spacing: 16
            ) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                    SketchTile(page: page, direction: direction, index: index)
                }
            }
        }
    }

    private struct SketchSearchField: View {
        var body: some View {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.ariTertiary)
                Text("Search your life, or ask").foregroundStyle(.ariTertiary)
                Spacer()
                Image(systemName: "mic").foregroundStyle(.ariTertiary)
            }
            .font(.body)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Color.ariField.opacity(0.92), in: Capsule())
        }
    }

    private struct SketchTile: View {
        let page: CoverSample
        let direction: CoverDirection
        let index: Int

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Color.ariSurface
                    if let photo = page.photo {
                        SketchPhoto(name: photo)
                    } else {
                        Cover(page: page, direction: direction, size: .tile, index: index)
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
                Text("\(page.kind.title) · \(page.when)")
                    .font(.caption).foregroundStyle(.ariTertiary).lineLimit(1)
            }
        }
    }

    /// A photo from the folder `ARI_COVERS_PHOTOS` names, filling its frame.
    struct SketchPhoto: View {
        let name: String

        var body: some View {
            let folder = ProcessInfo.processInfo.environment["ARI_COVERS_PHOTOS"] ?? ""
            if let image = UIImage(contentsOfFile: "\(folder)/\(name).jpg") {
                Color.clear.overlay {
                    Image(uiImage: image).resizable().scaledToFill()
                }
                .clipped()
            } else {
                Image(systemName: "photo").foregroundStyle(.ariTertiary)
            }
        }
    }

    // MARK: - A page's header

    struct CoversPage: View {
        let direction: CoverDirection
        let page: CoverSample

        var body: some View {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Cover(page: page, direction: direction, size: .header, index: 0)
                            .frame(height: 280)
                            .clipped()
                            .overlay(alignment: .bottom) {
                                LinearGradient(
                                    colors: [.clear, .ariBackground], startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 70)
                            }
                        VStack(alignment: .leading, spacing: 18) {
                            heading
                            Text(
                                "Something gentle for Saturday at seven. No pork, and her dad loves anything with lemon, so it leans bright. Most of it is done by Friday night."
                            )
                            .font(.ariBody)
                            .foregroundStyle(.ariText)
                            .lineSpacing(Rhythm.ariLineSpacing)
                            VStack(alignment: .leading, spacing: 0) {
                                section(1, "Starter", "Burrata, blood orange · 10 min · 2 of 2 bought")
                                section(2, "Main", "Lemon chicken with herbs · 1 h 20")
                                section(3, "Pudding", "Olive oil cake · bake on Friday")
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 2)
                        .padding(.bottom, 40)
                    }
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)
                buttons
            }
            .background(Color.ariBackground)
        }

        private var heading: some View {
            VStack(alignment: .leading, spacing: 8) {
                Label("From your thread · Mira's parents", systemImage: "arrow.turn.up.left")
                    .font(.footnote)
                    .foregroundStyle(.ariTertiary)
                Text(page.title)
                    .font(.ariTitle)
                    .foregroundStyle(.ariText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { index in
                            Circle().fill(index < 2 ? Color.ariBone : .ariLine)
                                .frame(width: 7, height: 7)
                        }
                    }
                    Text("2 of 7 bought").font(.footnote).foregroundStyle(.ariSecondary)
                }
            }
        }

        private func section(_ number: Int, _ title: String, _ line: String) -> some View {
            VStack(alignment: .leading, spacing: 14) {
                Rectangle().fill(Color.ariLine).frame(height: 1)
                HStack(alignment: .top, spacing: 12) {
                    Text("\(number)")
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                        .foregroundStyle(.ariBone)
                        .frame(width: 26, height: 26)
                        .overlay(Circle().strokeBorder(Color.ariBone.opacity(0.6), lineWidth: 1))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.ariHeading).foregroundStyle(.ariText)
                        Text(line).font(.footnote).foregroundStyle(.ariTertiary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.ariTertiary)
                        .rotationEffect(.degrees(-90))
                        .padding(.top, 6)
                }
            }
            .padding(.bottom, 12)
        }

        private var buttons: some View {
            HStack {
                glyph("chevron.down")
                Spacer()
                glyph("square.and.arrow.up")
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }

        private func glyph(_ symbol: String) -> some View {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.ariText)
                .frame(width: 40, height: 40)
                .glassEffect(.regular.tint(.black.opacity(0.3)), in: Circle())
        }
    }
#endif
