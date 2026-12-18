import Testing
@testable import RumboKit

struct SnapTests {
    private func icon(_ key: String, _ layer: SnapLayer, _ dx: Double, _ dy: Double = 0) -> SnapCandidate {
        SnapCandidate(key: key, layer: layer, dx: dx, dy: dy)
    }

    @Test func oursWinOverNearerIcons() {
        #expect(Snap.pick([icon("fuel", .map, 2), icon("home", .ours, 25, 5), icon("bar", .dots, 1)], reach: 30)?.key == "home")
    }

    @Test func theMapsIconsWinOverItsDots() {
        #expect(Snap.pick([icon("bar", .dots, 3), icon("bank", .map, 20)], reach: 30)?.key == "bank")
    }

    @Test func theNearestOfItsLayer() {
        #expect(Snap.pick([icon("far", .map, 20), icon("near", .map, 0, -10)], reach: 30)?.key == "near")
    }

    @Test func theEdgeCountsAndBeyondDoesNot() {
        #expect(Snap.pick([icon("edge", .map, 18, 24)], reach: 30)?.key == "edge") // 30 points away
        #expect(Snap.pick([icon("out", .map, 30.01)], reach: 30) == nil)
    }

    @Test func theOneJustLeftDoesNotCount() {
        #expect(Snap.pick([icon("left", .ours, 5), icon("next", .map, 12)], reach: 30, leaving: "left")?.key == "next")
    }

    @Test func aTieKeepsTheFirst() {
        #expect(Snap.pick([icon("a", .dots, 10), icon("b", .dots, -10)], reach: 30)?.key == "a")
    }

    @Test func nothingNear() {
        #expect(Snap.pick([], reach: 30) == nil)
        #expect(Snap.pick([icon("far", .ours, 100)], reach: 30) == nil)
    }
}
