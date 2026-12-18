import RumboKit
import UIKit

/// The box next to the cursor that says what it is stuck to: the name, and under it what kind of place it is. A touch
/// opens that place.
@MainActor
final class SnapLabel: UIView {
    var onTap: () -> Void = {}
    private let title = UILabel(), detail = UILabel()
    /// In the car the letters are bigger and the box wider.
    private let margin: CGSize, widest: CGFloat

    init(large: Bool) {
        margin = large ? CGSize(width: 10, height: 8) : CGSize(width: 8, height: 6)
        widest = large ? 300 : 220
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.85)
        layer.cornerRadius = 4
        for (label, font, colour) in [(title, Theme.uiFont(.bold, large ? 22 : 17), UIColor.white), (detail, Theme.uiFont(.text, large ? 16 : 13), Theme.soft)] {
            label.font = font
            label.textColor = colour
            label.numberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    /// Takes the words and the size they need; where it goes is for the map to say.
    func show(_ label: PlaceLabel) {
        title.text = label.title
        detail.text = label.detail
        detail.isHidden = label.detail.isEmpty
        accessibilityLabel = label.detail.isEmpty ? label.title : "\(label.title), \(label.detail)"
        let room = widest - 2 * margin.width, free = CGSize(width: room, height: .greatestFiniteMagnitude)
        let top = title.sizeThatFits(free), bottom = detail.isHidden ? .zero : detail.sizeThatFits(free)
        let width = ceil(min(max(top.width, bottom.width), room))
        title.frame = CGRect(x: margin.width, y: margin.height, width: width, height: ceil(top.height))
        detail.frame = CGRect(x: margin.width, y: title.frame.maxY, width: width, height: ceil(bottom.height))
        bounds.size = CGSize(width: width + 2 * margin.width, height: (detail.isHidden ? title.frame.maxY : detail.frame.maxY) + margin.height)
    }

    override func accessibilityActivate() -> Bool {
        onTap()
        return true
    }

    @objc private func tapped() { onTap() }
}
