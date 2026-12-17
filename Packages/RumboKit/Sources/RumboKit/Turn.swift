import Foundation

public enum Turn: String, Codable, CaseIterable, Sendable {
    case depart, straight
    case slightLeft, left, sharpLeft, keepLeft
    case slightRight, right, sharpRight, keepRight
    case uTurn
    case exit, exitLeft, exitRight, merge
    case ferry
    case arrive, arriveLeft, arriveRight

    public var isArrival: Bool { self == .arrive || self == .arriveLeft || self == .arriveRight }

    /// What the line of the route does, for directions whose words say nothing.
    public init(angle: Double?) {
        guard let angle else { self = .straight; return }
        switch (abs(angle), angle > 0) {
        case (..<22, _): self = .straight
        case (..<50, let right): self = right ? .slightRight : .slightLeft
        case (..<125, let right): self = right ? .right : .left
        case (..<165, let right): self = right ? .sharpRight : .sharpLeft
        default: self = .uTurn
        }
    }
}

extension Step {
    /// "Gira a la derecha".
    public var action: String {
        if !phrase.isEmpty { return phrase }
        if roundabout {
            if let n = Int(exit), turn != .uTurn { return "En la glorieta, toma la \(Words.ordinal(n)) salida" }
            return "En la glorieta, \(turn.action.startingLow)"
        }
        if !exit.isEmpty { return turn.action.replacingOccurrences(of: "la salida", with: "la salida \(exit)") }
        return turn.action
    }

    /// For a card that is read at a glance, with the road in another line: "Glorieta, 3.ª salida".
    public var headline: String { roundabout && phrase.isEmpty ? numbered ?? turn.action : action }

    /// For the turn after the next one: its road, or what to do.
    public var brief: String { road.isEmpty ? headline.startingLow : road }

    /// "Glorieta, 3.ª salida", "Salida 14B". Nil when there is no number to look for.
    private var numbered: String? {
        guard phrase.isEmpty, !exit.isEmpty else { return nil }
        if roundabout { return Int(exit).flatMap { turn == .uTurn ? nil : "Glorieta, \($0).ª salida" } }
        return turn.action.contains("la salida") ? "Salida \(exit)" : nil
    }

    /// What a card may say, the best first. With `fits`, the first one that fits in it and, in case there was less room, the
    /// shorter ones: of all that it gets, the car shows the longest that it can.
    public func variants(that fits: (String) -> Bool = { _ in true }) -> [String] {
        let roads = Words.forms(road)
        let ontos = onto.isEmpty ? [] : onto.hasSuffix(road) ? roads.map { String(onto.dropLast(road.count)) + $0 } : [onto]
        let names = ontos.map(\.startingHigh), signs = road.isEmpty ? [] : roads
        var all = ontos.map { "\(action) \($0)" }
        if let numbered { // the driver counts the exits or looks for the sign, whatever the road is called
            all += ontos.map { "\(numbered) \($0)" } + [action, numbered] + names + signs
        } else {
            let short = phrase.isEmpty ? turn.short ?? (roundabout ? turn.action : nil) : nil
            all += names + [action] + signs + [short].compactMap { $0 }
        }
        let best = all.first(where: fits) ?? all.min { $0.count < $1.count } ?? action
        return [best] + all.filter { $0.count < best.count }
    }
}

extension Turn {
    var action: String {
        switch self {
        case .depart: return "Comienza la ruta"
        case .straight: return "Sigue derecho"
        case .slightLeft: return "Gira levemente a la izquierda"
        case .left: return "Gira a la izquierda"
        case .sharpLeft: return "Gira cerrado a la izquierda"
        case .keepLeft: return "Mantente a la izquierda"
        case .slightRight: return "Gira levemente a la derecha"
        case .right: return "Gira a la derecha"
        case .sharpRight: return "Gira cerrado a la derecha"
        case .keepRight: return "Mantente a la derecha"
        case .uTurn: return "Da la vuelta en U"
        case .exit: return "Toma la salida"
        case .exitLeft: return "Toma la salida a la izquierda"
        case .exitRight: return "Toma la salida a la derecha"
        case .merge: return "Incorpórate"
        case .ferry: return "Toma el ferri"
        case .arrive: return "Llegas a tu destino"
        case .arriveLeft: return "Tu destino está a la izquierda"
        case .arriveRight: return "Tu destino está a la derecha"
        }
    }

    /// Only for the long ones.
    var short: String? {
        switch self {
        case .slightLeft: return "Leve a la izquierda"
        case .sharpLeft: return "Cerrado a la izquierda"
        case .keepLeft: return "Por la izquierda"
        case .slightRight: return "Leve a la derecha"
        case .sharpRight: return "Cerrado a la derecha"
        case .keepRight: return "Por la derecha"
        case .exitLeft: return "Salida a la izquierda"
        case .exitRight: return "Salida a la derecha"
        case .arriveLeft: return "Destino a la izquierda"
        case .arriveRight: return "Destino a la derecha"
        default: return nil
        }
    }
}

