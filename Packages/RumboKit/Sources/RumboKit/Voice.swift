import Foundation

/// When to speak and what to say. The distances come from Horizon Maps for Android, by way of Horizon for iOS.
public struct VoicePlanner: Sendable {
    public struct Call: Equatable, Sendable {
        public enum Moment: Sendable { case early, soon, now, after }
        public var moment: Moment
        public var text: String
    }

    private var said: Set<String> = []
    private var step: Int?

    /// Far ahead, only on a fast road.
    static let early = 1100.0...1700.0, earlySpeed = 18.0
    static let soon = 200.0...520.0
    /// A stretch longer than this is worth announcing once the turn before it is over.
    static let longStretch = 1500.0

    public init() {}

    /// Seconds before the turn to say it for the last time, in metres at that speed.
    static func now(at speed: Double) -> Double { min(max(speed * 8, 45), 120) }

    /// What to say at this position, if anything: the most urgent thing only.
    public mutating func call(route: Route, progress: TripProgress, speed: Double) -> Call? {
        guard let index = progress.step, route.steps.indices.contains(index) else { return nil }
        let here = route.steps[index], d = progress.toStep, before = step
        step = index
        if d <= Self.now(at: speed) {
            // Whatever was left to say about this turn is late now.
            said.formUnion(["\(index)e", "\(index)s", "\(index)a"])
            guard said.insert("\(index)n").inserted else { return nil }
            return Call(moment: .now, text: here.said + then(after: index, in: route))
        }
        if Self.soon.contains(d), said.insert("\(index)s").inserted {
            said.formUnion(["\(index)e", "\(index)a"])
            return Call(moment: .soon, text: here.turn.isArrival ? "En \(Words.spoken(d)) llegas" : "En \(Words.spoken(d)), \(here.said.startingLow)")
        }
        if Self.early.contains(d), speed > Self.earlySpeed, !here.turn.isArrival, said.insert("\(index)e").inserted {
            said.insert("\(index)a")
            return Call(moment: .early, text: "En \(Words.spoken(d)), \(here.said.startingLow)")
        }
        if before != index, d > Self.longStretch, said.insert("\(index)a").inserted {
            let road = route.road(at: progress.driven)
            return Call(moment: .after, text: road.isEmpty ? "Sigue \(Words.spoken(d))" : "Sigue \(Words.spoken(d)) por \(Words.withArticle(road))")
        }
        return nil
    }

    /// ", y luego gira a la izquierda", when the next turn comes right after this one.
    private func then(after index: Int, in route: Route) -> String {
        guard route.steps.indices.contains(index + 1) else { return "" }
        let next = route.steps[index + 1]
        guard next.at - route.steps[index].at < 160 else { return "" }
        return next.turn.isArrival ? ", y llegas" : ", y luego \(next.action.startingLow)"
    }
}

extension TripProgress {
    /// How near the next turn is, in the same steps in which the voice speaks of it.
    public enum Nearness: Equatable, Sendable { case far, ahead, near, here }

    public func nearness(at speed: Double) -> Nearness {
        if toStep <= VoicePlanner.now(at: speed) { return .here }
        if toStep <= VoicePlanner.soon.upperBound { return .near }
        return toStep <= VoicePlanner.early.upperBound ? .ahead : .far
    }
}

extension Step {
    /// "Gira a la derecha por la Carrera 4".
    var said: String { onto.isEmpty ? action : "\(action) \(onto)" }
}

extension String {
    var startingLow: String { prefix(1).lowercased() + dropFirst() }
    var startingHigh: String { prefix(1).uppercased() + dropFirst() }
}
