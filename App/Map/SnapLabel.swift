import RumboKit
import UIKit

/// The box next to the cursor that says what it is stuck to: the name, and under it what kind of place it is. A touch
/// opens that place: the map hears it, because the box lets every finger through to the map under it.
@MainActor
final class SnapLabel: UIView {
    /// What VoiceOver does with it: the same as a touch on it.
    var onTap: () -> Void = {}
    /// Bigger letters and a wider box, for a car with the points to hold them.
    var large = false {
        didSet { if large != oldValue { dress() } }
    }
    private let title = UILabel(), detail = UILabel()
    private var margin: CGSize { large ? CGSize(width: 10, height: 8) : CGSize(width: 8, height: 6) }
    private var widest: CGFloat { large ? 300 : 220 }
    /// The room it was last fitted to; below zero when the words or the letters changed since.
    private var room: CGFloat = -1

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.85)
        layer.cornerRadius = 4
        for (label, colour, lines) in [(title, UIColor.white, 2), (detail, Theme.soft, 1)] {
            label.textColor = colour
            label.numberOfLines = lines
            label.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
        dress()
        isAccessibilityElement = true
        accessibilityTraits = .button
        // A finger that starts a drag on the box moves the map, as anywhere else.
        isUserInteractionEnabled = false
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    private func dress() {
        title.font = Theme.uiFont(.bold, large ? 22 : 17)
        detail.font = Theme.uiFont(.text, large ? 16 : 13)
        room = -1
    }

    /// Takes the words; `fit(room:)` gives it its size, and where it goes is for the map to say.
    func show(_ label: PlaceLabel) {
        title.text = label.title
        detail.text = label.detail
        detail.isHidden = label.detail.isEmpty
        accessibilityLabel = label.detail.isEmpty ? label.title : "\(label.title), \(label.detail)"
        room = -1
    }

    /// As wide as its words, up to the widest box and to `room`, the points there are beside the cursor. A name that does
    /// not fit goes on in a second line.
    func fit(room: CGFloat) {
        guard room != self.room else { return }
        self.room = room
        let inner = max(min(widest, room) - 2 * margin.width, 40), free = CGSize(width: inner, height: .greatestFiniteMagnitude)
        let top = title.sizeThatFits(free), bottom = detail.isHidden ? .zero : detail.sizeThatFits(free)
        let width = ceil(min(max(top.width, bottom.width), inner))
        title.frame = CGRect(x: margin.width, y: margin.height, width: width, height: ceil(top.height))
        detail.frame = CGRect(x: margin.width, y: title.frame.maxY, width: width, height: ceil(bottom.height))
        bounds.size = CGSize(width: width + 2 * margin.width, height: (detail.isHidden ? title.frame.maxY : detail.frame.maxY) + margin.height)
    }

    override func accessibilityActivate() -> Bool {
        onTap()
        return true
    }
}
