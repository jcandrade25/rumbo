import Foundation
import RumboKit

/// Home, work, the marks and the last destinations, in a file of the iPhone.
@MainActor
final class PlaceStore: ObservableObject {
    static let shared = PlaceStore()

    @Published private(set) var book = PlaceBook()
    private let file: URL? = {
        let folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder?.appendingPathComponent("places.json")
    }()

    private init() {
        if Demo.stage != nil {
            book = Demo.book
            return
        }
        guard let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(PlaceBook.self, from: data) else { return }
        book = saved
    }

    func save(_ place: Place, as kind: SavedPlace.Kind, name: String? = nil) {
        book.save(SavedPlace(kind: kind, name: name ?? place.name, detail: place.detail, coordinate: place.coordinate, date: Date()))
        write()
    }

    func remove(_ id: UUID) {
        book.remove(id)
        write()
    }

    private func write() {
        guard Demo.stage == nil, let file, let data = try? JSONEncoder().encode(book) else { return }
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
