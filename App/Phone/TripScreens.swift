import RumboKit
import SwiftUI

/// The routes there are, to choose one and go.
struct RoutesPanel: View {
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                Badge(picture: store.destination?.picture ?? "place", size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.destination?.name ?? "").font(Theme.font(.bold, 21)).foregroundStyle(Color.bright).lineLimit(2)
                    Text(store.destination?.detail ?? "").font(Theme.font(.text, 15)).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    Touch.play("back")
                    store.cancel()
                } label: { Icon("close", 19).foregroundStyle(Color.soft).frame(width: 44, height: 44) }
                    .buttonStyle(Push()).accessibilityLabel("Cancelar")
            }
            .padding(.leading, 14).padding(.vertical, 12).padding(.trailing, 6).card()
            Spacer()
            VStack(spacing: 8) {
                ForEach(Array(store.routes.enumerated()), id: \.element.id) { index, route in
                    Button {
                        Touch.play("select")
                        store.select(index)
                    } label: { row(route, first: index == 0, on: index == store.selected) }
                        .buttonStyle(Push())
                        .accessibilityAddTraits(index == store.selected ? .isSelected : [])
                }
                WordButton(title: "INICIAR", colour: .turquoise, wide: true) { store.start() }.padding(.top, 4)
            }
            .padding(12).card()
        }
        .padding(.horizontal, 12).padding(.bottom, 2)
    }

    private func row(_ route: Route, first: Bool, on: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(Words.time(route.time)).font(Theme.font(.menu, 25))
                    if first, store.routes.count > 1 {
                        Text("MÁS RÁPIDA").font(Theme.font(.menu, 13)).foregroundStyle(Color.ink).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(on ? Color.ink.opacity(0.18) : Color.turquoise, in: RoundedRectangle(cornerRadius: 4))
                    }
                    if route.hasTolls { Icon("toll", 17) }
                }
                Text(route.name.isEmpty ? Words.distance(route.distance) : "\(Words.distance(route.distance)) por \(Words.withArticle(route.name))")
                    .font(Theme.font(.text, 15)).opacity(0.75).lineLimit(1)
                if let notice = route.notices.first { Text(notice).font(Theme.font(.text, 13)).opacity(0.75).lineLimit(2) }
            }
            Spacer(minLength: 4)
        }
        .foregroundStyle(on ? Color(0x15161D) : Color.bright)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background {
            if on {
                LinearGradient(colors: [Color(0xD6D6DC), .white], startPoint: .leading, endPoint: .trailing)
            } else {
                Color(0x2A2B38)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .combine)
    }
}

