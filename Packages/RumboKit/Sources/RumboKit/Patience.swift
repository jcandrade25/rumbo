import Foundation

/// When to look for another route. At once the first time. If the car is soon off the new one as well, it needs to turn
/// around or to finish a detour: every next time waits longer.
public struct ReroutePace: Sendable {
    static let waits = [10.0, 20, 40, 60]
    /// This long on the route and everything starts again.
    static let calm = 20.0

    private var asked = 0
    private var next = -Double.infinity
    private var since: Double?

    public init() {}

    /// True when it is time, and then it counts as done. `first` says whether the driver has to be told.
    public mutating func ask(at time: Double) -> (now: Bool, first: Bool) {
        since = nil
        guard time >= next else { return (false, false) }
        asked += 1
        next = time + Self.waits[min(asked, Self.waits.count) - 1]
        return (true, asked == 1)
    }

    /// The car is on its route and moves.
    public mutating func follows(at time: Double) {
        guard let since else { return since = time }
        if time - since >= Self.calm { self = ReroutePace() }
    }
}

/// Ends the trip that nobody ended: the car was parked before the end, and the GPS would go on for hours.
public struct Parking: Sendable {
    /// With so many metres left, whoever parked has arrived.
    public static let near = 150.0
    private var drove: Double

    public init(at time: Double) { drove = time }

    /// Faster than this goes a car, also in a queue, and not somebody on foot.
    public mutating func saw(speed: Double, at time: Double) {
        if speed > 3.5 { drove = time }
    }

    /// `left` are the metres to the end, `inCar` is CarPlay connected, and `watched` is the map in front on the iPhone.
    public func isOver(at time: Double, left: Double, inCar: Bool, watched: Bool) -> Bool {
        if inCar { return false } // the car turns CarPlay off
        let patience = left > Self.near ? (watched ? 3600.0 : 1800) : (watched ? 600 : 300)
        return time - drove > patience
    }
}
