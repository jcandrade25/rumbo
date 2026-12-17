import Foundation

public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(_ latitude: Double, _ longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Distances in metres and angles in degrees, clockwise from north, on a sphere.
public enum Geometry {
    static let radius = 6_371_008.8

    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let sinLat = sin((lat2 - lat1) / 2), sinLon = sin((b.longitude - a.longitude) * .pi / 360)
        let h = sinLat * sinLat + cos(lat1) * cos(lat2) * sinLon * sinLon
        return 2 * radius * asin(min(1, h.squareRoot()))
    }

    /// The way from a to b, 0 to 360.
    public static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// How much to turn to go from one bearing to the other, -180 to 180: positive to the right.
    public static func angle(from a: Double, to b: Double) -> Double {
        var d = (b - a).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    public static func offset(_ start: Coordinate, bearing: Double, by distance: Double) -> Coordinate {
        let d = distance / radius, b = bearing * .pi / 180
        let lat1 = start.latitude * .pi / 180, lon1 = start.longitude * .pi / 180
        let lat2 = asin(sin(lat1) * cos(d) + cos(lat1) * sin(d) * cos(b))
        let lon2 = lon1 + atan2(sin(b) * sin(d) * cos(lat1), cos(d) - sin(lat1) * sin(lat2))
        return Coordinate(lat2 * 180 / .pi, lon2 * 180 / .pi)
    }

    /// Metres from the beginning of the line to each of its points.
    public static func cumulative(_ line: [Coordinate]) -> [Double] {
        var out: [Double] = [], total = 0.0
        out.reserveCapacity(line.count)
        for (i, c) in line.enumerated() {
            if i > 0 { total += distance(line[i - 1], c) }
            out.append(total)
        }
        return out
    }

    /// The turn a line makes at one of its points, seen from `reach` metres before to `reach` metres after, because a
    /// corner is often drawn as a small curve. Nil at the ends.
    public static func turnAngle(in line: [Coordinate], at index: Int, reach: Double = 25) -> Double? {
        guard index > 0, index < line.count - 1 else { return nil }
        let pivot = line[index]
        var before = index - 1, after = index + 1
        while before > 0, distance(line[before], pivot) < reach { before -= 1 }
        while after < line.count - 1, distance(pivot, line[after]) < reach { after += 1 }
        guard distance(line[before], pivot) > 1, distance(pivot, line[after]) > 1 else { return nil }
        return angle(from: bearing(line[before], pivot), to: bearing(pivot, line[after]))
    }
}
