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
        // Without a connection it may take a minute to say so.
        let routes = try await within(20, else: .offline) {
            try await insisting { try await MKDirections(request: request).calculate().routes.compactMap(read) }
        }.sorted { $0.time < $1.time }
        guard !routes.isEmpty else { throw Failure.noRoute }
        return Array(routes.prefix(3))
    }

    private static func read(_ route: MKRoute) -> Route? {
        // Past the car park the directions go on walking.
        let legs = route.steps.prefix { $0.transportType != .walking }.map { Leg($0.instructions, line: line(of: $0.polyline)) }
        return Route(name: route.name, distance: route.distance, time: route.expectedTravelTime, legs: Array(legs),
                     notices: route.advisoryNotices.map(Directions.notice), hasTolls: route.hasTolls)
    }

    private static func line(of polyline: MKPolyline) -> [Coordinate] {
        var points = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: polyline.pointCount)
        polyline.getCoordinates(&points, range: NSRange(location: 0, length: polyline.pointCount))
        return points.map(Coordinate.init)
    }
}
