import UIKit

@MainActor
public final class VAAlertAction {
    public enum Style {
        case `default`, cancel, destructive
    }

    public let title: String
    public let style: Style
    public let accessibilityIdentifier: String?
    public var tintColor: UIColor? { didSet { owner?.refreshActions() } }
    public var isEnabled = true { didSet { owner?.refreshActions() } }
    public var dismissesAlert = true
    let handler: ((VAAlertAction) -> Void)?
    weak var owner: VAAlertController?

    public init(
        title: String,
        style: Style = .default,
        tintColor: UIColor? = nil,
        accessibilityIdentifier: String? = nil,
        handler: ((VAAlertAction) -> Void)? = nil
    ) {
        self.title = title
        self.style = style
        self.tintColor = tintColor
        self.accessibilityIdentifier = accessibilityIdentifier
        self.handler = handler
    }
}
