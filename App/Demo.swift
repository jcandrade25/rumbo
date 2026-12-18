import Foundation
import RumboKit

/// Opens the app in a known place, with made-up saved places, and takes it to one of its screens by itself, for the
/// pictures of scripts/simulator: `-RumboDemo <stage>`. It does nothing without that argument.
@MainActor
final class Demo {
    static let shared = Demo()
    /// map, card, fuel, places, trips, search, settings, choose, drive, arrive, astray (it takes another way than the
    /// chosen one), island (where no road goes), sea (with nothing near), nowhere (there is no position yet) or snap (the
    /// cursor next to the mark of the beach, whose name takes two lines on the iPhone: it sticks to it).
    nonisolated static let stage = UserDefaults.standard.string(forKey: "RumboDemo")

    /// In Cartagena: next to the Centro Histórico, and the hospital at the other end of Bocagrande. With `-RumboFar YES`, an
    /// airport many hours away.
    static let beginning = Coordinate(10.4225, -75.5440)
    static let end = UserDefaults.standard.bool(forKey: "RumboFar")
        ? Place(name: "Aeropuerto Internacional José María Córdova", detail: "Rionegro, Antioquia", coordinate: Coordinate(6.1714, -75.4275))
        : Place(name: "Nuevo Hospital de Bocagrande", detail: "Calle 5 # 6-49, Castillogrande", coordinate: Coordinate(10.3956, -75.5560), picture: "health")
    static let island = Place(name: "San Andrés", detail: "Isla de San Andrés", coordinate: Coordinate(12.5847, -81.7006))
    static let card = Place(name: "Castillo San Felipe de Barajas", detail: "Pie del Cerro, Cartagena", coordinate: Coordinate(10.4226, -75.5392), picture: "photo")
    /// 40 m north of the mark of the beach with parking: near enough for the cursor to stick to it, and with a name too
    /// long for one line beside the cursor on the iPhone.
    static let snapNear = Geometry.offset(Coordinate(10.4062, -75.5560), bearing: 0, by: 40)

    static var book: PlaceBook {
        var book = PlaceBook()
        let places: [(SavedPlace.Kind, String, String, Double, Double)] = [
            (.home, "Casa", "Calle 25 # 18-40, Manga", 10.4113, -75.5360), (.work, "Trabajo", "Calle 33 # 8-20, Centro", 10.4236, -75.5500),
            (.mark, "Convento de la Popa", "Cerro de la Popa", 10.4199, -75.5252), (.mark, "Playa con parqueadero", "Carrera 1, Bocagrande", 10.4062, -75.5560),
            (.recent, "Aeropuerto Rafael Núñez", "Crespo", 10.4456, -75.5165), (.recent, "Caribe Plaza", "Pie de la Popa", 10.4165, -75.5290),
            (.recent, "Torre del Reloj", "Centro", 10.4230, -75.5495),
        ]
        for (kind, name, detail, latitude, longitude) in places {
            book.save(SavedPlace(kind: kind, name: name, detail: detail, coordinate: Coordinate(latitude, longitude), date: Date()))
        }
        return book
    }

    let speed = 13.0
    private let ahead = UserDefaults.standard.double(forKey: "RumboAhead")
    private var refusals = Demo.stage == "astray" ? 1 : 0

    /// What the car drives.
    func road(for chosen: Route, of routes: [Route]) -> Route {
        Self.stage == "astray" ? routes.last(where: { $0 != chosen }) ?? chosen : chosen
    }

    /// Where it begins to drive, in metres.
    func start(on road: Route, for chosen: Route) -> Double {
        if Self.stage == "arrive" { return max(road.length - 120, 0) }
        guard Self.stage == "astray" else { return min(ahead, road.length) }
        // A little before the two ways part.
        let parting = stride(from: 0, to: road.length, by: 10).first { metres in
            (road.point(at: metres).flatMap { chosen.match($0.coordinate) }?.distance ?? 0) > 30
        }
        return max((parting ?? 0) - 120, 0)
    }

    /// The first time that the car is off its route there is no connection.
    func refuse() throws {
        guard refusals > 0 else { return }
        refusals -= 1
        throw Failure.offline
    }

    func carReady(_ car: CarScene) {
        guard let stage = Self.stage else { return }
        Task {
            try? await Task.sleep(for: .seconds(4))
            car.show(stage)
        }
    }

    func start() {
        guard let stage = Self.stage else { return }
        Diagnostics.log("STAGE \(stage)")
        guard stage != "nowhere" else { return }
        NavigationStore.shared.location.stand(at: stage == "sea" ? Coordinate(12, -78) : Self.beginning, course: 200)
        if stage == "island" {
            Task {
                try? await Task.sleep(for: .seconds(6)) // the car has time to open
                NavigationStore.shared.plan(to: Self.island)
            }
        }
        guard ["choose", "drive", "arrive", "astray"].contains(stage) else { return }
        Task {
            let store = NavigationStore.shared
            try? await Task.sleep(for: .seconds(2))
            for _ in 0..<5 where store.phase == .idle { // Apple may not answer the first time
                store.plan(to: Self.end)
                for _ in 0..<60 where store.asking != nil { try? await Task.sleep(for: .milliseconds(500)) }
            }
            guard store.phase == .choosing else { return Diagnostics.log("DEMO no route") }
            Diagnostics.log("DEMO choosing")
            guard stage != "choose" else { return }
            try? await Task.sleep(for: .seconds(2))
            store.start()
            Diagnostics.log("DEMO driving")
        }
    }
}
