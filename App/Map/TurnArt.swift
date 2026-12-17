import RumboKit
import UIKit

/// The picture of a turn: a thick arrow that bends the way the car will go.
@MainActor
enum TurnArt {
    /// Black on the turquoise square, for the cards of the car.
    static func tile(_ step: Step, on route: Route?, side: CGFloat, scale: CGFloat) -> UIImage {
        picture(side, scale: scale) {
            Theme.turquoise.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side), cornerRadius: side * 0.17).fill()
            let space = side * 0.7, image = arrow(step, on: route, side: space)
            image.withTintColor(Theme.ink, renderingMode: .alwaysOriginal).draw(at: CGPoint(x: (side - space) / 2, y: (side - space) / 2))
        }
    }

    private static var drawn: [String: UIImage] = [:]

    /// In one colour, to be tinted. The screen asks for the same one every second, so it is kept.
    static func arrow(_ step: Step, on route: Route?, side: CGFloat) -> UIImage {
        let key = "\(route?.id.uuidString ?? "") \(step.turn) \(step.at) \(side)"
        if let image = drawn[key] { return image }
        if drawn.count > 40 { drawn = [:] }
        let image = draw(step, on: route, side: side)
        drawn[key] = image
        return image
    }

    private static func draw(_ step: Step, on route: Route?, side: CGFloat) -> UIImage {
        let name = "turn-\(step.turn.rawValue)"
        let own = step.roundabout || Theme.file("icons/\(name).png") == nil
        return picture(side) {
            if !own || step.turn.isArrival || step.turn == .ferry {
                let icon = own ? (step.turn == .ferry ? "ferry" : "arrive") : name
                return MarkerArt.stamp(Theme.icon(icon), at: CGPoint(x: side / 2, y: side / 2), side: side, colour: .black)
            }
            drawing(step, on: route).draw(in: side)
        }.withRenderingMode(.alwaysTemplate)
    }

    private static func picture(_ side: CGFloat, scale: CGFloat = 3, _ work: () -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in work() }
    }

    // MARK: Arrows

    private struct Drawing {
        /// The way the car goes, and where it points at the end, in degrees clockwise from up.
        var way = UIBezierPath()
        var end = 0.0
        /// The way it does not take.
        var other: UIBezierPath?
        var number = ""

        private static let thick: CGFloat = 15, thin: CGFloat = 10

        private var head: UIBezierPath {
            let base = way.currentPoint, angle = end * .pi / 180, head = UIBezierPath()
            let ahead = CGVector(dx: sin(angle), dy: -cos(angle)), aside = CGVector(dx: cos(angle), dy: sin(angle))
            head.move(to: CGPoint(x: base.x + ahead.dx * 24, y: base.y + ahead.dy * 24))
            head.addLine(to: CGPoint(x: base.x + aside.dx * 19, y: base.y + aside.dy * 19))
            head.addLine(to: CGPoint(x: base.x - aside.dx * 19, y: base.y - aside.dy * 19))
            head.close()
            return head
        }

        func draw(in side: CGFloat) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            var box = way.bounds.insetBy(dx: -Self.thick / 2, dy: -Self.thick / 2).union(head.bounds)
            if let other { box = box.union(other.bounds.insetBy(dx: -Self.thin / 2, dy: -Self.thin / 2)) }
            let scale = side / max(box.width, box.height)
            context.translateBy(x: side / 2, y: side / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -box.midX, y: -box.midY)
            if let other {
                UIColor(white: 0, alpha: 0.32).setStroke()
                other.lineWidth = Self.thin
                other.stroke()
            }
            UIColor.black.setStroke()
            UIColor.black.setFill()
            way.lineWidth = Self.thick
            way.lineJoinStyle = .round
            way.stroke()
            head.fill()
            if !number.isEmpty {
                let text = NSAttributedString(string: number, attributes: [.font: UIFont.systemFont(ofSize: 30, weight: .heavy), .foregroundColor: UIColor.black])
                text.draw(at: CGPoint(x: -text.size().width / 2, y: -text.size().height / 2))
            }
        }
    }

    private static func drawing(_ step: Step, on route: Route?) -> Drawing {
        if step.roundabout { return roundabout(step, on: route) }
        switch step.turn {
        case .uTurn: return back
        case .slightLeft: return bend(-40)
        case .left: return bend(-90)
        case .sharpLeft: return bend(-135)
        case .slightRight: return bend(40)
        case .right: return bend(90)
        case .sharpRight: return bend(135)
        case .keepLeft: return bend(-28, beside: 28)
        case .keepRight: return bend(28, beside: -28)
        case .exitLeft: return bend(-45, beside: 0)
        case .exit, .exitRight: return bend(45, beside: 0)
        case .merge: return bend(0, beside: 150)
        default: return bend(0)
        }
    }

    private static func ray(_ degrees: Double, _ length: Double) -> CGPoint {
        CGPoint(x: sin(degrees * .pi / 180) * length, y: -cos(degrees * .pi / 180) * length)
    }

    private static func bend(_ degrees: Double, beside: Double? = nil) -> Drawing {
        var out = Drawing(end: degrees)
        out.way.move(to: CGPoint(x: 0, y: 42))
        out.way.addLine(to: .zero)
        out.way.addLine(to: ray(degrees, 34))
        if let beside {
            let other = UIBezierPath()
            other.move(to: ray(beside, 6))
            other.addLine(to: ray(beside, 46))
            out.other = other
        }
        return out
    }

    private static var back: Drawing {
        let out = Drawing(end: 180)
        out.way.move(to: CGPoint(x: 18, y: 44))
        out.way.addLine(to: CGPoint(x: 18, y: 0))
        out.way.addArc(withCenter: .zero, radius: 18, startAngle: 0, endAngle: .pi, clockwise: false)
        out.way.addLine(to: CGPoint(x: -18, y: 12))
        return out
    }

    /// Around against the clock, as where cars drive on the right, and out at the exit.
    private static func roundabout(_ step: Step, on route: Route?) -> Drawing {
        let guess: [Turn: Double] = [.uTurn: -165, .left: -90, .sharpLeft: -130, .slightLeft: -45, .right: 90, .slightRight: 45, .sharpRight: 130]
        let angle = min(max(route?.roundaboutAngle(at: step.at) ?? guess[step.turn] ?? 0, -165), 150)
        let radius = 30.0
        var out = Drawing(end: angle)
        out.way.move(to: CGPoint(x: 0, y: radius + 30))
        out.way.addLine(to: CGPoint(x: 0, y: radius))
        out.way.addArc(withCenter: .zero, radius: radius, startAngle: .pi / 2, endAngle: (angle - 90) * .pi / 180, clockwise: false)
        out.way.addLine(to: ray(angle, radius + 18))
        out.other = UIBezierPath(arcCenter: .zero, radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        out.number = Int(step.exit) == nil ? "" : step.exit
        return out
    }
}
