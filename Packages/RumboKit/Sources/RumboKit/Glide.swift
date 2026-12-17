import Foundation

/// Draws the car moving all the time, although the GPS gives its place once a second: between two positions it goes on at
/// the speed it had, along the route when there is one.
public struct Glide: Sendable {
    public struct Pose: Equatable, Sendable {
        public var coordinate: Coordinate
        public var bearing: Double
    }

    public private(set) var pose: Pose?
    private var fix: Fix?
    private var route: Route?
    /// Metres along the route where the last position was.
    private var known: Double?
    /// Metres along the route where the car is being drawn. Nil off the route.
    public private(set) var shown: Double?
    private var last: Double?

    /// After this long without a position the car waits where it is.
    static let patience = 1.6

    public init() {}

    /// A new position, with the metres driven when it is on the route.
    public mutating func update(_ fix: Fix, on route: Route? = nil, driven: Double? = nil) {
        if route?.id != self.route?.id || driven == nil { shown = nil }
        self.fix = fix
        self.route = driven == nil ? nil : route
        known = driven
    }

    /// Where the car is drawn at this moment, on the same clock as the positions.
    @discardableResult
    public mutating func frame(at now: Double) -> Pose? {
        guard let fix else { return nil }
        let dt = min(max(now - (last ?? now), 0), 0.25)
        last = now
        let ahead = min(max(now - fix.time, 0), Self.patience)
        let goal: Pose
        if let route, let known {
            let want = min(known + fix.speed * ahead, route.length)
            if let before = shown, abs(want - before) < 80 {
                let move = (ahead < Self.patience ? fix.speed * dt : 0) + (want - before) * min(1, dt * 2)
                // Braking makes the car wait, not go back.
                shown = min(before + (want < before - 25 ? move : max(move, 0)), route.length)
            } else {
                shown = want
            }
            guard let here = route.point(at: shown!) else { return pose }
            // A little ahead, so corners turn the map instead of snapping it.
            let next = route.point(at: shown! + 10)?.coordinate ?? here.coordinate
            let bearing = Geometry.distance(here.coordinate, next) > 2 ? Geometry.bearing(here.coordinate, next) : here.bearing
            goal = Pose(coordinate: here.coordinate, bearing: bearing)
        } else {
            let want = fix.course.map { Geometry.offset(fix.coordinate, bearing: $0, by: fix.speed * ahead) } ?? fix.coordinate
            var here = want
            if let pose, Geometry.distance(pose.coordinate, want) < 150 {
                let t = min(1, dt * 3)
                here = Coordinate(pose.coordinate.latitude + (want.latitude - pose.coordinate.latitude) * t,
                                  pose.coordinate.longitude + (want.longitude - pose.coordinate.longitude) * t)
            }
            goal = Pose(coordinate: here, bearing: fix.course ?? pose?.bearing ?? 0)
        }
        let from = pose?.bearing ?? goal.bearing
        let turned = (from + Geometry.angle(from: from, to: goal.bearing) * min(1, dt * 4) + 360).truncatingRemainder(dividingBy: 360)
        pose = Pose(coordinate: goal.coordinate, bearing: turned)
        return pose
    }
}
