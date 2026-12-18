import Foundation
@testable import RumboKit

enum Sample {
    static let start = Coordinate(10.4100, -75.5400)

    /// 500 m to the east, a turn to the right, and 300 m to the south.
    static func town() -> Route? {
        let corner = Geometry.offset(start, bearing: 90, by: 500), end = Geometry.offset(corner, bearing: 180, by: 300)
        return Route(name: "Carrera 4", distance: 800, time: 80, legs: [
            Leg("", line: [start]),
            Leg("Da vuelta a la derecha por Carrera 4", line: points(from: start, to: corner)),
            Leg("Tu destino está a la izquierda", line: points(from: corner, to: end)),
        ])
    }

    /// Everything the voice calls driving a route at one speed, a position a second.
    static func calls(_ route: Route, speed: Double, from start: Double = 0) -> [VoicePlanner.Call] {
        var guidance = Guidance(route: route), voice = VoicePlanner(), calls: [VoicePlanner.Call] = []
        for second in 0... {
            let metres = start + Double(second) * speed
            let progress = guidance.update(with: fix(route, metres, speed: speed, time: Double(second)))
            if progress.status == .arrived || metres > route.length { break }
            if let call = voice.call(route: route, progress: progress, speed: speed) { calls.append(call) }
        }
        return calls
    }

    /// A point every 50 m, as the maps give them.
    static func points(from a: Coordinate, to b: Coordinate) -> [Coordinate] {
        let length = Geometry.distance(a, b), bearing = Geometry.bearing(a, b), count = max(Int((length / 50).rounded()), 1)
        return (0...count).map { $0 == count ? b : Geometry.offset(a, bearing: bearing, by: length * Double($0) / Double(count)) }
    }

    /// Where the car is after driving that far along a route, moved to one side by some metres.
    static func fix(_ route: Route, _ metres: Double, aside: Double = 0, accuracy: Double = 5, speed: Double = 10, time: Double) -> Fix {
        let here = route.point(at: metres)!
        let place = aside == 0 ? here.coordinate : Geometry.offset(here.coordinate, bearing: here.bearing + 90, by: aside)
        return Fix(place, accuracy: accuracy, speed: speed, course: speed > 0.5 ? here.bearing : nil, time: time)
    }

    /// An avenue in two halves 14 m apart: some metres to the north, a U-turn, and back along the other half.
    static func avenue(ahead: Double = 800, back: Double) -> Route? {
        let turn = Geometry.offset(start, bearing: 0, by: ahead), other = Geometry.offset(turn, bearing: 270, by: 14)
        return Route(name: "Avenida", distance: ahead + 14 + back, time: 100, legs: [
            Leg("Da vuelta en U", line: points(from: start, to: turn)),
            Leg("Tu destino está a la derecha", line: [turn] + points(from: other, to: Geometry.offset(other, bearing: 180, by: back))),
        ])
    }

    /// In from the south, around against the clock, and out towards the west.
    static func roundabout() -> Route? {
        let entry = Geometry.offset(start, bearing: 180, by: 20), ring = stride(from: 180.0, through: -90, by: -10).map { Geometry.offset(start, bearing: $0, by: 20) }
        return Route(name: "Glorieta", distance: 700, time: 90, legs: [
            Leg("En la glorieta, toma la tercera salida", line: points(from: Geometry.offset(entry, bearing: 180, by: 300), to: entry)),
            Leg("Tu destino está a la derecha", line: ring + points(from: ring.last!, to: Geometry.offset(start, bearing: 270, by: 330)).dropFirst()),
        ])
    }

    /// A ramp that goes around to the right until it passes over the road it came from.
    static func ramp() -> Route? {
        let off = Geometry.offset(start, bearing: 0, by: 400), center = Geometry.offset(off, bearing: 90, by: 40)
        let loop = stride(from: -90.0, through: 180, by: 10).map { Geometry.offset(center, bearing: $0, by: 40) }
        return Route(name: "Rampa", distance: 1000, time: 80, legs: [
            Leg("Toma la salida a la derecha", line: points(from: start, to: off)),
            Leg("Tu destino está a la derecha", line: loop + points(from: loop.last!, to: Geometry.offset(loop.last!, bearing: 270, by: 400)).dropFirst()),
        ])
    }

    /// The positions of a whole drive with the errors of a real GPS: they wander some metres, and the course comes a
    /// second late and shakes more the slower the car goes. At a red light the car waits 40 s: the errors go on, and there
    /// is no course. With `backs` it first goes back 12 m in reverse, and the course is where it goes, not where it looks.
    /// The same seed gives the same drive.
    static func drive(_ route: Route, speed: Double = 11, lane: Double = 0, light: Double? = nil, backs: Bool = false, seed: UInt64) -> [(metres: Double, fix: Fix)] {
        var dice = Dice(state: seed), east = 3 * dice.normal(), north = 3 * dice.normal()
        var out: [(metres: Double, fix: Fix)] = [], metres = backs ? 12.0 : 0, reverse = backs, red = light == nil ? 0 : 40
        while metres < route.length {
            let pace = reverse ? 1.5 : speed
            let here = route.point(at: metres)!, before = route.point(at: max(metres - pace, 0))!
            east = 0.9 * east + 1.3 * dice.normal()
            north = 0.9 * north + 1.3 * dice.normal()
            var place = Geometry.offset(here.coordinate, bearing: here.bearing + 90, by: lane)
            place = Geometry.offset(Geometry.offset(place, bearing: 90, by: east), bearing: 0, by: north)
            let course = (before.bearing + (reverse ? 180 : 0) + (2 + 30 / pace) * dice.normal() + 360).truncatingRemainder(dividingBy: 360)
            let waits = red > 0 && metres >= light!
            out.append((metres, Fix(place, accuracy: 8, speed: waits ? 0 : pace, course: waits ? nil : course, time: Double(out.count))))
            if waits { red -= 1 } else { metres += reverse ? -pace : pace }
            if metres <= 0 { reverse = false }
        }
        return out
    }
}

/// Chance that comes out the same every time (SplitMix64).
struct Dice: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func normal() -> Double {
        (-2 * log(Double.random(in: 1e-9..<1, using: &self))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &self))
    }
}
