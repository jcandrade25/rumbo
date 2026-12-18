import CoreText
import SwiftUI
import UIKit

/// The look of the app: its files. `Looks/Open` comes with the app and everything in it is free to share. Somebody can
/// add a folder `Private` to their own copy with other files under the same names, and those win.
enum Theme {
    private static let folders: [URL] = ["Private", "Open"].compactMap { name in
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name, isDirectory: true),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    static func file(_ path: String) -> URL? {
        folders.lazy.map { $0.appendingPathComponent(path) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    // MARK: Letters

    enum Letter: String { case menu, text, bold, digits, title }

    private static let letters: [String: String] = folders.reversed().reduce(into: [:]) { all, folder in
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("letters.json")),
              let names = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        all.merge(names) { _, new in new }
    }

    static func registerLetters() {
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent("fonts"), includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
        }
    }

    static func font(_ letter: Letter, _ size: CGFloat) -> Font {
        letters[letter.rawValue].map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: letter == .text ? .regular : .semibold)
    }

    /// The same letters, for what UIKit draws on the map.
    static func uiFont(_ letter: Letter, _ size: CGFloat) -> UIFont {
        letters[letter.rawValue].flatMap { UIFont(name: $0, size: size) } ?? .systemFont(ofSize: size, weight: letter == .text ? .regular : .semibold)
    }

    // MARK: Drawings

    private static let symbols = [
        "fuel": "fuelpump.fill", "food": "fork.knife", "workshop": "wrench.and.screwdriver.fill", "bank": "dollarsign", "shop": "cart.fill",
        "health": "cross.fill", "gym": "dumbbell.fill", "hotel": "bed.double.fill", "clothes": "tshirt.fill", "photo": "camera.fill",
        "bus": "bus.fill", "home": "house.fill", "work": "briefcase.fill", "mark": "mappin", "recent": "clock.fill", "place": "mappin.and.ellipse",
        "map": "map.fill", "route": "point.topleft.down.to.point.bottomright.curvepath.fill", "settings": "gearshape.fill",
        "search": "magnifyingglass", "voice": "speaker.wave.2.fill", "mute": "speaker.slash.fill", "close": "xmark", "me": "location.north.fill",
        "add": "plus", "toll": "banknote.fill", "warning": "exclamationmark.triangle.fill", "trash": "trash.fill", "star": "star.fill",
        "arrive": "flag.checkered", "ferry": "ferry.fill", "overview": "point.bottomleft.forward.to.point.topright.scurvepath.fill", "bookmark": "bookmark.fill",
        "pan": "arrow.up.and.down.and.arrow.left.and.right", "minus": "minus", "fastest": "bolt.fill",
    ]
    private static var drawn: [String: UIImage] = [:]

    /// A drawing in one colour, to be tinted.
    static func icon(_ name: String) -> UIImage {
        if let image = drawn[name] { return image }
        var image = file("icons/\(name).png").flatMap { UIImage(contentsOfFile: $0.path) }
        image = image ?? UIImage(systemName: symbols[name] ?? name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 48, weight: .bold))
        let ready = (image ?? UIImage()).withRenderingMode(.alwaysTemplate)
        drawn[name] = ready
        return ready
    }

    // MARK: Colours

    static let navy = UIColor(0x1E1E2A), ring = UIColor(0x36374A), soft = UIColor(0xAEB1C4), ink = UIColor(0x0D0D10)
    static let turquoise = UIColor(0x24EBD0), pink = UIColor(0xFF74A6), orange = UIColor(0xFEB101), plate = UIColor(0x006C4C), plateEdge = UIColor(0x2B9A78)
    static let night = UIColor(0x121833), day = UIColor(0xB7BCC1)

    /// The colour of each kind of place.
    static func colour(of picture: String) -> UIColor {
        switch picture {
        case "fuel": return UIColor(0xFFD464)
        case "food": return UIColor(0xFEB101)
        case "workshop": return UIColor(0x5ECDFF)
        case "bank": return UIColor(0x77D777)
        case "shop", "work": return UIColor(0xFF74A6)
        case "health": return UIColor(0xFF5B62)
        case "gym", "bus": return UIColor(0x9EB6F4)
        case "hotel", "clothes", "mark": return UIColor(0xC6A0F7)
        case "home": return UIColor(0x26F7DB)
        default: return UIColor(0xE9E6FF)
        }
    }
}

extension UIColor {
    convenience init(_ hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(_ hex: UInt32) { self.init(uiColor: UIColor(hex)) }
}

struct Icon: View {
    var name: String
    var size: CGFloat

    init(_ name: String, _ size: CGFloat) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(uiImage: Theme.icon(name)).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
