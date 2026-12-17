import Testing
@testable import RumboKit

/// Sentences Apple wrote on 2026-12-16 for trips in Cartagena, Bogotá, Medellín, Cali, Mexico, Buenos Aires, Madrid and
/// Barcelona, asked in Latin American and in European Spanish.
struct DirectionsTests {
    @Test(arguments: [
        ("Da vuelta a la derecha por Avenida Rafael Nuñez", Turn.right, "Gira a la derecha", "por la Avenida Rafael Nuñez"),
        ("Gira a la derecha por Avenida Rafael Nuñez", .right, "Gira a la derecha", "por la Avenida Rafael Nuñez"),
        ("Da vuelta a la izquierda", .left, "Gira a la izquierda", ""),
        ("Da una vuelta amplia a la derecha por Calle 10", .slightRight, "Gira levemente a la derecha", "por la Calle 10"),
        ("Toma una curva abierta a la derecha en dirección a Las Palmas", .slightRight, "Gira levemente a la derecha", "hacia Las Palmas"),
        ("Da una vuelta cerrada a la izquierda por Calle Escape 2114 A", .sharpLeft, "Gira cerrado a la izquierda", "por la Calle Escape 2114 A"),
        ("Toma una curva cerrada a la izquierda por Calle Escape 2114 A", .sharpLeft, "Gira cerrado a la izquierda", "por la Calle Escape 2114 A"),
        ("Mantente a la derecha por 25 hacia Autopista Sur", .keepRight, "Mantente a la derecha", "por la vía 25"),
        ("Mantente a la izquierda en M-11 hacia Aeropuerto, Barajas", .keepLeft, "Mantente a la izquierda", "en la M-11"),
        ("Mantente a la derecha hacia Rozo, El Cerrito", .keepRight, "Mantente a la derecha", "hacia Rozo, El Cerrito"),
        ("Mantente a la derecha en dirección a Palmira", .keepRight, "Mantente a la derecha", "hacia Palmira"),
        ("Mantente a la derecha para incorporarte a Calle de O'Donnell hacia M-30", .keepRight, "Mantente a la derecha", "hacia la Calle de O'Donnell"),
        ("Mantente a la izquierda por Salida a Túnel de Oriente hacia Aeropuerto, Rionegro", .keepLeft, "Mantente a la izquierda", "por Salida a Túnel de Oriente"),
        ("Continúa por Avenue du Président Wilson", .straight, "Sigue derecho", "por Avenue du Président Wilson"),
        ("Continúa derecho", .straight, "Sigue derecho", ""),
        ("Sigue recto", .straight, "Sigue derecho", ""),
        ("Incorpórate a Avenida de América", .merge, "Incorpórate", "a la Avenida de América"),
        ("Da vuelta en U", .uTurn, "Da la vuelta en U", ""),
        ("Da vuelta en U en Calle Oriente 136", .uTurn, "Da la vuelta en U", "en la Calle Oriente 136"),
        ("Realiza un cambio de sentido en Calle Oriente 136", .uTurn, "Da la vuelta en U", "en la Calle Oriente 136"),
        ("Da vuelta a la izquierda para entrar al estacionamiento", .left, "Gira a la izquierda", "para entrar al parqueadero"),
        ("Gira a la izquierda para entrar en el aparcamiento", .left, "Gira a la izquierda", "para entrar al parqueadero"),
        ("Toma la salida 192 hacia Terminal T2", .exit, "Toma la salida 192", "hacia Terminal T2"),
        ("Toma la salida 4-D en dirección a Terminal 1, Aeropuerto", .exit, "Toma la salida 4-D", "hacia Terminal 1, Aeropuerto"),
        ("Toma la salida 3 para incorporarte a M-40 hacia Vicálvaro, Centro Comercial", .exit, "Toma la salida 3", "hacia la M-40"),
        ("Toma la salida 9A de la derecha para incorporarte a M-14 hacia Zaragoza, Aeropuerto", .exitRight, "Toma la salida 9A a la derecha", "hacia la M-14"),
        ("Toma la salida de la izquierda para incorporarte a M-11", .exitLeft, "Toma la salida a la izquierda", "hacia la M-11"),
        ("Toma la salida por Autopista Teniente General Pablo Ricchieri, RNA002 hacia Aeropuerto Ezeiza", .exit, "Toma la salida",
         "por la Autopista Teniente General Pablo Ricchieri, RNA002"),
        ("En la glorieta, da vuelta a la izquierda por Rue Brunel", .left, "En la glorieta, gira a la izquierda", "por Rue Brunel"),
        ("En la rotonda, sigue recto", .straight, "En la glorieta, sigue derecho", ""),
        ("En la glorieta, continúa por Calle November", .straight, "En la glorieta, sigue derecho", "por la Calle November"),
        ("Toma la glorieta para dar vuelta en U", .uTurn, "En la glorieta, da la vuelta en U", ""),
        ("En la rotonda, realiza un cambio de sentido", .uTurn, "En la glorieta, da la vuelta en U", ""),
        ("Tu destino está a la derecha", .arriveRight, "Tu destino está a la derecha", ""),
        ("Tu destino está a la izquierda", .arriveLeft, "Tu destino está a la izquierda", ""),
        ("Prepárate para estacionar el vehículo", .arrive, "Llegas a tu destino", ""),
        ("Has llegado cerca del destino", .arrive, "Llegas a tu destino", ""),
    ])
    func reads(text: String, turn: Turn, action: String, onto: String) {
        let step = Directions.step(text)
        #expect(step.turn == turn)
        #expect(step.action == action)
        #expect(step.onto == onto)
        #expect(step.phrase.isEmpty)
    }

