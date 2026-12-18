import SwiftUI

extension Color {
    static let navy = Color(uiColor: Theme.navy), rim = Color(uiColor: Theme.ring), soft = Color(uiColor: Theme.soft), ink = Color(uiColor: Theme.ink)
    static let turquoise = Color(uiColor: Theme.turquoise), hot = Color(uiColor: Theme.pink), amber = Color(uiColor: Theme.orange)
    static let bright = Color(0xF6F6FA)
}

extension View {
    /// Letters that read over the map, with a black edge.
    func edged() -> some View {
        shadow(color: .ink, radius: 0.4, x: 1, y: 0).shadow(color: .ink, radius: 0.4, x: -1, y: 0)
            .shadow(color: .ink, radius: 0.4, x: 0, y: 1).shadow(color: .ink, radius: 0.4, x: 0, y: -1)
    }

    /// The dark box behind cards and panels.
    func card(_ radius: CGFloat = 11, opacity: Double = 0.96) -> some View {
        background(Color.navy.opacity(opacity), in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.rim, lineWidth: 1) }
            .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
    }
}

/// No effect of its own except a small push.
struct Push: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).scaleEffect(configuration.isPressed ? 0.95 : 1).opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// A solid button with a word in capitals. Next to something long, the button keeps its word whole.
struct WordButton: View {
    var title: String
    var colour = Color.hot
    var wide = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(Theme.font(.menu, 20)).foregroundStyle(Color(0x14141A)).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 18).frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
                .background(colour, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(Push())
        .fixedSize(horizontal: !wide, vertical: false)
    }
}

/// What a button does, with its sign, at the edge of the map.
struct Prompt: View {
    var title: String
    var icon: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Text(title).font(Theme.font(.menu, 19)).tracking(0.4).foregroundStyle(Color.bright).edged()
                Icon(icon, 16).foregroundStyle(Color.ink).frame(width: 29, height: 29).background(.white, in: Circle())
                    .overlay { Circle().stroke(Color.ink, lineWidth: 1.5) }
            }
            .frame(minHeight: 40)
        }
        .buttonStyle(Push())
    }
}

/// A round button over the map. The orange ring says that it is on.
struct RoundButton: View {
    var icon: String
    var label: String
    var on = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(icon, 22).foregroundStyle(on ? Color.amber : Color.bright).frame(width: 48, height: 48).background(Color(0x1D1D28).opacity(0.95), in: Circle())
                .overlay { Circle().strokeBorder(on ? Color.amber : Color(0x6F6E74), lineWidth: 3) }
                .overlay { Circle().stroke(Color(0x0C0D14), lineWidth: 2) }
        }
        .buttonStyle(Push())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The green sign of a street.
struct StreetPlate: View {
    var name: String

    var body: some View {
        Text(name).font(Theme.font(.text, 17)).foregroundStyle(.white).lineLimit(1)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(Color(uiColor: Theme.plate), in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color(uiColor: Theme.plateEdge), lineWidth: 1.5) }
            .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
            .accessibilityLabel("Calle: \(name)")
    }
}

/// The square pin of a kind of place, out of the map.
struct Badge: View {
    var picture: String
    var size: CGFloat = 34

    var body: some View {
        Icon(picture, size * 0.6).foregroundStyle(Color.ink).frame(width: size, height: size)
            .background(Color(uiColor: Theme.colour(of: picture)), in: RoundedRectangle(cornerRadius: size * 0.26))
            .overlay { RoundedRectangle(cornerRadius: size * 0.26).stroke(Color.ink, lineWidth: 2) }
    }
}

/// One line of a list: its pin, its name and something more.
struct PlaceRow: View {
    var picture: String
    var title: String
    var detail = ""
    var distance = ""

    var body: some View {
        HStack(spacing: 14) {
            Badge(picture: picture)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.font(.bold, 18)).foregroundStyle(Color.bright).lineLimit(1)
                if !detail.isEmpty { Text(detail).font(Theme.font(.text, 14)).foregroundStyle(Color.soft).lineLimit(1) }
            }
            Spacer(minLength: 8)
            if !distance.isEmpty { Text(distance).font(Theme.font(.menu, 17)).foregroundStyle(Color.soft) }
        }
        .padding(.vertical, 10).padding(.horizontal, 14)
        .background(Color.navy, in: RoundedRectangle(cornerRadius: 9))
    }
}

/// A few options side by side, one of them chosen.
struct Options<Option: Hashable>: View {
    var all: [Option]
    var title: (Option) -> String
    var colour = Color.navy
    @Binding var chosen: Option

    var body: some View {
        HStack(spacing: 8) {
            ForEach(all, id: \.self) { option in
                Button {
                    Touch.play("select")
                    chosen = option
                } label: {
                    Text(title(option)).font(Theme.font(.bold, 16)).foregroundStyle(chosen == option ? Color(0x15161D) : Color.bright)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(chosen == option ? Color.white : colour, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(Push())
                .accessibilityAddTraits(chosen == option ? .isSelected : [])
            }
        }
    }
}

struct Title: View {
    var text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(Theme.font(.menu, 17)).tracking(0.6).foregroundStyle(Color.soft).padding(.top, 14).padding(.leading, 4)
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}
