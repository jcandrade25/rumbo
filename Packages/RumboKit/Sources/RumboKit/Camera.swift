import Foundation

/// How close the map is while driving: near when slow, further out at speed, and nearer again before a turn. The curve
/// comes from Horizon Maps for Android, by way of Horizon for iOS. Zoom levels are MapLibre's.
public enum DrivingCamera {
    private static let speeds: [Double] = [0, 4, 8, 11, 13.4, 17, 22, 27, 31, 36]
    private static let zooms: [Double] = [18.7, 18.5, 18.2, 17.9, 17.6, 17.1, 16.6, 16.2, 15.9, 15.6]
    static let closest = 18.7, furthest = 13.0
    /// Degrees the map leans back while driving.
    public static let pitch = 56.0

    static func zoom(atSpeed speed: Double) -> Double {
        guard speed.isFinite, speed < speeds[speeds.count - 1] else { return zooms[zooms.count - 1] }
        guard speed > 0, let i = speeds.firstIndex(where: { speed <= $0 }), i > 0 else { return zooms[0] }
        let t = (speed - speeds[i - 1]) / (speeds[i] - speeds[i - 1])
        return zooms[i - 1] + (zooms[i] - zooms[i - 1]) * t
    }

    /// `nudge` is what the + and - buttons added. `wider` takes the map back on a small screen.
    public static func zoom(speed: Double, toTurn: Double?, nudge: Double = 0, wider: Double = 0) -> Double {
        var zoom = zoom(atSpeed: speed) - 0.45 - wider
        if let toTurn, toTurn.isFinite {
            zoom += 0.38 * min(max((650 - toTurn) / 650, 0), 1)
            if speed > 18 { zoom -= 0.3 * min(max((toTurn - 2500) / 2500, 0), 1) }
        }
        return min(max(zoom + nudge, furthest), closest)
    }
}
