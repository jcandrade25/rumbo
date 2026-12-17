import Foundation

/// One position from the GPS.
public struct Fix: Equatable, Sendable {
    public var coordinate: Coordinate
    /// Radius of the error, in metres.
    public var accuracy: Double
    /// Metres per second, never negative.
    public var speed: Double
    /// Where the car is heading. Nil when the GPS cannot tell, which is always so standing still.
    public var course: Double?
    /// Seconds of a clock that does not stop.
    public var time: Double

    public init(_ coordinate: Coordinate, accuracy: Double = 5, speed: Double = 0, course: Double? = nil, time: Double) {
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.speed = max(speed, 0)
        self.course = course
        self.time = time
    }
}

/// What one position means for the trip.
public struct TripProgress: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case onRoute
        /// The signal is too poor to tell: everything else stays as it was.
        case unclear
        /// Away from the route, with the evidence gathered so far: none while the car does not move.
        case leaving(strikes: Int)
        case lost
        case arrived
    }

    public var status: Status
    /// The next turn, as an index into the steps of the route. Nil on arrival.
    public var step: Int?
    public var toStep: Double
    public var remaining: Double
    public var remainingTime: Double
    /// Metres driven along the route.
    public var driven: Double
    public var awayFromRoute: Double
}

/// The numbers that decide when a car left its route. Most come from Horizon Maps for Android, by way of Horizon for iOS.
enum RoutePolicy {
    static let strikesToReroute = 3

    /// A poor position never changes the route.
    static func trusts(accuracy: Double) -> Bool { !accuracy.isFinite || accuracy <= 45 }

    /// How far from the route still counts as being on it.
    static func limit(accuracy: Double) -> Double {
        max(30, (accuracy.isFinite && accuracy > 0 ? accuracy : 8) * 1.5 + 12)
    }

    /// Close to the route and driving away from it, or back along it: a wrong turn that has just been made.
    static func headsAway(distance: Double, speed: Double, angle: Double) -> Bool {
        speed > 4 && (distance > 15 && abs(angle) > 70 || abs(angle) > 120)
    }

    /// Only a car that moves can leave its route. Parked, or with its driver walking, it has not; and before the first
    /// street it is still coming out of where it was.
    static func moves(_ speed: Double, joined: Bool) -> Bool { speed > (joined ? 2.5 : 4) }

    /// Whether the course tells where the car looks. At the pace of somebody walking it may be in reverse, so there only a
    /// course not far from the one before counts: in a queue the car turns little by little.
    static func looks(_ course: Double, speed: Double, before: Double?) -> Bool {
        speed > 2 || speed > 1 && before.map { abs(Geometry.angle(from: $0, to: course)) < 110 } ?? false
    }

    /// The most route the car could have driven in that time.
    static func reach(speed: Double, seconds: Double) -> Double {
        max(400, speed * 1.6 * max(seconds, 0) + 250)
    }
}

/// Follows the car along one route.
public struct Guidance: Sendable {
    public let route: Route
    public private(set) var driven = 0.0
    private var farthest = 0.0
    private var strikes = 0
    private var lastTime: Double?
    /// Where the car was heading when it last moved. Waiting at a red light it still looks that way.
    public private(set) var heading: Double?
    /// The car has been on the route at least once.
    private var joined = false

    /// A turn is over once the car is this far past it.
    static let passed = 5.0
    static let arrival = 30.0

    /// `heading` is where the car was heading when it last moved, if that is known: standing still, the GPS does not tell.
    public init(route: Route, heading: Double? = nil) {
        self.route = route
        self.heading = heading
    }

    public mutating func update(with fix: Fix) -> TripProgress {
        guard RoutePolicy.trusts(accuracy: fix.accuracy) else { return progress(.unclear, away: 0) }
        let limit = RoutePolicy.limit(accuracy: fix.accuracy)
        let reach = RoutePolicy.reach(speed: fix.speed, seconds: lastTime.map { fix.time - $0 } ?? 0)
        if let course = fix.course, RoutePolicy.looks(course, speed: fix.speed, before: heading) { heading = course }
        guard let match = find(fix, limit: limit, reach: reach) else { return progress(.onRoute, away: 0) }
        // More route than the car could have driven: it took a short cut. Where it had already been it may come back to at once.
        let jump = lastTime != nil && match.progress > farthest + reach
        let off = match.distance > limit || jump
        var away = false
        if let course = fix.course {
            let road = Geometry.bearing(route.line[match.segment], route.line[match.segment + 1])
            away = RoutePolicy.headsAway(distance: match.distance, speed: fix.speed, angle: Geometry.angle(from: road, to: course))
        }
        if !off, !away {
            strikes = 0
            driven = match.progress
            farthest = max(farthest, driven)
            lastTime = fix.time
            joined = true
            if route.length - driven <= Self.arrival { return progress(.arrived, away: match.distance) }
        } else if RoutePolicy.moves(fix.speed, joined: joined) {
            strikes += jump || match.distance > limit * 2 ? 2 : 1
            if strikes >= RoutePolicy.strikesToReroute {
                strikes = 0
                return progress(.lost, away: match.distance)
            }
        }
        return progress(off || away ? .leaving(strikes: strikes) : .onRoute, away: match.distance)
    }

    /// Where on the route the car is. Near the last place first and going the way the car goes, because a route can come
    /// back beside itself or pass over itself; all of it only when nothing there fits.
    private func find(_ fix: Fix, limit: Double, reach: Double) -> Route.Match? {
        let near = route.segment(at: driven - 100)..<route.segment(at: driven + reach) + 1
        if let heading {
            // All of it too: while it did not know the way the car looks, it may have taken one half of an avenue for the other.
            for range in [near, nil] {
                if let ahead = route.match(fix.coordinate, in: range, heading: heading), ahead.distance <= limit { return ahead }
            }
        } else if let still = route.match(fix.coordinate, in: near.lowerBound..<route.segment(at: driven + 25) + 1), still.distance <= limit {
            return still // it has hardly moved
        }
        guard let here = route.match(fix.coordinate, in: near) else { return nil }
        if here.distance > limit, let anywhere = route.match(fix.coordinate), anywhere.distance < here.distance { return anywhere }
        return here
    }

    func nextStep(at driven: Double) -> Int? {
        route.steps.firstIndex { $0.at + Self.passed > driven || $0.turn.isArrival }
    }

    private func progress(_ status: TripProgress.Status, away: Double) -> TripProgress {
        let there = status == .arrived
        let step = there ? nil : nextStep(at: driven)
        let remaining = there ? 0 : max(route.length - driven, 0)
        return TripProgress(status: status, step: step, toStep: step.map { max(route.steps[$0].at - driven, 0) } ?? 0,
                        remaining: remaining, remainingTime: route.length > 0 ? route.time * remaining / route.length : 0,
                        driven: there ? route.length : driven, awayFromRoute: away)
    }
}
