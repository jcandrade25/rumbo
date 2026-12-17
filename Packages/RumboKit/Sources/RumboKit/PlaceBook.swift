import Foundation

public struct SavedPlace: Identifiable, Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case home, work, mark, recent }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var detail: String
    public var coordinate: Coordinate
    public var date: Date

    public init(id: UUID = UUID(), kind: Kind, name: String, detail: String = "", coordinate: Coordinate, date: Date) {
        self.id = id
        self.kind = kind
        self.name = name
        self.detail = detail
        self.coordinate = coordinate
        self.date = date
    }
}

/// Home, work, the marks on the map and the last destinations. It never leaves the iPhone.
public struct PlaceBook: Equatable, Codable, Sendable {
    public private(set) var places: [SavedPlace] = []
    static let recentsKept = 20

    public init() {}

    public var home: SavedPlace? { places.first { $0.kind == .home } }
    public var work: SavedPlace? { places.first { $0.kind == .work } }
    public var marks: [SavedPlace] { places.filter { $0.kind == .mark }.sorted { $0.date > $1.date } }
    public var recents: [SavedPlace] { places.filter { $0.kind == .recent }.sorted { $0.date > $1.date } }

    /// There is one home and one work; marks and recent destinations add up.
    public mutating func save(_ place: SavedPlace) {
        switch place.kind {
        case .home, .work: places.removeAll { $0.kind == place.kind }
        case .mark: break
        case .recent:
            places.removeAll { $0.kind == .recent && $0.name == place.name && Geometry.distance($0.coordinate, place.coordinate) < 60 }
        }
        places.append(place)
        for old in recents.dropFirst(Self.recentsKept) { remove(old.id) }
    }

    public mutating func remove(_ id: UUID) { places.removeAll { $0.id == id } }

    public mutating func rename(_ id: UUID, to name: String) {
        guard let i = places.firstIndex(where: { $0.id == id }) else { return }
        places[i].name = name
    }
}
