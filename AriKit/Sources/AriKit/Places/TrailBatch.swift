import Foundation

/// A batch's id, made on the phone, so sending it again changes nothing.
public typealias TrailBatchID = String

/// A batch of the trail. Its id makes sending it again harmless: the box keeps each batch once.
public struct TrailBatch: Sendable, Equatable, Codable {
    public let id: TrailBatchID
    /// The phone's time zone when the batch was started, so the box knows your local days.
    public var timeZone: String
    public var points: [TrailPoint]
    public var visits: [TrailVisit]

    public init(
        id: TrailBatchID, timeZone: String = TimeZone.current.identifier,
        points: [TrailPoint] = [], visits: [TrailVisit] = []
    ) {
        self.id = id
        self.timeZone = timeZone
        self.points = points
        self.visits = visits
    }

    public var count: Int { points.count + visits.count }
    public var isEmpty: Bool { points.isEmpty && visits.isEmpty }

    enum CodingKeys: String, CodingKey {
        case id = "batch"
        case timeZone = "time_zone"
        case points = "samples"
        case visits
    }

    /// Either list may be left out when it's empty, as the spec allows.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(TrailBatchID.self, forKey: .id)
        timeZone = try container.decode(String.self, forKey: .timeZone)
        points = try container.decodeIfPresent([TrailPoint].self, forKey: .points) ?? []
        visits = try container.decodeIfPresent([TrailVisit].self, forKey: .visits) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(timeZone, forKey: .timeZone)
        if !points.isEmpty { try container.encode(points, forKey: .points) }
        // Why: the server takes a visit once it has arrived; one known only by its leaving waits.
        let arrived = visits.filter { $0.arrived != nil }
        if !arrived.isEmpty { try container.encode(arrived, forKey: .visits) }
    }
}

extension TrailPoint: Codable {
    enum CodingKeys: String, CodingKey {
        case at, latitude, longitude, accuracy, speed
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            at: try container.decode(Date.self, forKey: .at),
            latitude: try container.decode(Double.self, forKey: .latitude),
            longitude: try container.decode(Double.self, forKey: .longitude),
            accuracy: try container.decode(Double.self, forKey: .accuracy),
            altitude: nil,
            speed: try container.decodeIfPresent(Double.self, forKey: .speed),
            course: nil,
            source: .live)
    }

    /// As the server takes a sample: where and when, how sure, and how fast.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(at, forKey: .at)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
        try container.encode(accuracy, forKey: .accuracy)
        try container.encodeIfPresent(speed, forKey: .speed)
    }
}

extension TrailVisit: Codable {
    enum CodingKeys: String, CodingKey {
        case arrived = "arrived_at"
        case departed = "departed_at"
        case latitude, longitude, accuracy, placemark
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            arrived: try container.decodeIfPresent(Date.self, forKey: .arrived),
            departed: try container.decodeIfPresent(Date.self, forKey: .departed),
            latitude: try container.decode(Double.self, forKey: .latitude),
            longitude: try container.decode(Double.self, forKey: .longitude),
            accuracy: try container.decode(Double.self, forKey: .accuracy),
            placemark: try container.decodeIfPresent(Placemark.self, forKey: .placemark))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(placemark, forKey: .placemark)
        try container.encodeIfPresent(arrived, forKey: .arrived)
        try container.encodeIfPresent(departed, forKey: .departed)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
        try container.encode(accuracy, forKey: .accuracy)
    }
}