/// A trip under way: the next turn on top, the arrival below.
struct DrivingScreen: View {
    @ObservedObject var map: GameMapView
    @ObservedObject private var store = NavigationStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            turn
            if store.trip?.rehearsed == true {
                Text("VIAJE DE ENSAYO").font(Theme.font(.menu, 15)).foregroundStyle(Color.ink).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.amber, in: RoundedRectangle(cornerRadius: 6))
            }
            if let next = store.nextStep, let step = store.step, next.at - step.at < 500, !store.rerouting, !store.astray { then(next) }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading) {
                    Spacer()
                    if !map.street.isEmpty { StreetPlate(name: map.street) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 10) {
                    RoundButton(icon: store.muted ? "mute" : "voice", label: "Voz", on: !store.muted) {
                        Touch.play("select")
                        store.toggleVoice()
                    }
                    RoundButton(icon: "overview", label: "Toda la ruta", on: map.overview) {
                        Touch.play("select")
                        map.overview.toggle()
                    }
                    if !map.following {
                        RoundButton(icon: "me", label: "Volver al carro") {
                            Touch.play("select")
                            map.recenter()
                        }
                    }
                    Spacer()
                    speed
                }
                .padding(.top, 4)
            }
            summary
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 2)
        .background(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 90).ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private var turn: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                if store.rerouting {
                    Text("Buscando otra ruta").font(Theme.font(.bold, 23)).foregroundStyle(Color.bright)
                } else if store.astray {
                    Text("Fuera de la ruta").font(Theme.font(.bold, 23)).foregroundStyle(Color.bright)
                    Text("Vuelve a la línea del mapa").font(Theme.font(.text, 15)).foregroundStyle(Color.soft)
                } else if let step = store.step {
                    Text(step.headline).font(Theme.font(.bold, 23)).foregroundStyle(Color.bright).lineLimit(step.onto.isEmpty ? 2 : 1).minimumScaleFactor(0.7)
                    Text(Words.distance(store.progress?.toStep ?? 0)).font(Theme.font(.text, 21)).foregroundStyle(Color.bright).monospacedDigit()
                    if !step.onto.isEmpty { Text(step.onto).font(Theme.font(.text, 15)).foregroundStyle(Color.soft).lineLimit(1) }
                } else {
                    Text("Sigue la ruta").font(Theme.font(.bold, 23)).foregroundStyle(Color.bright)
                }
            }
            .padding(.leading, 20).padding(.trailing, 10).frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Color.turquoise
                if store.rerouting {
                    ProgressView().controlSize(.large).tint(.ink)
                } else if store.astray {
                    Icon("warning", 44).foregroundStyle(Color.ink)
                } else if let step = store.step {
                    Image(uiImage: TurnArt.arrow(step, on: store.route, side: 60)).renderingMode(.template).foregroundStyle(Color.ink)
                }
            }
            .frame(width: 98)
        }
        .frame(height: 98).background(Color.navy).clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color.rim, lineWidth: 1) }
        .shadow(color: .black.opacity(0.45), radius: 9, y: 4)
        .accessibilityElement(children: .combine)
    }

    private func then(_ step: Step) -> some View {
        HStack(spacing: 9) {
            Image(uiImage: TurnArt.arrow(step, on: store.route, side: 21)).renderingMode(.template).foregroundStyle(Color.turquoise)
            Text("Luego, " + step.brief)
                .font(Theme.font(.text, 15)).foregroundStyle(Color.bright).lineLimit(1)
        }
        .padding(.horizontal, 13).padding(.vertical, 8).card(9, opacity: 0.92)
    }

    private var speed: some View {
        VStack(alignment: .trailing, spacing: -4) {
            Text("\(Int(((store.fix?.speed ?? 0) * 3.6).rounded()))").font(Theme.font(.digits, 48))
            Text("KM/H").font(Theme.font(.menu, 15))
        }
        .foregroundStyle(Color.bright).edged()
        // The names of the streets go under it.
        .background { EllipticalGradient(colors: [.ink.opacity(0.75), .ink.opacity(0)]).padding(.horizontal, -34).padding(.vertical, -22) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(((store.fix?.speed ?? 0) * 3.6).rounded())) kilómetros por hora")
    }

    private var summary: some View {
        HStack(spacing: 14) {
            // The numbers of a long trip are longer, and then all three get smaller.
            ViewThatFits(in: .horizontal) {
                facts(27)
                facts(25)
                facts(23)
                facts(21)
                facts(19)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            WordButton(title: "TERMINAR") {
                Touch.play("back")
                store.stop()
            }
        }
        .padding(.leading, 18).padding(.trailing, 12).frame(height: 88).card()
    }

    private func facts(_ size: CGFloat) -> some View {
        HStack(spacing: size * 0.6) {
            fact(store.arrival.map { Self.clock.string(from: $0) } ?? "", "llegada", size)
            fact(Words.time(store.progress?.remainingTime ?? 0).uppercased(), "faltan", size)
            fact(Words.distance(store.progress?.remaining ?? 0).uppercased(), "distancia", size)
        }
    }

    private func fact(_ value: String, _ name: String, _ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(Theme.font(.menu, size)).foregroundStyle(Color.bright).monospacedDigit()
            Text(name).font(Theme.font(.text, 14)).foregroundStyle(Color.soft)
        }
        .lineLimit(1).minimumScaleFactor(0.6).accessibilityElement(children: .combine)
    }

    static let clock: DateFormatter = {
        let clock = DateFormatter()
        clock.dateFormat = "h:mm"
        return clock
    }()
}