    /// The card of the iPhone is read at a glance, and the road goes in a line of its own.
    @Test(arguments: [
        ("En la glorieta, toma la tercera salida por Avenida Pedro de Heredia", "Glorieta, 3.ª salida", "Avenida Pedro de Heredia"),
        ("En la glorieta, toma la segunda salida", "Glorieta, 2.ª salida", "glorieta, 2.ª salida"),
        ("En la glorieta, da vuelta a la izquierda por Rue Brunel", "Gira a la izquierda", "Rue Brunel"),
        ("En la rotonda, sigue recto", "Sigue derecho", "sigue derecho"),
        ("Da vuelta a la derecha por Calle 30", "Gira a la derecha", "Calle 30"),
    ])
    func aCardSaysItShort(text: String, headline: String, brief: String) {
        let step = Directions.step(text)
        #expect(step.headline == headline)
        #expect(step.brief == brief)
    }

    @Test func roundaboutExitsAreCounted() {
        for text in ["En la glorieta, toma la tercera salida por Avenida Pedro de Heredia", "En la rotonda, toma la tercera salida por Avenida Pedro de Heredia"] {
            let step = Directions.step(text, angle: -88)
            #expect(step.roundabout)
            #expect(step.exit == "3")
            #expect(step.turn == .left)
            #expect(step.road == "Avenida Pedro de Heredia")
            #expect(step.action == "En la glorieta, toma la tercera salida")
        }
    }

    @Test func theRoadIsWhatTheSignSays() {
        #expect(Directions.step("Mantente a la derecha por 25-04A hacia Buga, Bogotá").road == "25-04A")
        #expect(Directions.step("Da vuelta a la derecha por Plaza Doctor Marañón hacia Zaragoza, Lateral Paseo de la Castellana").road == "Plaza Doctor Marañón")
        #expect(Directions.step("Mantente a la derecha hacia Palmira").road.isEmpty)
    }

    /// A sentence nobody has seen is shown as it came, with the arrow the line draws.
    @Test func anUnknownSentenceIsKept() {
        let step = Directions.step("Turn right onto Main Street", angle: 90)
        #expect(step.turn == .right)
        #expect(step.action == "Turn right onto Main Street")
        #expect(step.variants() == ["Turn right onto Main Street"])
    }

    @Test func tollsGoByTheirNameHere() {
        #expect(Directions.notice("Requiere cuotas. Hay que caminar para llegar al destino.") == "Tiene peajes. Hay que caminar para llegar al destino.")
    }

