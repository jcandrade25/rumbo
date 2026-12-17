import Foundation
import RumboKit

/// Opens the app in a known place, with made-up saved places, and takes it to one of its screens by itself, for the
/// pictures of scripts/simulator: `-RumboDemo <stage>`. It does nothing without that argument.
@MainActor
final class Demo {
    static let shared = Demo()
    /// map, card, fuel, places, trips, search, settings, choose, drive, arrive or island, where no road goes.
    nonisolated static let stage = UserDefaults.standard.string(forKey: "RumboDemo")

    /// In Cartagena: next to the Centro Histórico, and the hospital at the other end of Bocagrande.
    static let beginning = Coordinate(10.4225, -75.5440)
    static let end = Place(name: "Nuevo Hospital de Bocagrande", detail: "Calle 5 # 6-49, Castillogrande", coordinate: Coordinate(10.3956, -75.5560), picture: "health")
    static let island = Place(name: "San Andrés", detail: "Isla de San Andrés", coordinate: Coordinate(12.5847, -81.7006))
    static let card = Place(name: "Castillo San Felipe de Barajas", detail: "Pie del Cerro, Cartagena", coordinate: Coordinate(10.4226, -75.5392), picture: "photo")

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

    /// Where the rehearsed trip begins, in metres.
    func start(on route: Route) -> Double {
        Self.stage == "arrive" ? max(route.length - 120, 0) : min(ahead, route.length)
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
        NavigationStore.shared.location.stand(at: Self.beginning, course: 200)
        if stage == "island" {
            Task {
                try? await Task.sleep(for: .seconds(6)) // the car has time to open
                NavigationStore.shared.plan(to: Self.island)
            }
        }
        guard ["choose", "drive", "arrive"].contains(stage) else { return }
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