/// Spanish for the screen and for the voice.
public enum Words {
    private static let feminine: Set<String> = [
        "calle", "cl", "carrera", "cra", "kr", "avenida", "av", "ave", "autopista", "autovia", "transversal", "diagonal", "via", "variante",
        "circunvalar", "carretera", "ronda", "glorieta", "rotonda", "plaza", "ruta", "troncal", "calzada", "perimetral", "rambla", "travesia",
        "aut", "tv", "dg", "carr",
    ]
    private static let masculine: Set<String> = [
        "paseo", "camino", "puente", "tunel", "anillo", "bulevar", "boulevard", "callejon", "pasaje", "corredor", "viaducto", "parque", "aeropuerto",
    ]

    /// "la Carrera 4", "el Puente Román", and the name alone when its first word does not tell.
    public static func withArticle(_ road: String) -> String {
        let first = road.split(whereSeparator: { $0 == " " || $0 == "." }).first.map(String.init) ?? ""
        // Highways known by a number: "25", "M-40".
        if first.first?.isNumber == true { return "la vía " + road }
        if first.contains(where: \.isNumber), first.first?.isUppercase == true { return "la " + road }
        let plain = first.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        if feminine.contains(plain) { return "la " + road }
        if masculine.contains(plain) { return "el " + road }
        return road
    }

    private static let shorter = ["Avenida": "Av.", "Carrera": "Cra.", "Autopista": "Aut.", "Transversal": "Tv.", "Diagonal": "Dg.", "Carretera": "Carr."]

    /// A road in full and, when there is one, the short way of writing it: "Avenida San Martín", "Av. San Martín".
    public static func forms(_ road: String) -> [String] {
        let first = road.prefix { $0 != " " }
        return [road] + (shorter[String(first)].map { [$0 + road.dropFirst(first.count)] } ?? [])
    }

    /// Its name alone, "Blas de Lezo", for where not even the short way fits. Nil when it has none, or only a number.
    private static func bare(_ road: String) -> String? {
        let words = road.split(separator: " ").map(String.init)
        guard let kind = words.first, shorter[kind] != nil || kind == "Calle" else { return nil }
        let name = words.dropFirst().drop { ["de", "del", "la", "las", "los", "a", "al"].contains($0) }
        guard let first = name.first, first.first?.isNumber == false || name.dropFirst().first == "de" else { return nil } // "30 de Agosto"
        return name.joined(separator: " ")
    }

    /// Words in lines of at most that width. A word is never cut.
    public static func lines(_ words: String, width: Double, measure: (String) -> Double) -> [String] {
        words.split(separator: " ").reduce(into: []) { lines, word in
            if let longer = lines.last.map({ "\($0) \(word)" }), measure(longer) <= width { lines[lines.count - 1] = longer } else { lines.append(String(word)) }
        }
    }

    /// How a route is told from the others. The car shows the first one that fits.
    public static func through(_ road: String) -> [String] { forms(road).map { "Por " + withArticle($0) } + forms(road) + [bare(road)].compactMap { $0 } }

    static func ordinal(_ n: Int) -> String {
        let words = ["primera", "segunda", "tercera", "cuarta", "quinta", "sexta", "séptima", "octava"]
        return words.indices.contains(n - 1) ? words[n - 1] : "\(n).ª"
    }

    private static func decimal(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10),\(tenths % 10)"
    }

    /// "320 m", "1,2 km", "18 km".
    public static func distance(_ metres: Double) -> String {
        let m = max(metres, 0), tens = Int((m / 10).rounded()) * 10
        if tens < 1000 { return "\(tens) m" }
        return m < 9_950 ? "\(decimal(m / 1000)) km" : "\(Int((m / 1000).rounded())) km"
    }

    /// "12 min", "1 h 5 min".
    public static func time(_ seconds: Double) -> String {
        let minutes = max(Int((seconds / 60).rounded()), 1)
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// "12 minutos", "una hora y 5 minutos".
    public static func spoken(time seconds: Double) -> String {
        let all = max(Int((seconds / 60).rounded()), 1), hours = all / 60, minutes = all % 60
        let h = hours == 1 ? "una hora" : "\(hours) horas", m = minutes == 1 ? "un minuto" : "\(minutes) minutos"
        if hours == 0 { return m }
        return minutes == 0 ? h : "\(h) y \(m)"
    }

    /// As it is said, in steps of fifty metres: "300 metros", "un kilómetro", "1,5 kilómetros".
    public static func spoken(_ metres: Double) -> String {
        let fifties = Int((metres / 50).rounded()) * 50
        if fifties < 1000 { return "\(max(fifties, 50)) metros" }
        if metres >= 9_950 { return "\(Int((metres / 1000).rounded())) kilómetros" }
        let text = decimal(metres / 1000)
        return text == "1" ? "un kilómetro" : "\(text) kilómetros"
    }
}
