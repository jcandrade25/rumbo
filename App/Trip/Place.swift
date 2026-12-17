import CoreLocation
import RumboKit

extension Coordinate {
    init(_ c: CLLocationCoordinate2D) { self.init(c.latitude, c.longitude) }
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

/// Somewhere to go.
struct Place: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var detail = ""
    var coordinate: Coordinate
    /// The name of its drawing: "fuel", "home"…
    var picture = "place"

    init(name: String, detail: String = "", coordinate: Coordinate, picture: String = "place") {
        self.name = name
        self.detail = detail
        self.coordinate = coordinate
        self.picture = picture
    }

    /// What the map knows of a place drawn on it, by the class it has in the tiles.
    init(name: String, tileClass: String, coordinate: Coordinate) {
        let pictures = ["fuel": "fuel", "restaurant": "food", "fast_food": "food", "cafe": "food", "bakery": "food", "car": "workshop", "motorcycle": "workshop",
                        "bank": "bank", "atm": "bank", "grocery": "shop", "shop": "shop", "hospital": "health", "pharmacy": "health", "doctors": "health",
                        "sports_centre": "gym", "gym": "gym", "stadium": "gym", "lodging": "hotel", "clothing_store": "clothes", "attraction": "photo",
                        "museum": "photo", "monument": "photo", "castle": "photo", "bus": "bus"]
        self.init(name: name, coordinate: coordinate, picture: pictures[tileClass] ?? "place")
    }

    init(_ saved: SavedPlace) {
        self.init(name: saved.name, detail: saved.detail, coordinate: saved.coordinate, picture: saved.kind.rawValue)
        id = saved.id
    }
}

/// The kinds of place that can be looked for around.
enum Kind: String, CaseIterable, Identifiable {
    case fuel, food, workshop, bank, shop, health

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fuel: return "Gasolina"
        case .food: return "Comida"
        case .workshop: return "Talleres"
        case .bank: return "Bancos"
        case .shop: return "Tiendas"
        case .health: return "Salud"
        }
    }
}
