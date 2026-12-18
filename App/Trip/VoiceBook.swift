import Foundation
import RumboKit

/// The voices of the game that this copy of the app has, in `voices/` of its look: `voices.json` says which, and each
/// one has its clips, `<voice>/<line>-<n>.m4a`. The public copy has none, and then Siri says everything.
enum VoiceBook {
    struct Voice: Decodable, Hashable {
        let id: String
        let name: String
    }

    static let voices: [Voice] = {
        guard let file = Theme.file("voices/voices.json"), let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Voice].self, from: data)) ?? []
    }()

    /// Siri first, then the voices.
    static var choices: [Voice] { [Voice(id: "", name: "Siri")] + voices }

    /// How many clips each voice has for each moment: as many as there are one after the other from 1. Counted the first
    /// time something asks.
    private static let counts: [String: Int] = {
        var counts: [String: Int] = [:]
        for voice in voices {
            for line in VoiceLine.allCases {
                var count = 0
                while Theme.file(path(line, of: voice.id, count + 1)) != nil { count += 1 }
                counts["\(voice.id)/\(line.rawValue)"] = count
            }
        }
        return counts
    }()

    /// A clip of that voice for that moment, `voices/<voice>/<line>-<n>.m4a`; nil when it has none.
    static func clip(_ line: VoiceLine, of voice: String, deck: inout LineDeck) -> URL? {
        guard let number = deck.next(line, count: counts["\(voice)/\(line.rawValue)"] ?? 0) else { return nil }
        return Theme.file(path(line, of: voice, number))
    }

    private static func path(_ line: VoiceLine, of voice: String, _ number: Int) -> String {
        "voices/\(voice)/\(line.rawValue)-\(number).m4a"
    }
}
