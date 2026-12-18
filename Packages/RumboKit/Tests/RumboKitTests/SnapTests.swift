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

    /// MapLibre's reasons for a move, as its bits (`MLNCameraChangeReason.h`).
    private let programmatic: UInt = 1 << 0, pan: UInt = 1 << 2, pinch: UInt = 1 << 3, cancelled: UInt = 1 << 16

    @Test func aHandThatMovedTheMapSticks() {
        #expect(Snap.sticks(after: pan))
        #expect(Snap.sticks(after: pinch))
    }

    /// A finger that catches the map while it still glides stops it, and the map says so with the glide's hand in the
    /// reason: the finger is still down, so nothing sticks yet.
    @Test func aHandThatStopsAGlideDoesNotStick() {
        #expect(!Snap.sticks(after: pan | cancelled))
    }

    @Test func theAppMovingTheMapDoesNotStick() {
        #expect(!Snap.sticks(after: programmatic))
        #expect(!Snap.sticks(after: 0))
    }

    /// The box goes to the right of the cursor and ends 8 points before the edge, whatever the name: on a 402-point iPhone
    /// with the cursor in the middle that leaves 169 points, and a longer name takes a second line instead of going off.
    @Test func theBoxEndsBeforeTheEdge() {
        #expect(Snap.labelRoom(cursor: 201, gap: 24, edge: 402) == 169)
        #expect(Snap.labelRoom(cursor: 450, gap: 30, edge: 800) >= 300) // the car: the widest box fits
        #expect(Snap.labelRoom(cursor: 390, gap: 24, edge: 402) == 0)
    }

    /// While the knob moves the map, CarPlay draws a round arrow in the middle of each side: the right one on the cursor's
    /// height, the bottom one under it. The car of the simulator is 400 x 240 points (800 x 480 pixels, two to a point), its
    /// map free from 48 to 357 across, the cursor in the middle, the arrows 35 points across. A car of 720 x 480 points at
    /// one pixel to a point has them as big on the glass: twice the points. In both, the box goes below and to the right of
    /// the cursor, out of both arrows, and still has room.
    @Test func theCarBoxStaysOutOfCarPlaysArrows() {
        for (x, y, right, bottom, arrow) in [(204.0, 141.0, 357.0, 240.0, 17.5), (400.0, 280.0, 720.0, 480.0, 35.0)] {
            let gap = Snap.carLabelGap(height: bottom)
            #expect(gap > arrow + 3)
            #expect(Snap.labelRoom(cursor: x, gap: gap, edge: right) >= 100)
            #expect(Snap.labelRoom(cursor: y, gap: gap, edge: bottom) >= 60)
        }
    }
}
