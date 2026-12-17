import Foundation
import Testing
@testable import RumboKit

struct VoiceTests {
    /// Everything that is said driving a route at one speed, a position a second.
    private func drive(_ route: Route, speed: Double, from start: Double = 0) -> [String] {
        var guidance = Guidance(route: route), voice = VoicePlanner(), said: [String] = []
        for second in 0... {
            let metres = start + Double(second) * speed
            let progress = guidance.update(with: Sample.fix(route, metres, speed: speed, time: Double(second)))
            if progress.status == .arrived || metres > route.length { break }
            if let call = voice.call(route: route, progress: progress, speed: speed) { said.append(call.text) }
        }
        return said
    }

    @Test func eachTurnIsSaidTwiceInTown() throws {
        let route = try #require(Sample.town())
        #expect(drive(route, speed: 10) == [
            "En 500 metros, gira a la derecha por la Carrera 4", "Gira a la derecha por la Carrera 4",
            "En 300 metros llegas", "Tu destino está a la izquierda",
        ])
    }

    @Test func aHighwayIsAnnouncedFromFurther() throws {
        let a = Sample.start, b = Geometry.offset(a, bearing: 0, by: 4000), c = Geometry.offset(b, bearing: 90, by: 2000)
        let route = try #require(Route(name: "x", distance: 6000, time: 250, legs: [
            Leg("Toma la salida 3 para incorporarte a M-40 hacia Vicálvaro", line: Sample.points(from: a, to: b)),
            Leg("Tu destino está a la derecha", line: Sample.points(from: b, to: c)),
        ]))
        let said = drive(route, speed: 25)
        #expect(said.first == "Sigue 4 kilómetros")
        #expect(said.contains { $0.hasPrefix("En 1,7 kilómetros, toma la salida 3 hacia la M-40") })
        #expect(said.contains("Sigue 1,9 kilómetros por la M-40") || said.contains("Sigue 2 kilómetros por la M-40"))
    }

    /// The screens of the car hear that a turn is near when its driver does.
    @Test func howNearATurnIs() {
        func nearness(_ metres: Double, at speed: Double) -> TripProgress.Nearness {
            TripProgress(status: .onRoute, step: 0, toStep: metres, remaining: metres, remainingTime: 0, driven: 0, awayFromRoute: 0).nearness(at: speed)
        }
        #expect([3000, 1500, 400, 80].map { nearness($0, at: 10) } == [.far, .ahead, .near, .here])
        #expect(nearness(110, at: 10) == .near)
        #expect(nearness(110, at: 25) == .here) // on a highway it comes sooner
    }

    @Test func twoTurnsInARowAreSaidTogether() throws {
        let a = Sample.start, b = Geometry.offset(a, bearing: 0, by: 400), c = Geometry.offset(b, bearing: 90, by: 60), d = Geometry.offset(c, bearing: 0, by: 400)
        let route = try #require(Route(name: "x", distance: 860, time: 100, legs: [
            Leg("Da vuelta a la derecha por Calle 30", line: Sample.points(from: a, to: b)), Leg("Da vuelta a la izquierda por Carrera 4", line: Sample.points(from: b, to: c)),
            Leg("Tu destino está a la derecha", line: Sample.points(from: c, to: d)),
        ]))
        #expect(drive(route, speed: 10).contains("Gira a la derecha por la Calle 30, y luego gira a la izquierda"))
    }

    @Test func distancesAndTimesInSpanish() {
        #expect(Words.distance(4) == "0 m")
        #expect(Words.distance(318) == "320 m")
        #expect(Words.distance(996) == "1 km")
        #expect(Words.distance(1240) == "1,2 km")
        #expect(Words.distance(18_400) == "18 km")
        #expect(Words.time(40) == "1 min")
        #expect(Words.time(3900) == "1 h 5 min")
        #expect(Words.time(7200) == "2 h")
        #expect(Words.spoken(290) == "300 metros")
        #expect(Words.spoken(1010) == "un kilómetro")
        #expect(Words.spoken(1480) == "1,5 kilómetros")
        #expect(Words.withArticle("Puente Román") == "el Puente Román")
        #expect(Words.withArticle("Rue Brunel") == "Rue Brunel")
        #expect(Words.withArticle("A-2") == "la A-2")
    }
}

struct CameraTests {
    @Test func closerWhenSlowAndBeforeATurn() {
        let town = DrivingCamera.zoom(speed: 10, toTurn: 2000), road = DrivingCamera.zoom(speed: 30, toTurn: 2000)
        #expect(town > road)
        #expect(DrivingCamera.zoom(speed: 10, toTurn: 50) > town)
        #expect(DrivingCamera.zoom(speed: 10, toTurn: nil, nudge: 40) == 18.7)
        #expect(DrivingCamera.zoom(speed: 10, toTurn: nil, nudge: -40) == 13)
    }
}

struct PlaceBookTests {
    private func place(_ kind: SavedPlace.Kind, _ name: String, _ day: Double, at c: Coordinate = Sample.start) -> SavedPlace {
        SavedPlace(kind: kind, name: name, coordinate: c, date: Date(timeIntervalSince1970: day * 86_400))
    }

    @Test func thereIsOneHome() {
        var book = PlaceBook()
        book.save(place(.home, "Casa", 1))
        book.save(place(.home, "Casa nueva", 2))
        #expect(book.home?.name == "Casa nueva")
        #expect(book.places.count == 1)
    }

    @Test func recentsDoNotRepeatNorGrow() {
        var book = PlaceBook()
        for day in 0..<40 { book.save(place(.recent, "Lugar \(day % 30)", Double(day))) }
        #expect(book.recents.count == PlaceBook.recentsKept)
        #expect(book.recents.first?.name == "Lugar 9")
        #expect(Set(book.recents.map(\.name)).count == PlaceBook.recentsKept)
    }

    @Test func survivesBeingSaved() throws {
        var book = PlaceBook()
        book.save(place(.mark, "Mirador", 3))
        let data = try JSONEncoder().encode(book)
        #expect(try JSONDecoder().decode(PlaceBook.self, from: data) == book)
    }
}