    /// The screen of some cars has room for one or two lines. Next to the arrow, the road says more than the turn.
    @Test func theWordsFitInTheCard() {
        let step = Directions.step("Da vuelta a la izquierda por Avenida San Martín")
        let all = ["Gira a la izquierda por la Avenida San Martín", "Gira a la izquierda por la Av. San Martín", "Por la Avenida San Martín",
                   "Por la Av. San Martín", "Gira a la izquierda", "Avenida San Martín", "Av. San Martín"]
        #expect(step.variants() == all)
        #expect(step.variants { $0.count <= 44 } == Array(all[1...]))
        #expect(step.variants { $0.count <= 22 } == Array(all[3...]))
        #expect(step.variants { $0.count <= 5 } == ["Av. San Martín"]) // the shortest, when none fits
        #expect(Directions.step("Da vuelta a la izquierda").variants { $0.count <= 5 } == ["Gira a la izquierda"])
        // The arrow already tells the turn, so without room for both the road goes first, also when it is the shorter one.
        #expect(Directions.step("Da una vuelta amplia a la derecha por Calle 30A").variants { $0.count <= 30 } == ["Por la Calle 30A", "Calle 30A"])
        // Nothing to shorten.
        #expect(Directions.step("Da vuelta a la derecha por Calle 4").variants() == ["Gira a la derecha por la Calle 4", "Por la Calle 4", "Gira a la derecha", "Calle 4"])
    }

    @Test func wordsInLines() {
        func lines(_ words: String, _ width: Double) -> [String] { Words.lines(words, width: width) { Double($0.count) } }
        #expect(lines("Gira a la izquierda por la Avenida San Martín", 20) == ["Gira a la izquierda", "por la Avenida San", "Martín"])
        #expect(lines("Por la Calle 4", 14) == ["Por la Calle 4"])
        #expect(lines("Circunvalación Oriental", 8) == ["Circunvalación", "Oriental"])
        #expect(lines("", 20) == [])
    }

    /// An exit is found by its number, so that goes before the name of the road when there is no room for both.
    @Test func anExitKeepsItsNumber() {
        let around = Directions.step("En la glorieta, toma la tercera salida por Avenida Pedro de Heredia")
        let all = ["En la glorieta, toma la tercera salida por la Avenida Pedro de Heredia", "En la glorieta, toma la tercera salida por la Av. Pedro de Heredia",
                   "Glorieta, 3.ª salida por la Avenida Pedro de Heredia", "Glorieta, 3.ª salida por la Av. Pedro de Heredia",
                   "En la glorieta, toma la tercera salida", "Glorieta, 3.ª salida",
                   "Por la Avenida Pedro de Heredia", "Por la Av. Pedro de Heredia", "Avenida Pedro de Heredia", "Av. Pedro de Heredia"]
        #expect(around.variants() == all)
        #expect(around.variants { $0.count <= 50 }.first == "Glorieta, 3.ª salida por la Av. Pedro de Heredia")
        #expect(around.variants { $0.count <= 40 }.first == "En la glorieta, toma la tercera salida")
        #expect(around.variants { $0.count <= 30 } == ["Glorieta, 3.ª salida"])
        let off = Directions.step("Toma la salida 14B hacia Palmira")
        #expect(off.variants { $0.count <= 26 }.first == "Salida 14B hacia Palmira")
        #expect(off.variants { $0.count <= 20 }.first == "Toma la salida 14B")
        #expect(off.variants { $0.count <= 12 } == ["Salida 14B"])
        // Without a number the road says more.
        #expect(Directions.step("En la glorieta, da vuelta a la izquierda por Rue Brunel").variants { $0.count <= 20 }.first == "Por Rue Brunel")
    }

    /// On the small line of the turn after, "Gira levemente a la derecha" came out as "Gira levemente a la…".
    @Test func aLongTurnHasAShortWay() {
        #expect(Directions.step("Da una vuelta amplia a la derecha").variants() == ["Gira levemente a la derecha", "Leve a la derecha"])
        #expect(Directions.step("Da una vuelta amplia a la derecha").variants { $0.count <= 30 } == ["Gira levemente a la derecha", "Leve a la derecha"])
        #expect(Directions.step("En la glorieta, toma la tercera salida").variants { $0.count <= 30 } == ["Glorieta, 3.ª salida"])
        #expect(Directions.step("Da una vuelta amplia a la derecha por Calle 4").variants().last == "Leve a la derecha")
        // Of the turns that name no road, all have something for a line of 22 letters.
        for turn in Turn.allCases {
            for exit in ["", "3", "14B"] {
                for roundabout in [false, true] {
                    let step = Step(turn, at: 0, roundabout: roundabout, exit: exit)
                    #expect(step.variants().contains { $0.count <= 22 }, "\(step.action)")
                }
            }
        }
    }

