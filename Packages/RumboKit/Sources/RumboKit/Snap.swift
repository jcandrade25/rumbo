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

    /// The bits of MapLibre's reasons for a move (`MLNCameraChangeReason`): any of the hand's gestures, and the touch that
    /// stopped a glide on its way.
    static let hand: UInt = 0b1_1111_1100, stopped: UInt = 1 << 16

    /// Whether the cursor looks for something to stick to now that the map stopped, from MapLibre's reason: after a hand
    /// moved it, but not when a finger caught it while it still glided, because that finger is still down.
    public static func sticks(after reason: UInt) -> Bool {
        reason & hand != 0 && reason & stopped == 0
    }

    /// How wide the box can be to the right of the cursor: from `gap` past it to 8 points before `edge`. It never goes to
    /// the other side, where the phone has its buttons; a name that does not fit takes a second line.
    public static func labelRoom(cursor: Double, gap: Double, edge: Double) -> Double {
        max(edge - 8 - (cursor + gap), 0)
    }

    /// How far from the cursor the box goes in the car, across and down. While the knob moves the map, CarPlay draws a round
    /// arrow in the middle of each side, the right one on the cursor's height and the bottom one under it: the box goes past
    /// both. They are 35 points across on a car 240 points high (800 x 480 pixels, two to a point), and taken to be as big
    /// on the glass on a car with more points.
    public static func carLabelGap(height: Double) -> Double {
        max(24, (height / 10).rounded())
    }
}
