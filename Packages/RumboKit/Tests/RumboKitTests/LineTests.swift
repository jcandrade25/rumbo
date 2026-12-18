import Testing
@testable import RumboKit

/// SplitMix64: the same numbers each time.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct LineTests {
    @Test func eachTurnHasItsLine() {
        for turn in [Turn.left, .slightLeft, .sharpLeft, .keepLeft, .exitLeft] { #expect(Step(turn, at: 0).voiceLine == .left) }
        for turn in [Turn.right, .slightRight, .sharpRight, .keepRight, .exitRight] { #expect(Step(turn, at: 0).voiceLine == .right) }
        for turn in [Turn.straight, .merge, .exit, .ferry] { #expect(Step(turn, at: 0).voiceLine == .straight) }
        #expect(Step(.uTurn, at: 0).voiceLine == .uturn)
        for turn in [Turn.arrive, .arriveLeft, .arriveRight] { #expect(Step(turn, at: 0).voiceLine == .almost) }
        #expect(Step(.depart, at: 0).voiceLine == nil)
    }

    @Test func roundaboutsHaveNone() {
        #expect(Step(.right, at: 0, roundabout: true, exit: "2").voiceLine == nil)
        #expect(Step(.uTurn, at: 0, roundabout: true).voiceLine == nil)
    }

    @Test func onlyTheLastCallOfATurnHasALine() throws {
        let route = try #require(Sample.town())
        #expect(Sample.calls(route, speed: 10).map(\.voiceLine) == [nil, .right, nil, .almost])
    }

    @Test func noClipsNoLine() {
        var deck = LineDeck()
        let none = deck.next(.left, count: 0)
        #expect(none == nil)
    }

    @Test func oneClipIsAlwaysIt() {
        var deck = LineDeck()
        let drawn = (0..<3).map { _ in deck.next(.left, count: 1) }
        #expect(drawn == [1, 1, 1])
    }

    @Test func neverTheSameTwiceInARow() {
        var deck = LineDeck(), random = Seeded(7)
        let drawn = (0..<200).compactMap { _ in deck.next(.right, count: 3, using: &random) }
        #expect(drawn.count == 200)
        #expect(zip(drawn, drawn.dropFirst()).allSatisfy { $0 != $1 })
        #expect(Set(drawn) == [1, 2, 3])
    }

    @Test func theFirstVoiceUnlessAnotherWasChosen() {
        #expect(VoiceChoice.resolve(stored: nil, available: ["a", "b"]) == "a")
        #expect(VoiceChoice.resolve(stored: "b", available: ["a", "b"]) == "b")
        #expect(VoiceChoice.resolve(stored: "", available: ["a", "b"]) == "") // Siri, chosen
    }

    @Test func aVoiceThatIsGone() {
        #expect(VoiceChoice.resolve(stored: "b", available: ["a"]) == "a")
        #expect(VoiceChoice.resolve(stored: "b", available: []) == "")
        #expect(VoiceChoice.resolve(stored: nil, available: []) == "")
    }

    /// Arriving at a walk: the last turn's line still sounds when the arrival comes. It waits, and nothing is lost.
    @Test func aLineWhileAnotherSoundsWaitsItsTurn() {
        var queue = LineQueue<String>()
        let first = queue.add(["turn", "almost-1"], urgent: false)
        let second = queue.add(["arrive", "arrive-2"], urgent: false)
        let after = (0..<4).map { _ in queue.ended() }
        #expect(first == "turn")
        #expect(second == nil) // something sounds
        #expect(after == ["almost-1", "arrive", "arrive-2", nil])
        #expect(queue.isIdle)
    }

    @Test func anUrgentLineCutsWhatSoundsAndWhatWaits() {
        var queue = LineQueue<String>()
        _ = queue.add(["start", "start-1"], urgent: false)
        _ = queue.add(["reroute", "wrongway-1"], urgent: false)
        let now = queue.add(["turn", "right-2"], urgent: true)
        let after = (0..<2).map { _ in queue.ended() }
        #expect(now == "turn")
        #expect(after == ["right-2", nil])
    }

    @Test func aLineWithNothingToPlayStartsNothing() {
        var queue = LineQueue<String>()
        let none = queue.add([], urgent: false)
        #expect(none == nil)
        #expect(queue.isIdle)
    }

    @Test func clearingLeavesNothing() {
        var queue = LineQueue<String>()
        _ = queue.add(["turn", "left-1"], urgent: false)
        queue.clear()
        let next = queue.ended()
        #expect(queue.isIdle)
        #expect(next == nil)
    }
}
