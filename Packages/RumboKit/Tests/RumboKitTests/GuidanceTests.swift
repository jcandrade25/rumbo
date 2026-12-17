import Foundation
import Testing
@testable import RumboKit

struct GeometryTests {
    @Test func distancesAndBearings() {
        let a = Coordinate(10.41, -75.54), b = Geometry.offset(a, bearing: 90, by: 1000)
        #expect(abs(Geometry.distance(a, b) - 1000) < 0.5)
        #expect(abs(Geometry.bearing(a, b) - 90) < 0.1)
        #expect(Geometry.angle(from: 350, to: 10) == 20)
        #expect(Geometry.angle(from: 10, to: 350) == -20)
    }

    @Test func aPointAlongTheRoute() throws {
        let route = try #require(Sample.town())
        let here = try #require(route.point(at: 600))
        #expect(abs(here.bearing - 180) < 0.5)
        #expect(abs(Geometry.distance(Sample.start, route.point(at: 120)!.coordinate) - 120) < 0.5)
        #expect(abs((Geometry.cumulative(route.rest(from: 650)).last ?? 0) - 150) < 0.5)
        #expect(route.rest(from: 5000).count >= 2)
        #expect(route.point(at: -20)?.coordinate == route.line.first)
    }

    @Test func onlyTheNextMetresOfARoute() throws {
        let route = try #require(Sample.town())
        let next = Geometry.cumulative(route.rest(from: 110, upTo: 200)).last ?? 0
        #expect(next > 130 && next <= 200)
        #expect(route.rest(from: 110, upTo: 5000) == route.rest(from: 110))
    }

    /// The whole route fits in the space, and touches its sides.
    @Test func seesARouteFromAbove() throws {
        let route = try #require(Sample.town())
        let view = try #require(Geometry.overview(of: route.line, width: 300, height: 400))
        let metresPerPoint = 2 * Double.pi * Geometry.radius * cos(10.41 * .pi / 180) / (512 * pow(2, view.zoom))
        #expect(abs(500 / metresPerPoint - 300) < 2)
        let middle = Geometry.offset(Geometry.offset(Sample.start, bearing: 90, by: 250), bearing: 180, by: 150)
        #expect(Geometry.distance(view.center, middle) < 1)
        #expect(Geometry.overview(of: [Sample.start], width: 300, height: 400)?.zoom == 16.5)
        #expect(Geometry.overview(of: [], width: 300, height: 400) == nil)
    }

    /// In from the south, around against the clock, and out towards the west: the third exit.
    @Test func theWayOutOfARoundabout() throws {
        let center = Sample.start, entry = Geometry.offset(center, bearing: 180, by: 20)
        let around = stride(from: 180.0, through: -90, by: -10).map { Geometry.offset(center, bearing: $0, by: 20) }
        for (exit, expected) in [(90.0, 90.0), (0, 0), (-90, -90)] {
            let ring = Array(around.prefix(Int((180 - exit) / 10) + 1))
            let out = Geometry.offset(center, bearing: exit, by: 200)
            let route = try #require(Route(name: "x", distance: 400, time: 60, legs: [
                Leg("En la glorieta, toma la salida", line: Sample.points(from: Geometry.offset(entry, bearing: 180, by: 150), to: entry)),
                Leg("Tu destino está a la derecha", line: ring + [out]),
            ]))
            let angle = try #require(route.roundaboutAngle(at: 150))
            #expect(abs(Geometry.angle(from: expected, to: angle)) < 12, "exit \(exit): \(angle)")
        }
    }
}

