import Foundation

extension ItoClient {
    // MARK: - Places and days

    /// `GET /v0/places`: your places ranked by true hours, within a range of days or all time.
    public func places(from: String? = nil, to: String? = nil) async throws(RequestError)
        -> PlaceList
    {
        try await call(HTTPRequest(.get, Self.ranged("/v0/places", from, to)), keeping: true)
    }

    /// `GET /v0/places/{place}`: a place and every visit, newest first.
    public func place(_ id: PlaceID) async throws(RequestError) -> PlacePage {
        try await call(
            HTTPRequest(.get, "/v0/places/\(Self.segment(id.rawValue))"), keeping: true)
    }

    /// `PUT /v0/places/{place}/guess`: the phone's guess at its name, the nearest point of
    /// interest, kept for you to confirm. A place named since comes back as it is.
    public func guessPlace(_ id: PlaceID, _ guess: PlaceGuess) async throws(RequestError) -> Place {
        let result: PlaceResult = try await call(
            HTTPRequest(
                .put, "/v0/places/\(Self.segment(id.rawValue))/guess", body: try Self.json(guess)))
        return result.place
    }

    /// `PATCH /v0/places/{place}`: names it, sets its kind, or says it isn't a place.
    public func changePlace(_ id: PlaceID, _ change: PlaceChange) async throws(RequestError)
        -> Place
    {
        let result: PlaceResult = try await call(
            HTTPRequest(
                .patch, "/v0/places/\(Self.segment(id.rawValue))", body: try Self.json(change)))
        return result.place
    }

    /// `GET /v0/location/heat`: your hours over a range of days, as lit map cells.
    public func heat(from: String, to: String, precision: Int, full: Double? = nil)
        async throws(RequestError) -> Heat
    {
        try await call(
            HTTPRequest(.get, Self.heatPath(from: from, to: to, precision: precision, full: full)),
            keeping: true)
    }

    /// The heat's path, its query in the order the spec lists it.
    static func heatPath(from: String, to: String, precision: Int, full: Double? = nil) -> String {
        "/v0/location/heat?from=\(segment(from))&to=\(segment(to))&precision=\(precision)"
            + (full.map { "&full=\($0)" } ?? "")
    }

    /// `GET /v0/location/days/{day}`: the day as a thread of places.
    public func placeDay(_ day: String) async throws(RequestError) -> PlaceDay {
        try await call(
            HTTPRequest(.get, "/v0/location/days/\(Self.segment(day))"), keeping: true)
    }

    /// `GET /v0/location/days/{day}/trail`: the day's route as a simplified line.
    public func dayTrail(_ day: String) async throws(RequestError) -> DayTrail {
        try await call(
            HTTPRequest(.get, "/v0/location/days/\(Self.segment(day))/trail"), keeping: true)
    }

    /// `GET /v0/location/trips`: the stretches away from home, newest first.
    public func trips(from: String? = nil, to: String? = nil) async throws(RequestError)
        -> AwayTrips
    {
        try await call(
            HTTPRequest(.get, Self.ranged("/v0/location/trips", from, to)),
            keeping: true)
    }

    // MARK: - Life

    /// `GET /v0/life/search`: Kumo's answer first, then the days, places, people, what's going
    /// on, pages and messages that say it.
    public func lifeSearch(_ query: String) async throws(RequestError) -> SearchAnswer {
        try await call(HTTPRequest(.get, Self.path("/v0/life/search", ["query": query])))
    }

    /// `GET /v0/life/days`: a range of days told, up to a year.
    public func lifeDays(from: String, to: String) async throws(RequestError) -> LifeDays {
        try await call(HTTPRequest(.get, Self.lifeDaysPath(from, to)), keeping: true)
    }

    /// `GET /v0/life/going-on`: what's going on, as one list.
    public func goingOn() async throws(RequestError) -> GoingOn {
        try await call(HTTPRequest(.get, "/v0/life/going-on"), keeping: true)
    }

    /// `GET /v0/life/about-you`: what Kumo knows about you, short.
    public func aboutYou() async throws(RequestError) -> AboutYou {
        try await call(HTTPRequest(.get, "/v0/life/about-you"), keeping: true)
    }

    func keptLifeDays(from: String, to: String) async -> LifeDays? {
        await kept(Self.lifeDaysPath(from, to))
    }

    private static func lifeDaysPath(_ from: String, _ to: String) -> String {
        "/v0/life/days?from=\(segment(from))&to=\(segment(to))"
    }

    // MARK: - People

    /// `GET /v0/people`: every circle in your order, with who's in it.
    public func people() async throws(RequestError) -> People {
        try await call(HTTPRequest(.get, "/v0/people"), keeping: true)
    }

    /// `GET /v0/people/{person}`: someone's page.
    public func person(_ id: PersonID) async throws(RequestError) -> PersonPage {
        try await call(
            HTTPRequest(.get, "/v0/people/\(Self.segment(id.rawValue))"), keeping: true)
    }

    /// `GET /v0/people/circles`: your circles in your order, each with how many are in it.
    public func circles() async throws(RequestError) -> CircleOrder {
        try await call(HTTPRequest(.get, "/v0/people/circles"), keeping: true)
    }

    /// `PUT /v0/people/circles`: every circle in the order you want.
    public func changeCircles(_ change: CircleOrderChange) async throws(RequestError)
        -> CircleOrder
    {
        try await call(HTTPRequest(.put, "/v0/people/circles", body: try Self.json(change)))
    }

    /// `GET /v0/people/photos/{photo}`: a Contacts photo's bytes, which never change.
    public func personPhoto(_ name: PhotoName) async throws(RequestError) -> Data {
        try await raw(
            HTTPRequest(.get, "/v0/people/photos/\(Self.segment(name.rawValue))"), keeping: true)
    }

    /// The places kept from the last time a range was read.
    func keptPlaces(from: String?, to: String?) async -> PlaceList? {
        await kept(Self.ranged("/v0/places", from, to))
    }

    /// The heat kept from the last time a range was read.
    func keptHeat(_ range: DayRange) async -> Heat? {
        await kept(Self.heatPath(from: range.from, to: range.to, precision: range.zoom.precision))
    }

    /// A path with a range of days, or none.
    private static func ranged(_ path: String, _ from: String?, _ to: String?) -> String {
        from == nil && to == nil ? path : Self.path(path, range(from, to))
    }

    private static func range(_ from: String?, _ to: String?) -> [String: String] {
        var query: [String: String] = [:]
        query["from"] = from
        query["to"] = to
        return query
    }
}
