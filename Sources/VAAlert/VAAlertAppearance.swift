import UIKit

@MainActor
public struct VAAlertAppearance {
    public enum Material {
        case automatic, blur
    }

    public enum ActionLayout {
        case automatic, horizontal, vertical
    }

    public var material: Material = .automatic
    public var actionLayout: ActionLayout = .automatic
    public var preferredWidth: CGFloat = 320
    public var cornerRadius: CGFloat = 40
    public var contentInsets = UIEdgeInsets(top: 22, left: 16, bottom: 16, right: 16)
    /// Additional horizontal space around the title and message, inside contentInsets.
    public var textHorizontalInset: CGFloat = 14
    public var screenMargin: CGFloat = 16
    public var contentSpacing: CGFloat = 8
    public var contentToActionSpacing: CGFloat = 20
    public var actionSpacing: CGFloat = 8
    public var minimumActionHeight: CGFloat = 48
    public var titleFont: UIFont = VAAlertAppearance.font(for: .headline)
    public var messageFont: UIFont = VAAlertAppearance.font(for: .subheadline)
    public var actionFont: UIFont = VAAlertAppearance.font(for: .body, weight: .medium)
    public var titleColor: UIColor = .label
    public var messageColor: UIColor = .secondaryLabel
    public var tintColor: UIColor = .systemBlue
    public var glassTintColor: UIColor?
    public var dimmingColor: UIColor = .black.withAlphaComponent(0.2)

    public init() {}

    private static func font(for style: UIFont.TextStyle, weight: UIFont.Weight? = nil) -> UIFont {
        // Text-style fonts retain UIKit's leading, unlike a same-size systemFont.
        // Start at Large so UIFontMetrics can scale once for the alert's actual traits.
        let font = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        guard let weight else { return font }
        let descriptor = font.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]])
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }
}