struct GuidanceTests {
    @Test func countsDownToTheTurnAndThenToTheEnd() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        let first = guidance.update(with: Sample.fix(route, 100, aside: 4, time: 0))
        #expect(first.status == .onRoute)
        #expect(first.step == 0)
        #expect(abs(first.toStep - 400) < 2)
        #expect(abs(first.remaining - 700) < 2)
        #expect(abs(first.remainingTime - 70) < 1)
        // Still the same turn while making it.
        #expect(guidance.update(with: Sample.fix(route, 502, time: 40)).step == 0)
        let after = guidance.update(with: Sample.fix(route, 520, time: 42))
        #expect(after.step == 1)
        #expect(abs(after.toStep - 280) < 2)
    }

    @Test func arrives() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        #expect(guidance.update(with: Sample.fix(route, 750, time: 0)).status == .onRoute)
        let end = guidance.update(with: Sample.fix(route, 780, time: 3))
        #expect(end.status == .arrived)
        #expect(end.remaining == 0)
        #expect(end.step == nil)
    }

    @Test func threeSignsOfHavingLeftMakeANewRoute() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        #expect(guidance.update(with: Sample.fix(route, 100, time: 0)).status == .onRoute)
        // 40 m away is a sign each time.
        #expect(guidance.update(with: Sample.fix(route, 110, aside: 40, time: 1)).status == .leaving(strikes: 1))
        #expect(guidance.update(with: Sample.fix(route, 120, aside: 40, time: 2)).status == .leaving(strikes: 2))
        #expect(guidance.update(with: Sample.fix(route, 130, aside: 40, time: 3)).status == .lost)
    }

    @Test func comingBackForgetsTheSigns() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        _ = guidance.update(with: Sample.fix(route, 100, time: 0))
        _ = guidance.update(with: Sample.fix(route, 110, aside: 40, time: 1))
        _ = guidance.update(with: Sample.fix(route, 120, aside: 40, time: 2))
        #expect(guidance.update(with: Sample.fix(route, 130, aside: 5, time: 3)).status == .onRoute)
        #expect(guidance.update(with: Sample.fix(route, 140, aside: 40, time: 4)).status == .leaving(strikes: 1))
    }

    @Test func aPoorSignalNeverChangesTheRoute() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        for second in 0..<8 {
            let now = guidance.update(with: Sample.fix(route, 100, aside: 90, accuracy: 80, time: Double(second)))
            #expect(now.status == .unclear)
        }
    }

    /// Standing in a car park away from the street is not having left the route.
    @Test func waitsForTheCarToReachTheFirstStreet() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        for second in 0..<10 {
            #expect(guidance.update(with: Sample.fix(route, 0, aside: 70, speed: 1, time: Double(second))).status == .leaving(strikes: 0))
        }
        #expect(guidance.update(with: Sample.fix(route, 40, time: 12)).status == .onRoute)
    }

    /// A route that passes over itself: the car cannot have driven the loop in one second.
    @Test func doesNotJumpAheadWhereTheRouteCrossesItself() throws {
        let a = Sample.start, b = Geometry.offset(a, bearing: 90, by: 1000), c = Geometry.offset(b, bearing: 0, by: 600)
        let d = Geometry.offset(c, bearing: 270, by: 500), e = Geometry.offset(d, bearing: 180, by: 1200)
        let route = try #require(Route(name: "x", distance: 3300, time: 300, legs: [
            Leg("Da vuelta a la izquierda", line: Sample.points(from: a, to: b)), Leg("Da vuelta a la izquierda", line: Sample.points(from: b, to: c)),
            Leg("Da vuelta a la izquierda", line: Sample.points(from: c, to: d)), Leg("Tu destino está a la derecha", line: Sample.points(from: d, to: e)),
        ]))
        var guidance = Guidance(route: route)
        _ = guidance.update(with: Sample.fix(route, 470, time: 0))
        let crossing = guidance.update(with: Sample.fix(route, 499, aside: 3, time: 2))
        #expect(abs(crossing.driven - 499) < 5)
        #expect(crossing.status == .onRoute)
        let onward = guidance.update(with: Sample.fix(route, 530, time: 5))
        #expect(abs(onward.driven - 530) < 2)
    }

    /// In the left lane the GPS may put the car nearer the other half of the avenue, the one it will come back along.
    @Test func doesNotSkipAUTurn() throws {
        let route = try #require(Sample.avenue(back: 700))
        var guidance = Guidance(route: route)
        for second in 0...40 {
            let metres = 300 + Double(second) * 10, now = guidance.update(with: Sample.fix(route, metres, aside: -8, time: Double(second)))
            #expect(abs(now.driven - metres) < 3)
            #expect(now.step == 0)
        }
    }

    @Test func doesNotArriveAcrossTheAvenue() throws {
        let route = try #require(Sample.avenue(back: 150))
        var guidance = Guidance(route: route)
        for second in 0...38 {
            let metres = 400 + Double(second) * 10
            #expect(guidance.update(with: Sample.fix(route, metres, aside: -8, time: Double(second))).status == .onRoute, "at \(metres) m")
        }
        for second in 39...55 {
            if guidance.update(with: Sample.fix(route, 400 + Double(second) * 10, time: Double(second))).status == .arrived { return }
        }
        Issue.record("never arrived")
    }

    @Test func drivingBackAlongTheRouteIsNoticed() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        _ = guidance.update(with: Sample.fix(route, 300, time: 0))
        var last = TripProgress.Status.onRoute
        for second in 1...3 {
            var fix = Sample.fix(route, 300 - Double(second) * 10, aside: 3, time: Double(second))
            fix.course = 270
            last = guidance.update(with: fix).status
        }
        #expect(last == .lost)
    }

    /// With a poor signal the position may fall anywhere, the destination included.
    @Test func aPoorPositionMovesNothing() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        let before = guidance.update(with: Sample.fix(route, 600, time: 0))
        let after = guidance.update(with: Sample.fix(route, 790, accuracy: 100, time: 1))
        #expect(after.status == .unclear)
        #expect(after.driven == before.driven)
        #expect(after.step == before.step)
    }

    /// The car is parked and its driver walks away with the iPhone.
    @Test func aWalkIsNotAWrongTurn() throws {
        let route = try #require(Sample.town())
        var guidance = Guidance(route: route)
        _ = guidance.update(with: Sample.fix(route, 600, time: 0))
        for second in 1...90 {
            #expect(guidance.update(with: Sample.fix(route, 600, aside: 20 + Double(second), speed: 1.4, time: Double(second))).status != .lost)
        }
    }

    /// Whole drives with the errors of a real GPS: the route is never lost nor skipped, and the car arrives once.
    @Test func followsEveryShapeOfRoad() throws {
        let roads: [(String, Route, Double, Double?)] = try [
            ("town", #require(Sample.town()), 0, nil), ("avenue", #require(Sample.avenue(back: 700)), -3.3, nil), ("avenue, near", #require(Sample.avenue(back: 150)), -3.3, nil),
            ("roundabout", #require(Sample.roundabout()), 1.5, nil), ("ramp", #require(Sample.ramp()), 1.5, nil),
            // And with a red light on the way.
            ("town, light", #require(Sample.town()), 0, 480), ("avenue, light", #require(Sample.avenue(back: 700)), -3.3, 700),
            ("avenue, light across from the end", #require(Sample.avenue(back: 150)), -3.3, 650),
            ("roundabout, light", #require(Sample.roundabout()), 1.5, 290), ("ramp, light", #require(Sample.ramp()), 1.5, 390),
        ]
        for (name, route, lane, light) in roads {
            var lost = 0, skipped = 0, early = 0, never = 0
            for seed in 1...200 {
                var guidance = Guidance(route: route), worst = 0.0, arrived: Double?, strayed = false
                for (metres, fix) in Sample.drive(route, lane: lane, light: light, seed: UInt64(seed)) {
                    let now = guidance.update(with: fix)
                    if now.status == .arrived { arrived = metres; break }
                    if now.status == .lost { strayed = true }
                    worst = max(worst, abs(now.driven - metres))
                }
                if strayed { lost += 1 }
                if worst > 60 { skipped += 1 }
                if let arrived { if arrived < route.length - 60 { early += 1 } } else { never += 1 }
            }
            #expect("\(lost) lost, \(skipped) skipped, \(early) early, \(never) never" == "0 lost, 0 skipped, 0 early, 0 never", "\(name), out of 200")
        }
    }

    /// How many drives out of 200 were at some moment taken for one that was somewhere else along the route.
    private func misplaced(_ route: Route, heading: Double?, _ drive: (UInt64) -> [(metres: Double, fix: Fix)]) -> Int {
        (1...200).filter { seed in
            var guidance = Guidance(route: route, heading: heading)
            return drive(UInt64(seed)).contains { abs(guidance.update(with: $0.fix).driven - $0.metres) > 60 }
        }.count
    }

    /// The trip begins at a red light, or there comes the new route, with a U-turn ahead. The GPS does not tell where the
    /// car looks. The app may have seen it come; when it has not, the car is where the route begins.
    @Test(arguments: [2, nil] as [Double?]) func aRouteThatBeginsStandingStill(heading: Double?) throws {
        for ahead in [60.0, 130, 200] {
            let route = try #require(Sample.avenue(ahead: ahead, back: 700))
            #expect(misplaced(route, heading: heading) { Sample.drive(route, lane: -3.3, light: 0, seed: $0) } == 0, "the U-turn at \(ahead) m, out of 200")
        }
    }

    /// Out of a place beside the avenue in reverse: the GPS tells where the car goes, and it looks the other way. At that pace
    /// one course of the sample in some hundreds is more than 70° wrong, and then it looks like one ahead.
    @Test(arguments: [2, nil] as [Double?]) func leavingInReverse(heading: Double?) throws {
        let route = try #require(Sample.avenue(ahead: 130, back: 700))
        #expect(misplaced(route, heading: heading) { Sample.drive(route, lane: -3.3, backs: true, seed: $0) } <= 6, "out of 200")
    }

    /// Standing still further on, the nearest may be the other half of the avenue. Once the car moves, it was not.
    @Test func goesBackToTheRightHalf() throws {
        let route = try #require(Sample.avenue(ahead: 200, back: 700))
        var guidance = Guidance(route: route)
        #expect(guidance.update(with: Sample.fix(route, 100, aside: -10, speed: 0, time: 0)).step == 1)
        let now = guidance.update(with: Sample.fix(route, 110, aside: -10, time: 1))
        #expect(now.step == 0)
        #expect(abs(now.driven - 110) < 1)
    }

    /// At a petrol station beside the way back the car moves a little the other way, and for a moment it seems to be on the
    /// half it came along. On the road again it has not jumped ahead: it had already been there.
    @Test func aStationBesideTheWayBack() throws {
        let route = try #require(Sample.avenue(ahead: 800, back: 900))
        var guidance = Guidance(route: route), time = 0.0
        func drive(_ metres: Double, aside: Double = 0, speed: Double = 10, course: Double? = nil) -> TripProgress {
            time += 1
            let there = Sample.fix(route, metres, aside: aside, speed: speed, time: time)
            return guidance.update(with: Fix(there.coordinate, speed: speed, course: course ?? there.course, time: time))
        }
        for metres in stride(from: 0.0, through: 1110, by: 10) { _ = drive(metres) }
        for metres in stride(from: 1110.0, through: 1094, by: -4) { _ = drive(metres, aside: 10, speed: 4, course: 0) }
        for metres in stride(from: 1100.0, through: 1300, by: 10) {
            let now = drive(metres)
            #expect(now.status == .onRoute, "at \(metres) m")
            #expect(abs(now.driven - metres) < 1, "at \(metres) m")
        }
    }

    /// A queue at the pace of somebody walking goes around a corner: soon after it, the turn is over. The corner of the
    /// sample takes no time at all, so now and then its course looks like one in reverse.
    @Test func aQueueAroundACorner() throws {
        let route = try #require(Sample.town())
        var late = 0
        for seed in 1...200 {
            var guidance = Guidance(route: route, heading: 90), over: Double?
            for (metres, fix) in Sample.drive(route, speed: 1.5, seed: UInt64(seed)) {
                let now = guidance.update(with: fix)
                if over == nil, now.step == 1 { over = metres }
            }
            if over.map({ $0 < 480 || $0 > 520 }) != false { late += 1 }
        }
        #expect(late <= 4, "out of 200")
    }

    /// Told to turn around, the car first goes on the wrong way: it has no other route to look for, only that to do. Once
    /// it has turned, it has done it, though the route still begins some way ahead.
    @Test func goingTheWrongWayUntilItCanTurnAround() throws {
        let route = try #require(Sample.town()).facing(270)
        var guidance = Guidance(route: route, heading: 270), lost = 0
        for second in 0...20 {
            let here = Geometry.offset(Sample.start, bearing: 270, by: Double(second) * 10)
            let now = guidance.update(with: Fix(here, speed: 10, course: 270, time: Double(second)))
            if now.status == .lost { lost += 1 }
            #expect(route.turnsAround(at: now.step, heading: guidance.heading))
        }
        #expect(lost > 1)
        for second in 21...35 {
            let here = Geometry.offset(Sample.start, bearing: 270, by: 200 - Double(second - 20) * 10)
            let now = guidance.update(with: Fix(here, speed: 10, course: 90, time: Double(second)))
            #expect(!route.turnsAround(at: now.step, heading: guidance.heading))
        }
        #expect(!route.turnsAround(at: guidance.update(with: Sample.fix(route, 30, time: 60)).step, heading: guidance.heading))
        #expect(!(try #require(Sample.town()).turnsAround(at: 0, heading: 270)))
    }
}

struct GlideTests {
    @Test func movesBetweenPositions() throws {
        let route = try #require(Sample.town())
        var glide = Glide()
        glide.update(Sample.fix(route, 100, time: 10), on: route, driven: 100)
        glide.frame(at: 10)
        var last = 100.0
        for tick in 1...30 {
            let frame = glide.frame(at: 10 + Double(tick) / 30)
            let pose = try #require(frame)
            let along = Geometry.distance(Sample.start, pose.coordinate)
            #expect(along >= last - 0.01)
            last = along
        }
        // A second at 10 m/s.
        #expect(abs(last - 110) < 1.5)
    }

    @Test func waitsWhenPositionsStopComing() throws {
        let route = try #require(Sample.town())
        var glide = Glide()
        glide.update(Sample.fix(route, 100, time: 0), on: route, driven: 100)
        for tick in 0...300 { glide.frame(at: Double(tick) / 30) }
        let pose = try #require(glide.pose)
        #expect(abs(Geometry.distance(Sample.start, pose.coordinate) - 116) < 2)
    }

    @Test func turnsTheShortWayAround() throws {
        var glide = Glide()
        glide.update(Fix(Sample.start, speed: 10, course: 350, time: 0))
        glide.frame(at: 0)
        glide.update(Fix(Sample.start, speed: 10, course: 10, time: 1))
        for tick in 1...10 {
            let frame = glide.frame(at: 1 + Double(tick) / 30)
            let bearing = try #require(frame).bearing
            #expect(bearing >= 349.9 || bearing <= 10.1)
        }
    }
}

/// What a trip does when it does not go as planned.
struct PatienceTests {
    @Test func aRouteThatStartsBehindTheCarBeginsByTurningAround() throws {
        let route = try #require(Sample.town())
        let behind = route.facing(270)
        #expect(behind.steps.count == route.steps.count + 1)
        #expect(behind.steps[0].action == "Da la vuelta cuando puedas")
        #expect(route.facing(80).steps == route.steps)
        #expect(route.facing(180).steps == route.steps)
        #expect(route.facing(nil).steps == route.steps)
        // It is said at once, and once the car goes along the route comes the first turn.
        var guidance = Guidance(route: behind), voice = VoicePlanner()
        let before = guidance.update(with: Sample.fix(route, 0, speed: 0, time: 0))
        #expect(voice.call(route: behind, progress: before, speed: 0)?.text == "Da la vuelta cuando puedas")
        #expect(guidance.update(with: Sample.fix(route, 20, time: 9)).step == 1)
    }

    @Test func looksForAnotherRouteLessAndLessOften() {
        var pace = ReroutePace(), asked: [Double] = [], told = 0
        for second in 0...300 {
            let answer = pace.ask(at: Double(second))
            if answer.now { asked.append(Double(second)) }
            if answer.first { told += 1 }
        }
        #expect(asked == [0, 10, 30, 70, 130, 190, 250])
        #expect(told == 1)
    }

    @Test func aWhileOnTheRouteForgetsTheWaits() {
        var pace = ReroutePace()
        _ = pace.ask(at: 0)
        for second in 1...15 { pace.follows(at: Double(second)) }
        let soon = pace.ask(at: 16)
        #expect(soon.now && !soon.first)
        for second in 17...40 { pace.follows(at: Double(second)) }
        let later = pace.ask(at: 41)
        #expect(later.now && later.first)
    }

    @Test func aTripNobodyEndedEndsByItself() {
        var parking = Parking(at: 0)
        parking.saw(speed: 12, at: 100)
        parking.saw(speed: 1.4, at: 380) // on foot
        #expect(!parking.isOver(at: 399, left: 100, inCar: false, watched: false))
        #expect(parking.isOver(at: 401, left: 100, inCar: false, watched: false))
        #expect(!parking.isOver(at: 401, left: 100, inCar: false, watched: true))
        #expect(!parking.isOver(at: 1899, left: 300, inCar: false, watched: false)) // a road open one way at a time
        #expect(parking.isOver(at: 1901, left: 300, inCar: false, watched: false))
        #expect(!parking.isOver(at: 9999, left: 100, inCar: true, watched: false))
    }

    /// A quarter of an hour in a queue, a little at a time and never over 14 km/h.
    @Test func aQueueIsNotACarPark() {
        var parking = Parking(at: 0), ended: Double?
        for second in stride(from: 0.0, through: 900, by: 1) {
            parking.saw(speed: second.truncatingRemainder(dividingBy: 90) < 8 ? 3.8 : 0, at: second)
            if ended == nil, parking.isOver(at: second, left: 120, inCar: false, watched: false) { ended = second }
        }
        #expect(ended == nil)
    }
}
