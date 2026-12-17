import RumboKit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case places, map, trips, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .places: return "LUGARES"
        case .map: return "MAPA"
        case .trips: return "RUTAS"
        case .settings: return "AJUSTES"
        }
    }
}

/// What is open on the iPhone while there is no trip.
@MainActor
final class Browse: ObservableObject {
    /// What a search is for: to go there, or to save the place as home or as work.
    enum Search: Equatable {
        case going, saving(SavedPlace.Kind)
    }

    @Published var tab = Tab.map
    @Published var search: Search?
    @Published private(set) var kind: Kind?
    @Published private(set) var loading = false
    @Published private(set) var card: Place?
    let map = GameMapView(.phone)
    private var ticket = 0

    init() {
        map.onPlace = { [weak self] in self?.open($0) }
        map.onRoute = { index in
            Touch.play("select")
            NavigationStore.shared.select(index)
        }
        showStage()
    }

    /// For the pictures (App/Demo.swift).
    private func showStage() {
        guard let stage = Demo.stage else { return }
        tab = Tab(rawValue: stage) ?? .map
        if stage == "search" { search = .going }
        guard stage == "card" || stage == "fuel" else { return }
        Task {
            try? await Task.sleep(for: .seconds(6))
            if stage == "card" { open(Demo.card) } else { show(.fuel) }
        }
    }

    func open(_ place: Place?) {
        Touch.play(place == nil ? "back" : "select")
        card = place
        map.picked = place
        if place != nil { tab = .map }
    }

    /// Shows the places of a kind around the car, or clears them.
    func show(_ kind: Kind?) {
        Touch.play("select")
        card = nil
        map.picked = nil
        ticket += 1
        let mine = ticket
        guard let kind, kind != self.kind else {
            self.kind = nil
            map.found = []
            loading = false
            return
        }
        self.kind = kind
        let here = map.following ? NavigationStore.shared.fix?.coordinate ?? map.aim : map.aim
        loading = true
        Task {
            var found: [Place] = [], notice = NavigationStore.Notice(title: kind.title, detail: "No encontré nada por aquí cerca")
            do {
                found = try await PlaceSearch.nearby(kind, here)
            } catch {
                let failure = Failure(error)
                notice = NavigationStore.Notice(title: failure.title, detail: failure.detail)
            }
            guard mine == ticket else { return }
            loading = false
            map.found = found
            guard found.isEmpty else { return }
            self.kind = nil
            NavigationStore.shared.tell(notice)
        }
    }

    func go(to place: Place) {
        Touch.play("destination")
        search = nil
        tab = .map
        ticket += 1
        loading = false
        kind = nil
        card = nil
        map.picked = nil
        map.found = []
        NavigationStore.shared.plan(to: place)
    }
}
