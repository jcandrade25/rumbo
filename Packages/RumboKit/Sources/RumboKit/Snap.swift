import Foundation

/// Where an icon near the cursor comes from, in the order the cursor prefers them: ours (home, work, the marks and the
/// destination), then the map's icons, then its dots.
public enum SnapLayer: Int, Sendable { case ours, map, dots }

/// One icon near the cursor.
public struct SnapCandidate: Equatable, Sendable {
    /// The mark's id, or "<layer>|<name>|<lat>,<lon>" for one of the map's.
    public var key: String
    public var layer: SnapLayer
    /// Points from the cursor.
    public var dx: Double, dy: Double

    public init(key: String, layer: SnapLayer, dx: Double, dy: Double) {
        self.key = key
        self.layer = layer
        self.dx = dx
        self.dy = dy
    }

    var distance: Double { (dx * dx + dy * dy).squareRoot() }
}

/// Which icon the cursor takes when it stops near some.
public enum Snap {
    /// How near an icon has to be on the phone, in points.
    public static let phoneReach = 30.0

    /// Ours before the map's icons before its dots, then the nearest, then the first one given; only within `reach`
    /// (an icon right at it counts), and never `leaving`, the one the cursor is moving away from.
    public static func pick(_ candidates: [SnapCandidate], reach: Double, leaving: String? = nil) -> SnapCandidate? {
        candidates.enumerated()
            .filter { $0.element.key != leaving && $0.element.distance <= reach }
            .min { ($0.element.layer.rawValue, $0.element.distance, $0.offset) < ($1.element.layer.rawValue, $1.element.distance, $1.offset) }?
            .element
    }
}
