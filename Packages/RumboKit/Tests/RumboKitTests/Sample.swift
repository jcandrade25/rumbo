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
}
