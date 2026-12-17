import MapKit
import RumboKit

/// Apple's places.
@MainActor
enum PlaceSearch {
    /// Looks for a name or an address, starting around a position.
    static func find(_ text: String, near here: Coordinate?) async throws -> [Place] {
        func look(onlyHere: Bool) async throws -> [Place] {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            request.resultTypes = [.address, .pointOfInterest]
            if let here { request.region = MKCoordinateRegion(center: here.location, latitudinalMeters: 30_000, longitudinalMeters: 30_000) }
            if onlyHere { request.regionPriority = .required }
            return try await read(MKLocalSearch(request: request), near: nil)
        }
        let found = try await look(onlyHere: false)
        // Where nobody drives to from here: "hospital" is also a village in Ireland.
        guard let here, found.allSatisfy({ Geometry.distance(here, $0.coordinate) > 1_000_000 }) else { return found }
        let around = (try? await look(onlyHere: true)) ?? []
        Diagnostics.log("SEARCH only found \(found.count) far away, and \(around.count) around here")
        return around + found
    }

    /// The nearest places of one kind.
    static func nearby(_ kind: Kind, _ here: Coordinate) async throws -> [Place] {
        let request = MKLocalPointsOfInterestRequest(center: here.location, radius: 5000)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: categories(of: kind))
        return try await read(MKLocalSearch(request: request), near: here)
    }

    private static func read(_ search: @autoclosure @MainActor () -> MKLocalSearch, near here: Coordinate?) async throws -> [Place] {
        let items: [MKMapItem]
        do {
            items = try await insisting { try await search().start().mapItems }
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
        let places = items.map(place)
        guard let here else { return Array(places.prefix(20)) }
        return Array(places.sorted { Geometry.distance(here, $0.coordinate) < Geometry.distance(here, $1.coordinate) }.prefix(20))
    }

    private static func place(_ item: MKMapItem) -> Place {
        let mark = item.placemark
        let street = [mark.thoroughfare, mark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let name = item.name ?? street
        let detail = [street, mark.subLocality ?? "", mark.locality ?? ""].filter { !$0.isEmpty && $0 != name }
        return Place(name: name.isEmpty ? "Lugar" : name, detail: detail.joined(separator: ", "), coordinate: Coordinate(mark.coordinate),
                     picture: picture(of: item.pointOfInterestCategory))
    }

    private static func categories(of kind: Kind) -> [MKPointOfInterestCategory] {
        switch kind {
        case .fuel: return [.gasStation]
        case .food: return [.restaurant, .cafe, .bakery]
        case .workshop: return [.automotiveRepair]
        case .bank: return [.bank, .atm]
        case .shop: return [.store, .foodMarket]
        case .health: return [.hospital, .pharmacy]
        }
    }

    private static func picture(of category: MKPointOfInterestCategory?) -> String {
        guard let category else { return "place" }
        if let kind = Kind.allCases.first(where: { categories(of: $0).contains(category) }) { return kind.rawValue }
        switch category {
        case .fitnessCenter, .stadium: return "gym"
        case .hotel: return "hotel"
        case .museum, .park, .beach, .landmark, .castle: return "photo"
        case .publicTransport: return "bus"
        default: return "place"
        }
    }
}
