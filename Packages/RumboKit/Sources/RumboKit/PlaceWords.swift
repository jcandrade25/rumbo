import Foundation

/// What the box next to the cursor says: the place's name, and under it what kind of place it is.
public struct PlaceLabel: Equatable, Sendable {
    public var title: String, detail: String

    public init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }
}

/// The words for what a place is, from its drawing or from its class on the map.
public enum PlaceWords {
    /// What one of our drawings stands for: "fuel" is "Gasolina". The plain dot says nothing.
    public static func kind(picture: String) -> String? { pictures[picture] }

    /// What one of the map's dots is, by its OpenMapTiles class: "pharmacy" is "Farmacia".
    public static func kind(tileClass: String) -> String? { classes[tileClass] }

    /// Only what is known: the name over its kind, the kind alone when it has no name, the name alone when its kind
    /// is unknown or says the same; nothing when there is neither.
    public static func label(name: String, kind: String?) -> PlaceLabel? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let kind else { return name.isEmpty ? nil : PlaceLabel(title: name, detail: "") }
        if name.isEmpty { return PlaceLabel(title: kind, detail: "") }
        return PlaceLabel(title: name, detail: name.lowercased() == kind.lowercased() ? "" : kind)
    }

    private static let pictures = [
        "fuel": "Gasolina", "food": "Comida", "workshop": "Taller", "bank": "Banco", "shop": "Tienda", "health": "Salud",
        "gym": "Deporte", "hotel": "Hotel", "clothes": "Ropa", "photo": "Para ver", "bus": "Bus", "home": "Casa",
        "work": "Trabajo", "mark": "Marcador", "destination": "Destino", "place": "Lugar",
    ]

    private static let classes = [
        "pharmacy": "Farmacia", "school": "Colegio", "kindergarten": "Jardín infantil", "college": "Universidad",
        "place_of_worship": "Iglesia", "park": "Parque", "playground": "Parque infantil", "bar": "Bar",
        "beer": "Cervecería", "ice_cream": "Heladería", "bakery": "Panadería", "alcohol_shop": "Licorera",
        "marketplace": "Plaza de mercado", "library": "Biblioteca", "post": "Correo", "police": "Policía",
        "fire_station": "Bomberos", "town_hall": "Alcaldía", "courthouse": "Juzgado", "embassy": "Embajada",
        "cinema": "Cine", "theatre": "Teatro", "art_gallery": "Galería", "music": "Música", "dentist": "Odontología",
        "doctors": "Consultorio", "veterinary": "Veterinaria", "laundry": "Lavandería", "swimming": "Piscina",
        "golf": "Golf", "zoo": "Zoológico", "cemetery": "Cementerio", "campsite": "Camping", "harbor": "Puerto",
        "railway": "Tren", "aerialway": "Teleférico", "entrance": "Entrada", "parking": "Parqueadero",
        "toilets": "Baños", "atm": "Cajero", "information": "Información", "bicycle": "Bicicletas",
    ]
}
