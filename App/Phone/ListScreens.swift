import RumboKit
import SwiftUI

/// Home, work and the marks.
struct PlacesScreen: View {
    @ObservedObject var browse: Browse
    @ObservedObject private var places = PlaceStore.shared

    var body: some View {
        Title("CASA Y TRABAJO")
        fixed(.home, places.book.home, "Casa")
        fixed(.work, places.book.work, "Trabajo")
        Title("MARCADORES")
        if places.book.marks.isEmpty {
            Empty(text: "Todavía no tienes marcadores. Mueve el mapa hasta un lugar y toca AÑADIR MARCADOR, o deja el dedo sobre él.")
        }
        ForEach(places.book.marks) { SavedRow(browse: browse, place: $0) }
    }

    @ViewBuilder private func fixed(_ kind: SavedPlace.Kind, _ place: SavedPlace?, _ title: String) -> some View {
        if let place {
            SavedRow(browse: browse, place: place)
        } else {
            Button {
                Touch.play("select")
                browse.search = .saving(kind)
            } label: { PlaceRow(picture: kind.rawValue, title: title, detail: "Toca para escoger la dirección") }
                .buttonStyle(Push())
        }
    }
}

/// The last destinations.
struct TripsScreen: View {
    @ObservedObject var browse: Browse
    @ObservedObject private var places = PlaceStore.shared

    var body: some View {
        Title("ÚLTIMOS DESTINOS")
        if places.book.recents.isEmpty { Empty(text: "Aquí quedan los lugares a los que vas, para volver con un toque.") }
        ForEach(places.book.recents) { SavedRow(browse: browse, place: $0) }
    }
}

private struct Empty: View {
    var text: String

    var body: some View {
        Text(text).font(Theme.font(.text, 16)).foregroundStyle(Color.soft).padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.navy.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// A saved place: a touch goes there, holding it gives the rest.
private struct SavedRow: View {
    @ObservedObject var browse: Browse
    var place: SavedPlace
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        Button { browse.go(to: Place(place)) } label: {
            PlaceRow(picture: place.kind.rawValue, title: place.name, detail: place.detail,
                     distance: store.fix.map { Words.distance(Geometry.distance($0.coordinate, place.coordinate)) } ?? "")
        }
        .buttonStyle(Push())
        .contextMenu {
            Button("Ver en el mapa", systemImage: "map") { browse.open(Place(place)) }
            if place.kind == .home || place.kind == .work {
                Button("Cambiar la dirección", systemImage: "pencil") { browse.search = .saving(place.kind) }
            }
            Button("Quitar", systemImage: "trash", role: .destructive) { PlaceStore.shared.remove(place.id) }
        }
    }
}

/// Where to go, or where home and work are.
struct SearchScreen: View {
    @ObservedObject var browse: Browse
    var reason: Browse.Search
    @State private var text = Demo.stage == "search" ? "hospital" : ""
    @State private var found: [Place] = []
    @State private var message: String?
    @FocusState private var typing: Bool
    @ObservedObject private var places = PlaceStore.shared
    @ObservedObject private var store = NavigationStore.shared

    private var question: String {
        switch reason {
        case .going: return "¿A dónde vamos?"
        case .saving(.home): return "¿Dónde queda tu casa?"
        case .saving: return "¿Dónde queda tu trabajo?"
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                HStack(spacing: 12) {
                    Icon("search", 21).foregroundStyle(Color.turquoise)
                    TextField("", text: $text, prompt: Text(question).foregroundStyle(Color.soft)).font(Theme.font(.text, 18)).foregroundStyle(Color.bright)
                        .focused($typing).submitLabel(.search).autocorrectionDisabled().tint(.turquoise)
                }
                .padding(.horizontal, 16).frame(height: 52).card(9)
                Button {
                    Touch.play("back")
                    browse.search = nil
                } label: { Icon("close", 19).foregroundStyle(Color.bright).frame(width: 46, height: 52) }
                    .buttonStyle(Push()).accessibilityLabel("Cerrar")
            }
            ScrollView {
                VStack(spacing: 8) {
                    if let message { Text(message).font(Theme.font(.text, 16)).foregroundStyle(Color.soft).padding(.top, 20) }
                    ForEach(text.isEmpty ? usual : found) { place in row(place) }
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .background(Color(0x14151D).ignoresSafeArea())
        .onAppear { typing = true }
        .task(id: text) { await look() }
    }

    /// Before writing anything: home, work and the last destinations.
    private var usual: [Place] {
        guard reason == .going else { return [] }
        return ([places.book.home, places.book.work].compactMap { $0 } + places.book.recents.prefix(8)).map(Place.init)
    }

    private func row(_ place: Place) -> some View {
        Button { choose(place) } label: {
            PlaceRow(picture: place.picture, title: place.name, detail: place.detail,
                     distance: store.fix.map { Words.distance(Geometry.distance($0.coordinate, place.coordinate)) } ?? "")
        }
        .buttonStyle(Push())
        .contextMenu { Button("Ver en el mapa", systemImage: "map") { browse.search = nil; browse.open(place) } }
    }

    private func choose(_ place: Place) {
        guard case .saving(let kind) = reason else { return browse.go(to: place) }
        Touch.play("mark")
        var kept = place
        kept.detail = [place.name, place.detail].filter { !$0.isEmpty }.joined(separator: ", ")
        PlaceStore.shared.save(kept, as: kind, name: kind == .home ? "Casa" : "Trabajo")
        browse.search = nil
    }

    private func look() async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        message = nil
        guard words.count > 1 else { return found = [] }
        try? await Task.sleep(for: .milliseconds(350)) // while it is being written
        guard !Task.isCancelled else { return }
        do {
            let places = try await PlaceSearch.find(words, near: store.fix?.coordinate)
            guard !Task.isCancelled else { return }
            found = places
            if places.isEmpty { message = "No encontré nada con ese nombre" }
        } catch {
            guard !Task.isCancelled else { return }
            found = []
            let failure = Failure(error)
            message = "\(failure.title). \(failure.detail)"
        }
    }
}
