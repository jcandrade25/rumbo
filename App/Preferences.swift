import RumboKit
import UIKit

/// What is chosen in Ajustes. Everything stays on the iPhone.
enum Preferences {
    enum Look: String, CaseIterable {
        case auto, day, night

        var title: String {
            switch self {
            case .auto: return "Automático"
            case .day: return "Día"
            case .night: return "Noche"
            }
        }
    }

    private static let defaults = UserDefaults.standard

    static var look: Look {
        get { Look(rawValue: defaults.string(forKey: "look") ?? "") ?? .auto }
        set { defaults.set(newValue.rawValue, forKey: "look") }
    }
    static var muted: Bool {
        get { defaults.bool(forKey: "muted") }
        set { defaults.set(newValue, forKey: "muted") }
    }
    static var quietTouches: Bool {
        get { defaults.bool(forKey: "quietTouches") }
        set { defaults.set(newValue, forKey: "quietTouches") }
    }
    static var avoidsTolls: Bool {
        get { defaults.bool(forKey: "avoidsTolls") }
        set { defaults.set(newValue, forKey: "avoidsTolls") }
    }
    static var avoidsHighways: Bool {
        get { defaults.bool(forKey: "avoidsHighways") }
        set { defaults.set(newValue, forKey: "avoidsHighways") }
    }
    /// Who says the turns: one of the voices of the game this copy has, or "" for Siri. A voice that is no longer there
    /// gives its place to the first one there is.
    static var voice: String {
        get { VoiceChoice.resolve(stored: defaults.string(forKey: "voice"), available: VoiceBook.voices.map(\.id)) }
        set { defaults.set(newValue, forKey: "voice") }
    }
    /// The trip drives itself, to see and hear one without moving.
    static var rehearses: Bool {
        get { defaults.bool(forKey: "rehearses") }
        set { defaults.set(newValue, forKey: "rehearses") }
    }

    /// `screen` is the look of the screen it is for: the car has its own.
    static func isDark(screen: UIUserInterfaceStyle) -> Bool {
        switch look {
        case .auto: return screen != .light
        case .day: return false
        case .night: return true
        }
    }
}
