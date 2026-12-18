import Foundation

/// The moments a voice of the game has lines for. The rest of what the voice says, it does not say.
public enum VoiceLine: String, CaseIterable, Sendable {
    case start, left, right, straight, uturn, almost, arrive, wrongway
}

extension Step {
    /// The line that goes with the last call of this turn. Roundabouts have none: their exit is what matters, and no line
    /// of the game says it.
    public var voiceLine: VoiceLine? {
        guard !roundabout else { return nil }
        switch turn {
        case .left, .slightLeft, .sharpLeft, .keepLeft, .exitLeft: return .left
        case .right, .slightRight, .sharpRight, .keepRight, .exitRight: return .right
        case .straight, .merge, .exit, .ferry: return .straight
        case .uTurn: return .uturn
        case .arrive, .arriveLeft, .arriveRight: return .almost
        case .depart: return nil
        }
    }
}

/// Which of the clips of a moment comes next: any of them, never the one just heard.
public struct LineDeck: Sendable {
    private var last: [VoiceLine: Int] = [:]

    public init() {}

    /// Which of `count` clips (1...count) to play for that moment, at random, never the last one twice in a row.
    public mutating func next<R: RandomNumberGenerator>(_ line: VoiceLine, count: Int, using random: inout R) -> Int? {
        guard count > 0 else { return nil }
        let pick: Int
        if count == 1 {
            pick = 1
        } else if let before = last[line], (1...count).contains(before) {
            let other = Int.random(in: 1...(count - 1), using: &random)
            pick = other >= before ? other + 1 : other
        } else {
            pick = Int.random(in: 1...count, using: &random)
        }
        last[line] = pick
        return pick
    }

    /// The same, with the system's generator.
    public mutating func next(_ line: VoiceLine, count: Int) -> Int? {
        var random = SystemRandomNumberGenerator()
        return next(line, count: count, using: &random)
    }
}

/// The order in which a voice of the game plays its files: each line is its sound and then its clip, one file at a time,
/// never two at once. A line that comes while another sounds waits its turn; an urgent one cuts what sounds and what waits.
public struct LineQueue<File: Equatable & Sendable>: Sendable {
    public private(set) var playing: File?
    private var waiting: [File] = []

    public init() {}

    public var isIdle: Bool { playing == nil && waiting.isEmpty }

    /// A line comes: the file to start now, if one has to start. With `urgent`, whatever sounded is to be stopped.
    public mutating func add(_ files: [File], urgent: Bool) -> File? {
        if urgent { clear() }
        waiting += files
        return playing == nil ? advance() : nil
    }

    /// The file that was playing ended, or could not play: the next one to start, if any.
    public mutating func ended() -> File? {
        playing = nil
        return advance()
    }

    public mutating func clear() {
        playing = nil
        waiting = []
    }

    private mutating func advance() -> File? {
        guard !waiting.isEmpty else { return nil }
        playing = waiting.removeFirst()
        return playing
    }
}

/// Which voice speaks: the name of one of the voices this copy of the app has, or "" for Siri.
public enum VoiceChoice {
    /// "" is Siri. The stored one if this copy has it, else the first voice it has, else Siri.
    public static func resolve(stored: String?, available: [String]) -> String {
        if stored == "" { return "" }
        if let stored, available.contains(stored) { return stored }
        return available.first ?? ""
    }
}
