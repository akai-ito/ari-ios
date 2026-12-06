import Foundation

// A thing in motion as its page draws it. The server sends its content and your taps as open
// JSON, checked against its motion schema; these read them into each kind's shape once, off the
// main thread, so a page never decodes while it draws.

/// Which widget draws a thing in motion. Show a plain card for a kind Ari doesn't know.
public struct MotionKind: OpenValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// One role in your career pipeline.
    public static let career = MotionKind(rawValue: "career")
    /// A training block, as a coach keeps it.
    public static let body = MotionKind(rawValue: "body")
    /// Something being made, in parts.
    public static let project = MotionKind(rawValue: "project")
    /// Something being learnt.
    public static let learning = MotionKind(rawValue: "learning")
    /// Something unfolding over weeks with no shape yet.
    public static let other = MotionKind(rawValue: "other")
    /// A day, a weekend or a longer trip.
    public static let trip = MotionKind(rawValue: "trip")
    /// A training block towards a goal, such as a sub-20 5K.
    public static let training = MotionKind(rawValue: "training")
    /// One outcome with several options moving through stages, such as a job search or a flat hunt.
    public static let pursuit = MotionKind(rawValue: "pursuit")
    /// A dated event with people and prep, such as a dentist appointment or a birthday dinner.
    public static let occasion = MotionKind(rawValue: "occasion")
    /// A problem with back-and-forth, such as the boiler, a refund or a visa. Named `caseFile`
    /// because `case` is a Swift keyword: `.case` would need backticks at every use, and reads like
    /// the start of a `switch` arm.
    public static let caseFile = MotionKind(rawValue: "case")
    public static let known = [
        career, body, trip, project, learning, other, training, pursuit, occasion, caseFile,
    ]

    /// Its section: the older kinds where they belong, and a kind Ari doesn't know in Other.
    public var section: MotionSection {
        switch self {
        case .career, .pursuit: .career
        case .body, .training: .body
        case .trip: .trips
        case .project: .projects
        case .learning: .learning
        default: .other
        }
    }
}

extension Wire.Motion: Identifiable {}

extension Wire.Motion {
    /// Which widget draws it: the server names its kind as text.
    public var motionKind: MotionKind { MotionKind(rawValue: kind) }

    /// The section of In motion it sits in.
    public var section: MotionSection { motionKind.section }

    /// Whether History shows it: ended, and not a copy, a test or small admin kept elsewhere.
    public var isInHistory: Bool { status == .done && (outcome?.isShown ?? true) }
}

/// One entry of "What changed": Kumo's note on a version, and the main-chat message it was
/// answering, to go back to.
public typealias MotionChange = Wire.WhatChanged

extension Wire.WhatChanged: Identifiable {
    public var id: Int { version }
}

/// Your ticks and choices, by list and then by item id, such as `todo` → `book-uffizi` → done,
/// `places` → `boboli` → picked, or an occasion's `prep` → `forms` → done. `[:]` until you tap
/// something. A tap here wins over how Ari wrote the item, except over a booking.
public typealias MotionState = [String: [String: MotionTick]]

/// One of your taps on an item: a tick on a to-do or a session (`done`), or your choice for a
/// trip's place (`status`): an idea, in the plan, or not for you.
public struct MotionTick: Sendable, Equatable, Codable {
    public let done: Bool
    public let status: PlaceStatus?

    public init(done: Bool) {
        self.done = done
        status = nil
    }

    public init(status: PlaceStatus) {
        done = false
        self.status = status
    }

    enum CodingKeys: String, CodingKey { case done, status }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = try c.decodeIfPresent(PlaceStatus.self, forKey: .status)
        if status == nil {
            done = try c.decode(Bool.self, forKey: .done)
        } else {
            done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if let status {
            try c.encode(status, forKey: .status)
        } else {
            try c.encode(done, forKey: .done)
        }
    }
}

