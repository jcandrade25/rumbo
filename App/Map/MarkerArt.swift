import UIKit

/// The marks of the map, drawn by the app: square pins with a black edge, the car, the cursor and the destination.
@MainActor
enum MarkerArt {
    /// Every picture the map styles ask for by name.
    static let names = ["fuel", "food", "workshop", "bank", "shop", "health", "gym", "hotel", "clothes", "photo", "bus", "home", "work", "mark", "place", "dot", "destination"]
    private static var drawn: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage {
        if let image = drawn[name] { return image }
        let image: UIImage
        switch name {
        case "dot": image = dot
        case "destination": image = destination
        default: image = pin(name)
        }
        drawn[name] = image
        return image
    }

    private static func draw(_ width: CGFloat, _ height: CGFloat, scale: CGFloat = 3, _ work: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { work($0.cgContext) }
    }

    /// An icon in one colour, as large as it fits in a square around a point.
    static func stamp(_ icon: UIImage, at center: CGPoint, side: CGFloat, colour: UIColor) {
        let size = icon.size, scale = side / max(size.width, size.height, 1)
        let box = CGRect(x: center.x - size.width * scale / 2, y: center.y - size.height * scale / 2, width: size.width * scale, height: size.height * scale)
        icon.withTintColor(colour, renderingMode: .alwaysOriginal).draw(in: box)
    }

    private static func shine(_ context: CGContext, from top: UIColor, to bottom: UIColor, in path: UIBezierPath) {
        guard let gradient = CGGradient(colorsSpace: nil, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil) else { return }
        context.saveGState()
        path.addClip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        context.restoreGState()
    }

    private static func pin(_ name: String) -> UIImage {
        draw(34, 41) { context in
            let box = CGRect(x: 3, y: 3, width: 28, height: 28)
            let square = UIBezierPath(roundedRect: box, cornerRadius: 7.5), tip = UIBezierPath()
            tip.move(to: CGPoint(x: box.midX - 5.5, y: box.maxY - 0.5))
            tip.addLine(to: CGPoint(x: box.midX, y: box.maxY + 6))
            tip.addLine(to: CGPoint(x: box.midX + 5.5, y: box.maxY - 0.5))
            tip.close()
            Theme.ink.setStroke()
            for path in [square, tip] {
                path.lineWidth = 5
                path.lineJoinStyle = .round
                path.stroke()
            }
            Theme.colour(of: name).setFill()
            square.fill()
            tip.fill()
            shine(context, from: UIColor(white: 1, alpha: 0.2), to: UIColor(white: 1, alpha: 0), in: square)
            stamp(Theme.icon(name), at: CGPoint(x: box.midX, y: box.midY), side: 19, colour: Theme.ink)
        }
    }

    /// The pin without its tip, for the lists and the alerts of a car.
    static func badge(_ name: String, scale: CGFloat) -> UIImage {
        draw(44, 44, scale: scale) { _ in
            let square = UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: 40, height: 40), cornerRadius: 10)
            Theme.colour(of: name).setFill()
            square.fill()
            Theme.ink.setStroke()
            square.lineWidth = 3
            square.stroke()
            stamp(Theme.icon(name), at: CGPoint(x: 22, y: 22), side: 26, colour: Theme.ink)
        }
    }

    private static var dot: UIImage {
        draw(12, 12) { _ in
            let square = UIBezierPath(roundedRect: CGRect(x: 2.5, y: 2.5, width: 7, height: 7), cornerRadius: 2)
            Theme.ink.setStroke()
            square.lineWidth = 2.6
            square.stroke()
            UIColor(0xE9E6FF).setFill()
            square.fill()
        }
    }

    private static func circle(_ middle: CGFloat, _ radius: CGFloat) -> UIBezierPath {
        UIBezierPath(arcCenter: CGPoint(x: middle, y: middle), radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
    }

    /// Four arcs around a point: the cursor.
    private static func arcs(_ middle: CGFloat, radius: CGFloat, colour: UIColor, width: CGFloat) {
        for quarter in 0..<4 {
            let angle = CGFloat(quarter) * .pi / 2
            for (size, ink) in [(width + 2, UIColor(0x080A10).withAlphaComponent(0.85)), (width, colour)] {
                let arc = UIBezierPath(arcCenter: CGPoint(x: middle, y: middle), radius: radius, startAngle: angle - 0.56, endAngle: angle + 0.56, clockwise: true)
                arc.lineWidth = size
                ink.setStroke()
                arc.stroke()
            }
        }
    }

    /// Only the icon, for the buttons of a car.
    static func plain(_ name: String, side: CGFloat, scale: CGFloat) -> UIImage {
        draw(side, side, scale: scale) { _ in
            stamp(Theme.icon(name), at: CGPoint(x: side / 2, y: side / 2), side: side, colour: .white)
        }.withRenderingMode(.alwaysTemplate)
    }

    /// The car: a white arrow in a black circle.
    static let car = draw(46, 46) { _ in
        let body = circle(23, 13)
        UIColor(0x1D1D21).setFill()
        body.fill()
        UIColor(0x08080A).setStroke()
        body.lineWidth = 2
        body.stroke()
        let rim = circle(23, 10.9)
        UIColor(white: 1, alpha: 0.16).setStroke()
        rim.lineWidth = 1
        rim.stroke()
        stamp(Theme.icon("me"), at: CGPoint(x: 23, y: 22.2), side: 15.5, colour: .white)
    }

    static let cursor = draw(46, 46) { _ in arcs(23, radius: 19.5, colour: .white, width: 2.6) }
    /// The cursor closed on something it is stuck to.
    static let cursorHeld = draw(46, 46) { _ in arcs(23, radius: 15.5, colour: .white, width: 3) }

    private static var destination: UIImage {
        draw(54, 54) { context in
            let body = circle(27, 15), star = UIBezierPath()
            Theme.ink.setStroke()
            body.lineWidth = 4
            body.stroke()
            shine(context, from: UIColor(0x5DFBE6), to: UIColor(0x17D3BA), in: body)
            for i in 0..<10 {
                let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5, reach: CGFloat = i % 2 == 0 ? 10.6 : 4.5
                let point = CGPoint(x: 27 + reach * cos(angle), y: 27.6 + reach * sin(angle))
                if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.close()
            Theme.ink.setFill()
            star.fill()
            arcs(27, radius: 23, colour: Theme.colour(of: "home"), width: 3)
        }
    }
}
