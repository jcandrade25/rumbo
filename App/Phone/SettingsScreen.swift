import SwiftUI

struct SettingsScreen: View {
    @ObservedObject private var store = NavigationStore.shared
    @State private var look = Preferences.look
    @State private var quiet = Preferences.quietTouches
    @State private var tolls = Preferences.avoidsTolls
    @State private var highways = Preferences.avoidsHighways
    @State private var rehearses = Preferences.rehearses

    var body: some View {
        Title("MAPA")
        HStack(spacing: 8) {
            ForEach(Preferences.Look.allCases, id: \.self) { option in
                Button {
                    Touch.play("select")
                    look = option
                    Preferences.look = option
                } label: {
                    Text(option.title).font(Theme.font(.bold, 16)).foregroundStyle(look == option ? Color(0x15161D) : Color.bright)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(look == option ? Color.white : Color.navy, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(Push())
                .accessibilityAddTraits(look == option ? .isSelected : [])
            }
        }
        Title("SONIDO")
        Switch(title: "Voz durante el viaje", detail: "Se oye encima de la música", on: Binding(get: { !store.muted }, set: { _ in store.toggleVoice() }))
        Switch(title: "Sonidos del menú", detail: "", on: Binding(get: { !quiet }, set: { quiet = !$0; Preferences.quietTouches = !$0 }))
        Title("RUTAS")
        Switch(title: "Evitar peajes", detail: "", on: Binding(get: { tolls }, set: { tolls = $0; Preferences.avoidsTolls = $0 }))
        Switch(title: "Evitar autopistas", detail: "", on: Binding(get: { highways }, set: { highways = $0; Preferences.avoidsHighways = $0 }))
        Switch(title: "Viaje de ensayo", detail: "Solo el próximo: el carro recorre la ruta solo, para verla sin moverte", on: Binding(get: { rehearses }, set: { rehearses = $0; Preferences.rehearses = $0 }))
        Title("DE DÓNDE SALE")
        VStack(alignment: .leading, spacing: 10) {
            credit("Mapa", "© colaboradores de OpenStreetMap, con OpenMapTiles y OpenFreeMap", "https://www.openstreetmap.org/copyright")
            credit("Dibujo del mapa", "MapLibre Native, licencia BSD", "https://github.com/maplibre/maplibre-native/blob/main/LICENSE.md")
            credit("Rutas, tráfico y lugares", "Apple Maps", "https://www.apple.com/legal/internet-services/maps/")
            credit("Reglas del viaje", "Horizon para iOS, de Petros Dhespollari, licencia MIT", "https://github.com/peterdsp/horizon-ios")
            credit("Letra", "Barlow, de Jeremy Tribby, licencia OFL", "https://github.com/jpt/barlow")
            credit("Código de Rumbo", "Abierto, licencia MIT", "https://github.com/jcandrade25/rumbo")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color.navy, in: RoundedRectangle(cornerRadius: 9))
        Text("Tus lugares y tus viajes se quedan en este iPhone. Para buscar y trazar la ruta se consulta a Apple, y el dibujo del mapa baja de OpenFreeMap.")
            .font(Theme.font(.text, 14)).foregroundStyle(Color.soft).padding(.horizontal, 4).padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func credit(_ title: String, _ text: String, _ address: String) -> some View {
        Link(destination: URL(string: address)!) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(.bold, 15)).foregroundStyle(Color.bright)
                Text(text).font(Theme.font(.text, 14)).foregroundStyle(Color.soft).multilineTextAlignment(.leading)
            }
        }
    }
}

private struct Switch: View {
    var title: String
    var detail: String
    @Binding var on: Bool

    var body: some View {
        Toggle(isOn: $on.animation(.easeOut(duration: 0.15))) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.font(.bold, 17)).foregroundStyle(Color.bright)
                if !detail.isEmpty { Text(detail).font(Theme.font(.text, 14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .tint(.turquoise)
        .padding(.horizontal, 14).padding(.vertical, 12).background(Color.navy, in: RoundedRectangle(cornerRadius: 9))
        .onChange(of: on) { Touch.play("select") }
    }
}