/// What a thing holds, as its kind describes.
public enum MotionContent: Sendable, Equatable {
    case career(Career)
    case body(BodyBlock)
    case project(Project)
    case learning(Learning)
    case other(OtherMatter)
    case trip(Trip)
    case training(Training)
    case pursuit(Pursuit)
    case occasion(Occasion)
    case caseFile(CaseFile)
    /// A kind this Ari doesn't know: it shows as a plain card.
    case unknown
    /// A kind Ari knows, in a shape it can't read, as from a newer server.
    case unreadable
}

/// One thing in motion with its content read for its kind, Kumo's notes and story, and your taps.
public struct MotionDetail: Sendable, Equatable {
    public let motion: Wire.Motion
    public let content: MotionContent
    /// Kumo's notes, why the plan changed, and the story, whatever the kind.
    public let extras: MotionExtras
    public var state: MotionState
    /// The newest entries of "What changed", newest first.
    public let changes: [MotionChange]

    public init(
        motion: Wire.Motion, content: MotionContent, extras: MotionExtras = .none,
        state: MotionState = [:], changes: [MotionChange] = []
    ) {
        self.motion = motion
        self.content = content
        self.extras = extras
        self.state = state
        self.changes = changes
    }

    /// Reads what the server sent. It decodes, so it runs off the main thread.
    @concurrent
    public static func reading(_ wire: Wire.MotionDetail) async -> MotionDetail {
        MotionDetail(reading: wire)
    }

    /// Reads what the server sent, on the caller's thread: for tests and what's already off the
    /// main thread.
    public init(reading wire: Wire.MotionDetail) {
        let decoder = JSONDecoder()
        let content = (try? JSONEncoder().encode(wire.content)) ?? Data("{}".utf8)
        let state = (try? JSONEncoder().encode(wire.state)) ?? Data("{}".utf8)
        func read<Shape: Decodable>(_ type: Shape.Type) -> Shape? {
            try? decoder.decode(type, from: content)
        }
        motion = wire.motion
        changes = wire.changes.sorted { $0.version > $1.version }
        self.state = (try? decoder.decode(TolerantState.self, from: state).state) ?? [:]
        extras = read(MotionExtras.self) ?? .none
        self.content =
            switch wire.motion.motionKind {
            case .career: read(Career.self).map(MotionContent.career) ?? .unreadable
            case .body: read(BodyBlock.self).map(MotionContent.body) ?? .unreadable
            case .project: read(Project.self).map(MotionContent.project) ?? .unreadable
            case .learning: read(Learning.self).map(MotionContent.learning) ?? .unreadable
            case .other: read(OtherMatter.self).map(MotionContent.other) ?? .unreadable
            case .trip: read(Trip.self).map(MotionContent.trip) ?? .unreadable
            case .training: read(Training.self).map(MotionContent.training) ?? .unreadable
            case .pursuit: read(Pursuit.self).map(MotionContent.pursuit) ?? .unreadable
            case .occasion: read(Occasion.self).map(MotionContent.occasion) ?? .unreadable
            case .caseFile: read(CaseFile.self).map(MotionContent.caseFile) ?? .unreadable
            default: .unknown
            }
    }

    /// The photo its card shows: a trip's cover, which the server keeps in the trip itself.
    public var cover: Photo? {
        if case .trip(let trip) = content { trip.cover } else { nil }
    }
}

/// Reads ticks, skipping any field that isn't a list of them, as from a newer server.
private struct TolerantState: Decodable {
    let state: MotionState

    init(from decoder: any Decoder) throws {
        let lists = try decoder.container(keyedBy: ItemKey.self)
        var state: MotionState = [:]
        for list in lists.allKeys {
            guard let items = try? lists.nestedContainer(keyedBy: ItemKey.self, forKey: list) else {
                continue
            }
            for item in items.allKeys {
                if let tick = try? items.decode(MotionTick.self, forKey: item) {
                    state[list.stringValue, default: [:]][item.stringValue] = tick
                }
            }
        }
        self.state = state
    }

    private struct ItemKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}
