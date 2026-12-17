import MapKit
import RumboKit

/// Routes by car from Apple, with its traffic.
@MainActor
enum AppleRoutes {
    static func find(from start: Coordinate, to end: Coordinate, several: Bool) async throws -> [Route] {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start.location))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: end.location))
        request.transportType = .automobile
        request.requestsAlternateRoutes = several
        request.tollPreference = Preferences.avoidsTolls ? .avoid : .any
        request.highwayPreference = Preferences.avoidsHighways ? .avoid : .any
        do {
            // Without a connection it may take a minute to say so.
            let routes = try await within(20, else: Failure("Sin conexión para buscar la ruta")) {
                try await MKDirections(request: request).calculate().routes.compactMap(read)
            }.sorted { $0.time < $1.time }
            guard !routes.isEmpty else { throw Failure("No hay ruta por carro hasta allá") }
            return Array(routes.prefix(3))
        } catch let error as MKError {
            Diagnostics.log("ROUTE refused: \(error.code.rawValue) \(error.localizedDescription)")
            switch error.code {
            case .directionsNotFound, .placemarkNotFound: throw Failure("No hay ruta por carro hasta allá")
            case .loadingThrottled: throw Failure("Muchas rutas seguidas. Espera un momento")
            default: throw Failure("Sin conexión para buscar la ruta")
            }
        }
    }

    private static func read(_ route: MKRoute) -> Route? {
        // Past the car park the directions go on walking.
        let legs = route.steps.prefix { $0.transportType != .walking }.map { Leg($0.instructions, line: line(of: $0.polyline)) }
        return Route(name: route.name, distance: route.distance, time: route.expectedTravelTime, legs: Array(legs),
                     notices: route.advisoryNotices, hasTolls: route.hasTolls)
    }

    private static func line(of polyline: MKPolyline) -> [Coordinate] {
        var points = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: polyline.pointCount)
        polyline.getCoordinates(&points, range: NSRange(location: 0, length: polyline.pointCount))
        return points.map(Coordinate.init)
    }
}
