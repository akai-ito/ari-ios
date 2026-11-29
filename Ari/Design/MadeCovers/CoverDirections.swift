#if DEBUG
    import SwiftUI

    enum CoverSize { case tile, header }

    /// A cover for a page without a photo, in one of the directions, on the page's tint.
    struct Cover: View {
        let page: CoverSample
        let direction: CoverDirection
        let size: CoverSize
        let index: Int

        /// `ARI_COVERS_PLAIN` draws every cover on the app's own surface, without a tint.
        static let plain = ProcessInfo.processInfo.environment["ARI_COVERS_PLAIN"] != nil

        var body: some View {
            let page = Self.plain ? self.page.plain : self.page
            ZStack {
                page.tint.ground
                switch direction {
                case .type: TypeCover(page: page, size: size)
                case .halftone: HalftoneCover(page: page, size: size)
                case .kumo: KumoCover(page: page, size: size)
                case .peek: PeekCover(page: page, size: size, index: index)
                }
            }
        }
    }

    // MARK: - A · Set in type

    /// One word from the title, big, in New York, cropped by the bottom edge, with a lamp full stop,
    /// over a ghost of an ornament for its kind.
    private struct TypeCover: View {
        let page: CoverSample
        let size: CoverSize

        var body: some View {
            let tile = size == .tile
            let big: CGFloat = tile ? 56 : 132
            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    Text(ornament)
                        .font(.system(size: big * 1.5, design: .serif).weight(.regular).italic())
                        .foregroundStyle(page.tint.light.opacity(0.18))
                        .fixedSize()
                        .position(x: geometry.size.width * 0.8, y: geometry.size.height * 0.36)
                    let lead: CGFloat = tile ? 11 : 20
                    let room = geometry.size.width - lead - (tile ? 8 : 20)
                    let fitted = min(big, room / (CGFloat(page.word.count + 1) * 0.54))
                    Text(
                        "\(Text(page.word).foregroundStyle(Color.ariBone))\(Text(".").foregroundStyle(lampColor))"
                    )
                    .font(.system(size: fitted, design: .serif).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: room, alignment: .leading)
                    .padding(.leading, lead)
                    .offset(y: tile ? fitted * 0.2 : -34)
                    .frame(
                        width: geometry.size.width, height: geometry.size.height,
                        alignment: .bottomLeading)
                }
            }
        }

        private var ornament: String {
            switch page.kind {
            case .list: "“"
            case .comparison: "vs"
            case .menu: "&"
            case .steps: "3"
            case .document: "¶"
            case .guide: "→"
            }
        }
    }

    // MARK: - B · Halftone

    /// A picture of what the page is about, in Kumo's dots, the thing Kumo would pick lit in lamp.
    private struct HalftoneCover: View {
        let page: CoverSample
        let size: CoverSize

        var body: some View {
            let tile = size == .tile
            let step: CGFloat = tile ? 3.4 : 5.2
            let dusk = page.tint.ground.mix(with: page.tint.light, by: 0.45)
            let top: CGFloat = tile ? 0 : 66
            let bottom: CGFloat = tile ? 0 : 40
            GeometryReader { geometry in
                let w = geometry.size.width
                let h = geometry.size.height - top - bottom
                ZStack {
                    Halftone(id: "ht-\(page.id)", step: step, dusk: dusk) {
                        art(w: w, h: h, lit: false).padding(.top, top).padding(.bottom, bottom)
                    }
                    Halftone(
                        id: "ht-lit-\(page.id)", step: step, ink: lampColor,
                        dusk: lampColor.mix(with: page.tint.ground, by: 0.5)
                    ) {
                        art(w: w, h: h, lit: true).padding(.top, top).padding(.bottom, bottom)
                    }
                }
            }
        }

        @ViewBuilder
        private func art(w: CGFloat, h: CGFloat, lit: Bool) -> some View {
            ZStack {
                switch page.id {
                case "quotes":
                    if !lit {
                        Glow(strength: 0.2, reach: h * 0.9)
                        LitSymbol(name: "quote.opening", size: h * 0.62)
                            .position(x: w * 0.5, y: h * 0.5)
                    }
                case "shoes":
                    if lit {
                        LitSymbol(name: "shoe.fill", size: h * 0.4)
                            .position(x: w * 0.73, y: h * 0.56)
                    } else {
                        Glow(strength: 0.16, reach: h)
                        LitSymbol(name: "shoe.fill", size: h * 0.4, light: 0.75, shade: 0.25)
                            .position(x: w * 0.27, y: h * 0.56)
                    }
                case "dinner":
                    if lit {
                        LitSymbol(name: "flame.fill", size: h * 0.22, weight: .bold)
                            .position(x: w * 0.8, y: h * 0.3)
                    } else {
                        Glow(strength: 0.16, reach: h)
                        Plate(side: h * 0.74).position(x: w * 0.48, y: h * 0.54)
                        LitSymbol(name: "fork.knife", size: h * 0.3, weight: .bold, light: 0.85)
                            .position(x: w * 0.2, y: h * 0.54)
                    }
                case "radiators":
                    if lit {
                        LitSymbol(name: "key.fill", size: h * 0.26, weight: .bold)
                            .rotationEffect(.degrees(-35))
                            .position(x: w * 0.27, y: h * 0.4)
                    } else {
                        Glow(strength: 0.16, reach: h)
                        LitSymbol(name: "heater.vertical.fill", size: h * 0.6)
                            .position(x: w * 0.56, y: h * 0.52)
                    }
                case "letter":
                    if lit {
                        Circle().fill(.white).frame(width: h * 0.13, height: h * 0.13)
                            .position(x: w * 0.5, y: h * 0.53)
                    } else {
                        Glow(strength: 0.16, reach: h)
                        LitSymbol(name: "envelope.fill", size: h * 0.56)
                            .rotationEffect(.degrees(-7))
                            .position(x: w * 0.5, y: h * 0.52)
                        Circle().fill(.black).frame(width: h * 0.2, height: h * 0.2)
                            .position(x: w * 0.5, y: h * 0.53)
                    }
                default:
                    EmptyView()
                }
            }
            .frame(width: w, height: h)
        }
    }

    /// A plate from above: a bright rim around a dimmer well.
    private struct Plate: View {
        let side: CGFloat

        var body: some View {
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: [.white, .white.opacity(0.45)], startPoint: .topLeading,
                        endPoint: .bottomTrailing))
                Circle().fill(.black).padding(side * 0.14)
                Circle().fill(.white.opacity(0.32)).padding(side * 0.18)
            }
            .frame(width: side, height: side)
        }
    }

    // MARK: - C · Kumo's doodles

    /// Kumo, small, with a prop drawn in its own dots that hints at the page, and a look to match.
    private struct KumoCover: View {
        let page: CoverSample
        let size: CoverSize

        var body: some View {
            let tile = size == .tile
            let top: CGFloat = tile ? 0 : 66
            let bottom: CGFloat = tile ? 0 : 40
            GeometryReader { geometry in
                let w = geometry.size.width
                let h = geometry.size.height - top - bottom
                let k = h / 92
                let step: CGFloat = 2.3 * k
                let dusk = page.tint.ground.mix(with: page.tint.light, by: 0.45)
                ZStack {
                    Halftone(id: "kd-back-\(page.id)", step: step, dusk: dusk) {
                        back(w: w, h: h).padding(.top, top).padding(.bottom, bottom)
                    }
                    Halftone(
                        id: "kd-lit-\(page.id)", step: step, ink: lampColor,
                        dusk: lampColor.mix(with: page.tint.ground, by: 0.5)
                    ) {
                        lit(w: w, h: h).padding(.top, top).padding(.bottom, bottom)
                    }
                    KumoFace(mood: mood, size: 42 * k, glance: glance, still: true)
                        .position(kumo(w: w, h: h))
                        .offset(y: top)
                    front(w: w, h: h, step: step, dusk: dusk)
                        .padding(.top, top).padding(.bottom, bottom)
                }
                .frame(width: w, height: h + top + bottom)
            }
        }

        private var mood: FaceMood {
            switch page.id {
            case "dinner": .cosy
            case "radiators": .focused
            case "letter": .bright
            case "quotes": .proud
            default: .calm
            }
        }

        private var glance: CGPoint? {
            switch page.id {
            case "shoes": CGPoint(x: 3.2, y: 0.6)
            case "radiators": CGPoint(x: 3, y: 0.4)
            case "quotes": CGPoint(x: 2.6, y: -1.6)
            default: nil
            }
        }

        private func kumo(w: CGFloat, h: CGFloat) -> CGPoint {
            switch page.id {
            case "quotes": CGPoint(x: w * 0.36, y: h * 0.62)
            case "shoes": CGPoint(x: w * 0.42, y: h * 0.52)
            case "dinner": CGPoint(x: w * 0.44, y: h * 0.52)
            case "radiators": CGPoint(x: w * 0.3, y: h * 0.56)
            case "letter": CGPoint(x: w * 0.5, y: h * 0.46)
            default: CGPoint(x: w / 2, y: h / 2)
            }
        }

        /// What sits behind or beside Kumo, in bone.
        @ViewBuilder
        private func back(w: CGFloat, h: CGFloat) -> some View {
            ZStack {
                switch page.id {
                case "quotes":
                    LitSymbol(name: "quote.bubble.fill", size: h * 0.42, weight: .bold)
                        .position(x: w * 0.66, y: h * 0.32)
                case "shoes":
                    LitSymbol(name: "shoe.fill", size: h * 0.3, light: 0.7, shade: 0.25)
                        .scaleEffect(x: -1)
                        .position(x: w * 0.16, y: h * 0.66)
                case "radiators":
                    LitSymbol(name: "heater.vertical.fill", size: h * 0.56)
                        .position(x: w * 0.7, y: h * 0.52)
                case "dinner":
                    RoundedRectangle(cornerRadius: h * 0.02)
                        .fill(
                            LinearGradient(
                                colors: [.white, .white.opacity(0.4)], startPoint: .leading,
                                endPoint: .trailing)
                        )
                        .frame(width: h * 0.08, height: h * 0.3)
                        .position(x: w * 0.8, y: h * 0.62)
                default:
                    EmptyView()
                }
            }
            .frame(width: w, height: h)
        }

        /// What Kumo is looking at or keeping, in lamp.
        @ViewBuilder
        private func lit(w: CGFloat, h: CGFloat) -> some View {
            ZStack {
                switch page.id {
                case "shoes":
                    LitSymbol(name: "shoe.fill", size: h * 0.36)
                        .position(x: w * 0.74, y: h * 0.62)
                case "dinner":
                    LitSymbol(name: "flame.fill", size: h * 0.17, weight: .bold)
                        .position(x: w * 0.8, y: h * 0.36)
                case "radiators":
                    LitSymbol(name: "drop.fill", size: h * 0.16, weight: .bold)
                        .position(x: w * 0.5, y: h * 0.74)
                case "quotes":
                    Circle().fill(.white).frame(width: h * 0.06).position(x: w * 0.86, y: h * 0.12)
                default:
                    EmptyView()
                }
            }
            .frame(width: w, height: h)
        }

        /// What sits in front of Kumo, hiding the bottom of it.
        @ViewBuilder
        private func front(w: CGFloat, h: CGFloat, step: CGFloat, dusk: Color) -> some View {
            switch page.id {
            case "dinner":
                ZStack {
                    Ellipse().fill(page.tint.ground)
                        .frame(width: h * 0.9, height: h * 0.24)
                        .position(x: w * 0.44, y: h * 0.84)
                    Halftone(id: "kd-front-dinner", step: step, dusk: dusk) {
                        ZStack {
                            Ellipse().fill(
                                LinearGradient(
                                    colors: [.white, .white.opacity(0.55)], startPoint: .leading,
                                    endPoint: .trailing)
                            )
                            .frame(width: h * 0.9, height: h * 0.24)
                            .position(x: w * 0.44, y: h * 0.84)
                            Ellipse().fill(.white.opacity(0.35))
                                .frame(width: h * 0.56, height: h * 0.12)
                                .position(x: w * 0.44, y: h * 0.835)
                            LitSymbol(name: "fork.knife", size: h * 0.2, weight: .bold, light: 0.8)
                                .position(x: w * 0.13, y: h * 0.8)
                        }
                        .frame(width: w, height: h)
                    }
                }
            case "letter":
                ZStack {
                    Image(systemName: "envelope.open.fill")
                        .font(.system(size: h * 0.5, weight: .heavy))
                        .foregroundStyle(page.tint.ground)
                        .position(x: w * 0.5, y: h * 0.78)
                    Halftone(id: "kd-front-letter", step: step, dusk: dusk) {
                        LitSymbol(name: "envelope.open.fill", size: h * 0.5)
                            .position(x: w * 0.5, y: h * 0.78)
                            .frame(width: w, height: h)
                    }
                }
            default:
                EmptyView()
            }
        }
    }

    // MARK: - D · A peek inside

    /// The page itself on a paper card, peeking up from the bottom, slightly turned: its first
    /// lines, so you know it by what's in it.
    private struct PeekCover: View {
        let page: CoverSample
        let size: CoverSize
        let index: Int

        static let paper = Color(red: 0.85, green: 0.81, blue: 0.74)
        static let ink = Color(red: 0.20, green: 0.18, blue: 0.17)

        var body: some View {
            let tile = size == .tile
            GeometryReader { geometry in
                let w = geometry.size.width
                let h = geometry.size.height
                let k: CGFloat = tile ? 1 : 2.05
                let cardWidth = tile ? w * 0.74 : 252
                let top = tile ? h * 0.2 : 74
                VStack(alignment: .leading, spacing: 0) {
                    content(k)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10 * k)
                .padding(.top, 9 * k)
                .frame(width: cardWidth, height: h * 1.2, alignment: .topLeading)
                .background(
                    Self.paper.mix(with: page.tint.ground, by: 0.06),
                    in: .rect(cornerRadius: 5 * k, style: .continuous)
                )
                .shadow(color: .black.opacity(0.35), radius: 6 * k, y: 2 * k)
                .rotationEffect(.degrees(tilt))
                .position(x: w / 2 + (tile ? 0 : 0), y: top + h * 0.6)
            }
        }

        private var tilt: Double {
            size == .header ? -1.5 : (index.isMultiple(of: 2) ? -2.5 : 2)
        }

        @ViewBuilder
        private func content(_ k: CGFloat) -> some View {
            let ink = Self.ink
            switch page.id {
            case "quotes":
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text("“Go slowly. The good part is usually in the margins.”")
                        .font(.system(size: 8.5 * k, design: .serif).italic())
                        .lineSpacing(1 * k)
                    Text("Clara Voss").font(.system(size: 6 * k, weight: .semibold))
                        .opacity(0.6)
                    Text("“Nobody remembers the plan, only the walk.”")
                        .font(.system(size: 8.5 * k, design: .serif).italic())
                        .lineSpacing(1 * k)
                }
                .foregroundStyle(ink)
            case "shoes":
                VStack(alignment: .leading, spacing: 5 * k) {
                    HStack {
                        Spacer()
                        Text("CUSHION").font(.system(size: 5 * k, weight: .bold)).tracking(0.6)
                            .opacity(0.5)
                    }
                    shoe("Halcyon Glide", 4, pick: true, k)
                    shoe("Kestrel Tempo", 3, pick: false, k)
                    shoe("Northwind 3", 2, pick: false, k)
                    shoe("Quill Trail", 3, pick: false, k)
                }
                .foregroundStyle(ink)
            case "dinner":
                VStack(spacing: 3.5 * k) {
                    Text("SATURDAY").font(.system(size: 5.2 * k, weight: .bold)).tracking(1.2)
                        .opacity(0.55)
                    course("Burrata, blood orange", k)
                    Circle().frame(width: 2 * k, height: 2 * k).opacity(0.4)
                    course("Lemon chicken, herbs", k)
                    Circle().frame(width: 2 * k, height: 2 * k).opacity(0.4)
                    course("Olive oil cake", k)
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(ink)
            case "radiators":
                VStack(alignment: .leading, spacing: 4.5 * k) {
                    step("Heating off, let it cool", done: true, k)
                    step("Towel under the valve", done: true, k)
                    step("Quarter turn with the key", done: false, k)
                    step("Close at the first drip", done: false, k)
                }
                .foregroundStyle(ink)
            case "letter":
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text("Dear Ms Voss,").font(.system(size: 8.5 * k, design: .serif))
                    Text(
                        "I'm writing about the boiler in the flat, which has been off since the 3rd. I've attached the engineer's note and"
                    )
                    .font(.system(size: 7 * k, design: .serif))
                    .lineSpacing(1.2 * k)
                    .opacity(0.8)
                }
                .foregroundStyle(ink)
            default:
                EmptyView()
            }
        }

        private func shoe(_ name: String, _ dots: Int, pick: Bool, _ k: CGFloat) -> some View {
            HStack(spacing: 4 * k) {
                Text(name).font(.system(size: 7 * k, design: .serif).weight(pick ? .bold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 2 * k)
                HStack(spacing: 1.8 * k) {
                    ForEach(0..<5, id: \.self) { i in
                        Circle()
                            .fill(i < dots ? (pick ? lampColor.mix(with: .black, by: 0.15) : Self.ink) : Self.ink.opacity(0.18))
                            .frame(width: 3.4 * k, height: 3.4 * k)
                    }
                }
            }
        }

        private func course(_ text: String, _ k: CGFloat) -> some View {
            Text(text).font(.system(size: 8 * k, design: .serif)).lineLimit(1)
        }

        private func step(_ text: String, done: Bool, _ k: CGFloat) -> some View {
            HStack(spacing: 5 * k) {
                Circle()
                    .strokeBorder(Self.ink.opacity(0.7), lineWidth: 0.8 * k)
                    .background(Circle().fill(done ? Self.ink.opacity(0.75) : .clear))
                    .frame(width: 5.5 * k, height: 5.5 * k)
                Text(text).font(.system(size: 7.2 * k, design: .serif)).lineLimit(1)
                    .strikethrough(done, color: Self.ink.opacity(0.4))
                    .opacity(done ? 0.55 : 1)
            }
        }
    }
#endif
