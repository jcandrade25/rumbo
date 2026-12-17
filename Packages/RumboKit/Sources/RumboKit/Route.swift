import Foundation

/// One turn of a route.
public struct Step: Equatable, Sendable {
    public var turn: Turn
    /// Metres from the beginning of the route to the turn.
    public var at: Double
    /// The turn is made going around a roundabout.
    public var roundabout: Bool
    /// Which exit to take: "3" in a roundabout is the third one, "9A" is the sign on a highway. Empty when unknown.
    public var exit: String
    /// The road it leads onto: "Carrera 4". Empty when the directions name none.
    public var road: String
    /// Where it leads, ready to follow the action: "por la Carrera 4", "hacia Palmira".
    public var onto: String
    /// The directions word for word, only when they are none of the turns we know.
    public var phrase: String

    public init(_ turn: Turn, at: Double, roundabout: Bool = false, exit: String = "", road: String = "", onto: String = "",
                phrase: String = "") {
        self.turn = turn
        self.at = at
        self.roundabout = roundabout
        self.exit = exit
        self.road = road
        self.onto = onto
        self.phrase = phrase
    }
}

public struct Route: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The road that tells it apart from the other routes.
    public var name: String
    public var distance: Double
    /// Seconds, with the traffic there was when it was planned.
    public var time: Double
    public var line: [Coordinate]
    /// Metres from the beginning to each point of the line.
    public let cumulative: [Double]
    /// The turns in order; the last one is the arrival.
    public var steps: [Step]
    public var notices: [String]
    public var hasTolls: Bool

    public init(id: UUID = UUID(), name: String, distance: Double, time: Double, line: [Coordinate], steps: [Step],
                notices: [String] = [], hasTolls: Bool = false) {
        self.id = id
        self.name = name
        self.distance = distance
        self.time = time
        self.line = line
        cumulative = Geometry.cumulative(line)
        self.steps = steps
        self.notices = notices
        self.hasTolls = hasTolls
    }

    public static func == (a: Route, b: Route) -> Bool { a.id == b.id }

    /// Metres of the line as drawn, a little different from `distance`.
    public var length: Double { cumulative.last ?? 0 }

    /// The nearest place of the route to a position.
    public struct Match: Equatable, Sendable {
        /// Metres from the position to the route.
        public var distance: Double
        /// Metres from the beginning of the route.
        public var progress: Double
        public var segment: Int
    }

    public func match(_ c: Coordinate, in range: Range<Int>? = nil) -> Match? {
        guard line.count > 1 else { return nil }
        let all = 0..<(line.count - 1)
        // Flat metres around the position: a segment is short enough for that.
        let kx = cos(c.latitude * .pi / 180) * .pi / 180 * Geometry.radius, ky = .pi / 180 * Geometry.radius
        var best: Match?
        for i in range.map({ $0.clamped(to: all) }) ?? all {
            let ax = (line[i].longitude - c.longitude) * kx, ay = (line[i].latitude - c.latitude) * ky
            let dx = (line[i + 1].longitude - line[i].longitude) * kx, dy = (line[i + 1].latitude - line[i].latitude) * ky
            let size = dx * dx + dy * dy
            let t = size > 0 ? min(max(-(ax * dx + ay * dy) / size, 0), 1) : 0
            let x = ax + dx * t, y = ay + dy * t, d = (x * x + y * y).squareRoot()
            if best == nil || d < best!.distance {
                best = Match(distance: d, progress: cumulative[i] + (cumulative[i + 1] - cumulative[i]) * t, segment: i)
            }
        }
        return best
    }

    /// The segment a number of metres from the beginning falls in.
    func segment(at progress: Double) -> Int {
        var low = 0, high = max(cumulative.count - 2, 0)
        while low < high {
            let middle = (low + high + 1) / 2
            if cumulative[middle] <= progress { low = middle } else { high = middle - 1 }
        }
        return low
    }

    public func point(at progress: Double) -> (coordinate: Coordinate, bearing: Double)? {
        guard line.count > 1 else { return nil }
        let p = min(max(progress, 0), length), i = segment(at: p)
        let a = line[i], b = line[i + 1], span = cumulative[i + 1] - cumulative[i]
        let t = span > 0 ? (p - cumulative[i]) / span : 0
        let here = Coordinate(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t)
        return (here, Geometry.bearing(a, b))
    }

    /// What is left to drive, from where the car is.
    public func rest(from progress: Double) -> [Coordinate] {
        guard let here = point(at: progress) else { return line }
        let next = segment(at: min(max(progress, 0), length)) + 1
        return [here.coordinate] + line[min(next, line.count - 1)...]
    }

    /// The road the car is on: the one the last turn led onto.
    public func road(at progress: Double) -> String {
        steps.last { $0.at <= progress + 1 && !$0.road.isEmpty && !$0.turn.isArrival }?.road ?? ""
    }
}