    /// In the list of routes of a small screen, "Por la Avenida San Martín" came out as "Por la Avenid…".
    @Test func aRouteIsToldByItsRoad() {
        #expect(Words.through("Avenida San Martín") == ["Por la Avenida San Martín", "Por la Av. San Martín", "Avenida San Martín", "Av. San Martín", "San Martín"])
        #expect(Words.through("Autopista Norte") == ["Por la Autopista Norte", "Por la Aut. Norte", "Autopista Norte", "Aut. Norte", "Norte"])
        #expect(Words.through("Calle 25") == ["Por la Calle 25", "Calle 25"])
        #expect(Words.through("TransCaribe") == ["Por TransCaribe", "TransCaribe"])
        // "Av. Blas de Lezo" came out as "Av. Blas de L…". A number alone would say nothing.
        let shortest = ["Avenida Blas de Lezo": "Blas de Lezo", "Avenida 30 de Agosto": "30 de Agosto", "Calle de la Media Luna": "Media Luna",
                        "Avenida del Ferrocarril": "Ferrocarril", "Avenida Carrera 68": "Carrera 68", "Carrera 17": "Cra. 17",
                        "Avenida 6 Norte": "Av. 6 Norte", "Diagonal 25 G Bis": "Dg. 25 G Bis", "Puente Román": "Puente Román", "Avenida": "Av."]
        for (road, name) in shortest { #expect(Words.through(road).last == name, "\(road)") }
    }
}

struct RouteFromLegsTests {
    /// The words of a stretch are about the turn at its end: this is what Apple's directions do.
    @Test func theTurnIsAtTheEndOfItsLeg() throws {
        let route = try #require(Sample.town())
        #expect(route.steps.map(\.turn) == [.right, .arriveLeft])
        #expect(abs(route.steps[0].at - 500) < 2)
        #expect(abs(route.steps[1].at - 800) < 2)
        #expect(route.road(at: 100).isEmpty)
        #expect(route.road(at: 600) == "Carrera 4")
    }

    @Test func theWalkAfterParkingIsNotPartOfTheDrive() throws {
        let a = Coordinate(4.70, -74.14), b = Geometry.offset(a, bearing: 0, by: 400), c = Geometry.offset(b, bearing: 90, by: 60)
        let route = try #require(Route(name: "x", distance: 460, time: 60, legs: [
            Leg("", line: [a]), Leg("Prepárate para estacionar el vehículo", line: [a, b]), Leg("Da vuelta a la derecha", line: [b]),
            Leg("Llegaste cerca del destino", line: [b, c]),
        ]))
        #expect(route.steps.map(\.turn) == [.arrive])
        #expect(abs(route.length - 400) < 2)
    }

    /// Entering a roundabout always bends to the right; the arrow must point to where it leaves.
    @Test(arguments: [(1, Turn.right), (2, .straight), (3, .left)])
    func roundaboutsPointToTheirExit(exit: Int, turn: Turn) throws {
        let centre = Coordinate(10.41, -75.53), start = Geometry.offset(centre, bearing: 180, by: 220)
        // From the south, counterclockwise, to the east, the north or the west.
        let ring = stride(from: 180.0, through: 180 - Double(exit) * 90, by: -15).map { Geometry.offset(centre, bearing: $0, by: 20) }
        let away = Geometry.offset(centre, bearing: 180 - Double(exit) * 90, by: 300)
        let words = ["primera", "segunda", "tercera"][exit - 1]
        let route = try #require(Route(name: "x", distance: 600, time: 60, legs: [
            Leg("En la glorieta, toma la \(words) salida por Calle 30", line: [start, ring[0]]),
            Leg("Tu destino está a la derecha", line: ring + [away]),
        ]))
        #expect(route.steps[0].turn == turn)
        #expect(route.steps[0].exit == "\(exit)")
    }

    @Test func aRouteWithoutAnArrivalGetsOne() throws {
        let a = Coordinate(10.41, -75.53), b = Geometry.offset(a, bearing: 0, by: 300)
        let route = try #require(Route(name: "x", distance: 300, time: 60, legs: [Leg("", line: [a, b])]))
        #expect(route.steps.map(\.turn) == [.arrive])
        #expect(Route(name: "x", distance: 0, time: 0, legs: []) == nil)
    }
}
