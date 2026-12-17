import Foundation

/// Reads the sentences Apple writes in Spanish, in its two wordings: "Da vuelta a la derecha por Carrera 4" in Latin
/// America and "Gira a la derecha por Carrera 4" in Spain.
public enum Directions {
    private static let sentence = #/^(?<action>.+?)(?: (?<link>por|para incorporarte a|en(?= (?!U\b)[\p{Lu}\d])) (?<road>.+?))?(?: (?:hacia|en dirección a) (?<signs>.+))?$/#
    private static let ordinals = ["primera", "segunda", "tercera", "cuarta", "quinta", "sexta", "septima", "octava", "novena", "decima"]

    /// `angle` is the turn the route makes there, for sentences that do not tell the side.
    public static func step(_ text: String, angle: Double? = nil, at: Double = 0) -> Step {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = text.wholeMatch(of: sentence) else { return Step(Turn(angle: angle), at: at, phrase: text) }
        var action = String(match.action), road = match.road.map(String.init) ?? "", link = match.link.map(String.init) ?? ""
        if action.hasPrefix("Incorpórate a ") {
            road = String(action.dropFirst("Incorpórate a ".count))
            action = "Incorpórate"
            link = "a"
        }
        let plain = action.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        func has(_ words: String...) -> Bool { words.contains { plain.contains($0) } }
        let right = has("derecha"), left = has("izquierda"), round = has("glorieta", "rotonda")
        func side(_ toRight: Turn, _ toLeft: Turn, _ neither: Turn? = nil) -> Turn {
            right ? toRight : left ? toLeft : neither ?? Turn(angle: angle)
        }

        var exit = "", turn: Turn?
        if has("tu destino", "preparate para estacionar", "preparate para aparcar", "llegaste", "has llegado") {
            return Step(side(.arriveRight, .arriveLeft, .arrive), at: at)
        } else if has("vuelta en u", "cambio de sentido") {
            turn = .uTurn
        } else if round, let n = ordinals.firstIndex(where: { plain.contains("la \($0) salida") }) {
            exit = String(n + 1)
            turn = Turn(angle: angle)
        } else if has("toma la salida") {
            exit = action.firstMatch(of: #/salida (\d[\w-]*)/#).map { String($0.1) } ?? ""
            turn = side(.exitRight, .exitLeft, .exit)
        } else if has("mantente") {
            turn = side(.keepRight, .keepLeft)
        } else if has("amplia", "abierta") {
            turn = side(.slightRight, .slightLeft)
        } else if has("cerrada") {
            turn = side(.sharpRight, .sharpLeft)
        } else if has("ferri", "ferry", "transbordador") {
            turn = .ferry
        } else if has("incorporate") {
            turn = .merge
        } else if right != left, has("vuelta", "gira") {
            turn = side(.right, .left)
        } else if has("continua", "sigue") {
            turn = .straight
        }
        guard let turn else { return Step(Turn(angle: angle), at: at, phrase: text) }
        return Step(turn, at: at, roundabout: round, exit: exit, road: road,
                    onto: onto(road, link: link, signs: match.signs.map(String.init) ?? "", parking: plain.contains("para entrar")))
    }

    /// A warning about a whole route. Its word for tolls is the Mexican one, and here "cuotas" are instalments.
    public static func notice(_ text: String) -> String { text.replacingOccurrences(of: "Requiere cuotas", with: "Tiene peajes") }

    private static func onto(_ road: String, link: String, signs: String, parking: Bool) -> String {
        if parking { return "para entrar al parqueadero" }
        if road.isEmpty { return signs.isEmpty ? "" : "hacia " + signs }
        switch link {
        case "a": return "a " + Words.withArticle(road)
        case "para incorporarte a": return "hacia " + Words.withArticle(road)
        case "en": return "en " + Words.withArticle(road)
        default: return "por " + Words.withArticle(road)
        }
    }
}

/// A stretch of a route as Apple gives it: its words are about the turn at its END.
public struct Leg: Sendable {
    public var text: String
    public var line: [Coordinate]

    public init(_ text: String, line: [Coordinate]) {
        self.text = text
        self.line = line
    }
}

extension Route {
    /// Nil when there is no line to follow.
    public init?(name: String, distance: Double, time: Double, legs: [Leg], notices: [String] = [], hasTolls: Bool = false) {
        var line: [Coordinate] = [], ends: [(text: String, index: Int)] = []
        for leg in legs {
            line += line.last != nil && line.last == leg.line.first ? Array(leg.line.dropFirst()) : leg.line
            if !leg.text.isEmpty, !line.isEmpty { ends.append((leg.text, line.count - 1)) }
            // What comes after parking is a walk.
            if Directions.step(leg.text).turn.isArrival { break }
        }
        guard line.count > 1 else { return nil }
        let metres = Geometry.cumulative(line)
        var steps: [Step] = []
        for (i, end) in ends.enumerated() {
            let last = i + 1 == ends.count
            let step = Directions.step(end.text, angle: Geometry.turnAngle(in: line, at: end.index), at: metres[end.index])
            if step.roundabout, step.turn != .uTurn, !step.exit.isEmpty, !last {
                let angle = Self.across(line, metres, at: end.index, upTo: ends[i + 1].index)
                steps.append(Directions.step(end.text, angle: angle, at: metres[end.index]))
            } else {
                steps.append(step)
            }
        }
        if steps.last?.turn.isArrival != true { steps.append(Step(.arrive, at: metres[metres.count - 1])) }
        self.init(name: name, distance: distance, time: time, line: line, steps: steps, notices: notices, hasTolls: hasTolls)
    }

    /// Where a roundabout leaves, seen from its entrance: the line turns right there whatever exit it takes.
    private static func across(_ line: [Coordinate], _ metres: [Double], at index: Int, upTo limit: Int) -> Double? {
        var before = index, after = index
        while before > 0, metres[index] - metres[before] < 25 { before -= 1 }
        while after < limit, metres[after] - metres[index] < 150 { after += 1 }
        guard before < index, Geometry.distance(line[index], line[after]) > 10 else { return nil }
        return Geometry.angle(from: Geometry.bearing(line[before], line[index]), to: Geometry.bearing(line[index], line[after]))
    }
}
