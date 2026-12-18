import RumboKit
import SwiftUI

/// The map: the kinds of place on the left, what can be done on the right, and the search below.
struct MapScreen: View {
    @ObservedObject var browse: Browse
    @ObservedObject var map: GameMapView
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                filters.padding(.top, 16).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 12)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                if store.access == .refused || store.access == .vague { LocationHelp(vague: store.access == .vague) }
                if let place = browse.card {
                    PlaceCard(browse: browse, place: place)
                } else {
                    prompts.frame(maxWidth: .infinity, alignment: .trailing)
                    if !map.street.isEmpty { StreetPlate(name: map.street) }
                    searchBar
                }
                // The licence of the map asks for its name at sight.
                Text("© OpenStreetMap · OpenFreeMap").font(.system(size: 9)).foregroundStyle(.white.opacity(0.75)).edged()
                    .frame(maxWidth: .infinity).padding(.top, -4)
            }
            .padding(.horizontal, 12).padding(.bottom, -14)
        }
    }

    private var filters: some View {
        VStack(spacing: 0) {
            tile("me", "Mi ubicación", bar: nil, on: false) {
                Touch.play("select")
                map.recenter()
            }
            tile("map", "Todo el mapa", bar: .hot, on: browse.kind == nil) { browse.show(nil) }
            ForEach(Kind.allCases) { kind in
                tile(kind.rawValue, kind.title, bar: Color(uiColor: Theme.colour(of: kind.rawValue)), on: browse.kind == kind) { browse.show(kind) }
            }
        }
        .padding(.vertical, 2)
        .background { LinearGradient(colors: [Color(0x1F212C), Color(0x32343F)], startPoint: .leading, endPoint: .trailing).opacity(0.95) }
        .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
    }

    private func tile(_ icon: String, _ label: String, bar: Color?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                if on { LinearGradient(colors: [Color(0xC9C9CF), .white], startPoint: .leading, endPoint: .trailing).padding(.vertical, 3).padding(.horizontal, 5) }
                if on && browse.loading { ProgressView().tint(.ink) } else { Icon(icon, 28).foregroundStyle(on ? Color(0x15161D) : Color.bright) }
            }
            .frame(width: 52, height: 52)
            .overlay(alignment: .leading) { if let bar { bar.frame(width: 4).padding(.vertical, 3).offset(x: -6) } }
        }
        .buttonStyle(Push())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var prompts: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if !map.following { Prompt(title: "VOLVER", icon: "me") { Touch.play("select"); map.recenter() } }
            Prompt(title: map.flat ? "VISTA 3D" : "VISTA 2D", icon: "map") { Touch.play("select"); map.flat.toggle() }
            Prompt(title: "AÑADIR MARCADOR", icon: "mark") { browse.open(map.snapped ?? map.spot(at: map.aim)) }
            Prompt(title: "FIJAR DESTINO", icon: "route") { setDestination() }
        }
    }

    private func setDestination() {
        if let snapped = map.snapped { return browse.go(to: snapped) } // stuck to a place: there it goes
        if let here = store.fix?.coordinate, Geometry.distance(here, map.aim) < 40 {
            Touch.play("back")
            store.tell(NavigationStore.Notice(title: "Mueve el mapa", detail: "Ponlo en el lugar y vuelve a tocar FIJAR DESTINO"))
        } else {
            browse.go(to: map.spot(at: map.aim))
        }
    }

    private var searchBar: some View {
        Button {
            Touch.play("select")
            browse.search = .going
        } label: {
            HStack(spacing: 0) {
                Text("¿A dónde vamos?").font(Theme.font(.text, 18)).foregroundStyle(Color(0xB9BBCA)).padding(.leading, 18)
                Spacer()
                Icon("search", 25).foregroundStyle(Color.ink).frame(width: 60, height: 56).background(Color.turquoise)
            }
            .frame(height: 56)
            .background(Color.navy.opacity(0.95))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color(0x3C3E4C), lineWidth: 1) }
        }
        .buttonStyle(Push())
    }
}

private struct LocationHelp: View {
    var vague: Bool

    var body: some View {
        HStack(spacing: 12) {
            Icon("warning", 24).foregroundStyle(Color.amber)
            Text(vague ? "Con la ubicación aproximada no puedo guiarte. Activa la exacta." : "Sin permiso de ubicación no puedo mostrarte ni guiarte.")
                .font(Theme.font(.text, 15)).foregroundStyle(Color.bright)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            WordButton(title: "PERMITIR", colour: .amber) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
        .padding(12).card().padding(.leading, 60)
    }
}

/// A place of the map, to go there or to keep it.
private struct PlaceCard: View {
    @ObservedObject var browse: Browse
    var place: Place
    @ObservedObject private var places = PlaceStore.shared
    @ObservedObject private var store = NavigationStore.shared

    private var saved: SavedPlace? { places.book.places.first { $0.id == place.id && $0.kind != .recent } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Badge(picture: place.picture, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(place.name).font(Theme.font(.bold, 21)).foregroundStyle(Color.bright).lineLimit(2)
                    Text(detail).font(Theme.font(.text, 15)).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { browse.open(nil) } label: { Icon("close", 18).foregroundStyle(Color.soft).frame(width: 44, height: 44) }
                    .buttonStyle(Push()).accessibilityLabel("Cerrar")
            }
            HStack(spacing: 10) {
                WordButton(title: "IR", colour: .turquoise, wide: true) { browse.go(to: place) }
                if let saved {
                    WordButton(title: "QUITAR", colour: Color(0xAEB1C4)) {
                        places.remove(saved.id)
                        browse.open(nil)
                    }
                } else {
                    SaveMenu(place: place) { browse.open(nil) }
                }
            }
        }
        .padding(16).card()
    }

    private var detail: String {
        let away = store.fix.map { Words.distance(Geometry.distance($0.coordinate, place.coordinate)) }
        return [away ?? "", place.detail].filter { !$0.isEmpty }.joined(separator: " · ") // the end is what may be cut
    }
}

/// Keeps a place as home, as work or as a mark.
struct SaveMenu: View {
    var place: Place
    var done: () -> Void = {}

    var body: some View {
        Menu {
            Button("Marcador", systemImage: "mappin") { save(.mark) }
            Button("Trabajo", systemImage: "briefcase") { save(.work, "Trabajo") }
            Button("Casa", systemImage: "house") { save(.home, "Casa") }
        } label: {
            Text("GUARDAR").font(Theme.font(.menu, 20)).foregroundStyle(Color(0x14141A)).padding(.horizontal, 18).frame(minHeight: 48)
                .background(Color.hot, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func save(_ kind: SavedPlace.Kind, _ name: String? = nil) {
        var kept = place
        if name != nil { kept.detail = [place.name, place.detail].filter { !$0.isEmpty }.joined(separator: ", ") }
        Touch.play("mark")
        PlaceStore.shared.save(kept, as: kind, name: name)
        done()
    }
}
