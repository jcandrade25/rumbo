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

    public func match(_ c: Coordinate, in range: Range<Int>? = nil, heading: Double? = nil) -> Match? {
        Geometry.nearest(to: c, on: line, in: range, heading: heading).map {
            Match(distance: $0.distance, progress: cumulative[$0.segment] + (cumulative[$0.segment + 1] - cumulative[$0.segment]) * $0.along, segment: $0.segment)
        }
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

    /// What is left to drive, from where the car is, or only the next metres of it.
    public func rest(from progress: Double, upTo metres: Double = .infinity) -> [Coordinate] {
        guard let here = point(at: progress) else { return line }
        let next = min(segment(at: min(max(progress, 0), length)) + 1, line.count - 1)
        let last = progress + metres >= length ? line.count - 1 : max(segment(at: progress + metres), next)
        return [here.coordinate] + line[next...last]
    }

    /// How much a roundabout turns the car between coming in and going out: 0 is straight on, 90 to the right. It goes
    /// out where the route runs straight again.
    public func roundaboutAngle(at entry: Double) -> Double? {
        guard let before = point(at: entry - 30)?.bearing else { return nil }
        for metres in stride(from: entry + 16, to: min(entry + 400, length - 30), by: 6) {
            guard let a = point(at: metres)?.bearing, let b = point(at: metres + 15)?.bearing, let c = point(at: metres + 30)?.bearing else { return nil }
            if abs(Geometry.angle(from: a, to: b)) < 9, abs(Geometry.angle(from: b, to: c)) < 9 { return Geometry.angle(from: before, to: c) }
        }
        return nil
    }

    /// The route begins the other way.
    private func opposes(_ course: Double) -> Bool {
        guard let first = line.first, let ahead = point(at: 15)?.coordinate else { return false }
        return abs(Geometry.angle(from: course, to: Geometry.bearing(first, ahead))) > 120
    }

    /// The same route, told to a car that is heading somewhere: Apple may start it behind the car, and then the first
    /// thing to do is to turn around.
    public func facing(_ course: Double?) -> Route {
        guard let course, opposes(course) else { return self }
        var route = self
        route.steps.insert(Step(.uTurn, at: 0, phrase: "Da la vuelta cuando puedas"), at: 0)
        return route
    }

    /// Whether the next thing to do is still to turn around: see `facing`. Once the car looks the other way it has done it,
    /// also while the route is still ahead.
    public func turnsAround(at step: Int?, heading: Double?) -> Bool {
        step == 0 && steps.first.map { $0.turn == .uTurn && $0.at == 0 } == true && heading.map(opposes) != false
    }

    /// The road the car is on: the one the last turn led onto.
    public func road(at progress: Double) -> String {
        steps.last { $0.at <= progress + 1 && !$0.road.isEmpty && !$0.turn.isArrival }?.road ?? ""
    }
}
