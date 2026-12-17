import SwiftUI

/// The iPhone: the map behind everything, and over it what the moment asks for.
struct RootView: View {
    @StateObject private var browse = Browse()
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        ZStack {
            MapHolder(map: browse.map).ignoresSafeArea()
            switch store.phase {
            case .idle: IdleScreen(browse: browse, map: browse.map)
            case .choosing: RoutesPanel()
            case .driving: DrivingScreen(map: browse.map)
            case .arrived: ArrivedScreen()
            }
            if store.asking != nil { Planning() }
            if let notice = store.notice {
                VStack(spacing: 3) {
                    Text(notice.title).font(Theme.font(.bold, 19)).foregroundStyle(Color.bright)
                    Text(notice.detail).font(Theme.font(.text, 16)).foregroundStyle(Color.soft)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 13).card()
                .padding(.horizontal, 24).frame(maxHeight: .infinity, alignment: .center)
                .transition(.opacity).allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: store.phase)
        .animation(.easeOut(duration: 0.2), value: store.notice)
        .persistentSystemOverlays(store.phase == .driving ? .hidden : .automatic)
        .onChange(of: store.phase, initial: true) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = phase == .driving // the screen stays on during a trip
        }
    }
}

private struct MapHolder: UIViewRepresentable {
    let map: GameMapView

    func makeUIView(context: Context) -> GameMapView { map }
    func updateUIView(_ view: GameMapView, context: Context) {}
}

/// No trip: the menu on top, and the map or one of the lists.
private struct IdleScreen: View {
    @ObservedObject var browse: Browse
    @ObservedObject var map: GameMapView
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                menu
                switch browse.tab {
                case .map: MapScreen(browse: browse, map: map)
                case .places: page { PlacesScreen(browse: browse) }
                case .trips: page { TripsScreen(browse: browse) }
                case .settings: page { SettingsScreen() }
                }
            }
            if let search = browse.search { SearchScreen(browse: browse, reason: search) }
        }
    }

    private var menu: some View {
        HStack(spacing: 24) {
            ForEach(Tab.allCases) { tab in
                Button {
                    Touch.play("tab")
                    browse.tab = tab
                } label: {
                    Text(tab.title).font(Theme.font(.menu, 21)).tracking(0.4).lineLimit(1).fixedSize()
                        .foregroundStyle(tab == browse.tab ? Color.hot : Color(0xF3F3F7))
                        .padding(.vertical, 9)
                        .overlay(alignment: .bottom) {
                            if tab == browse.tab {
                                LinearGradient(stops: [.init(color: .hot.opacity(0), location: 0), .init(color: .hot, location: 0.2),
                                                       .init(color: .hot, location: 0.8), .init(color: .hot.opacity(0), location: 1)],
                                               startPoint: .leading, endPoint: .trailing).frame(height: 2)
                            }
                        }
                }
                .buttonStyle(Push())
                .accessibilityAddTraits(tab == browse.tab ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 8)
        .background { LinearGradient(colors: [Color(0x20222D), Color(0x252733)], startPoint: .top, endPoint: .bottom).opacity(0.95).ignoresSafeArea(edges: .top) }
        .overlay(alignment: .bottom) { Color(0x0C0E16).frame(height: 1) }
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { VStack(spacing: 8) { content() }.padding(.horizontal, 14).padding(.bottom, 30) }
            .scrollIndicators(.hidden)
            .background(Color(0x14151D).opacity(0.96).ignoresSafeArea(edges: .bottom))
    }
}

private struct Planning: View {
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        HStack(spacing: 14) {
            ProgressView().tint(.turquoise)
            VStack(alignment: .leading, spacing: 3) {
                Text("Buscando la ruta").font(Theme.font(.bold, 18)).foregroundStyle(Color.bright)
                Text(store.asking?.name ?? "").font(Theme.font(.text, 15)).foregroundStyle(Color.soft).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
                Touch.play("back")
                store.cancel()
            } label: { Icon("close", 18).foregroundStyle(Color.soft).frame(width: 44, height: 44) }
                .buttonStyle(Push()).accessibilityLabel("Cancelar")
        }
        .padding(.leading, 18).padding(.vertical, 12).padding(.trailing, 6).card()
        .padding(.horizontal, 12).padding(.bottom, 4).frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// The end of a trip, as a mission ends in a video game.
private struct ArrivedScreen: View {
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 6) {
                Text("¡LLEGASTE!").font(Theme.font(.title, 54)).foregroundStyle(Color(0xFFD464)).edged().lineLimit(1).minimumScaleFactor(0.6)
                Text(store.destination?.name ?? "").font(Theme.font(.text, 20)).foregroundStyle(Color.bright).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20).padding(.vertical, 22).frame(maxWidth: .infinity)
            .background { LinearGradient(colors: [.black.opacity(0), .black.opacity(0.75), .black.opacity(0.75), .black.opacity(0)], startPoint: .top, endPoint: .bottom).padding(.vertical, -26) }
            Spacer()
            WordButton(title: "LISTO", colour: .turquoise, wide: true) {
                Touch.play("select")
                store.finish()
            }
            .padding(.horizontal, 12).padding(.bottom, 4)
        }
    }
}
