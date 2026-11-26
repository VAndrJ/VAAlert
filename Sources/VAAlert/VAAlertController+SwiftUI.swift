import SwiftUI

public extension VAAlertController {
    convenience init<Body: View>(
        title: String?,
        appearance: VAAlertAppearance? = nil,
        @ViewBuilder body: () -> Body
    ) {
        self.init(titleContent: title.map(Content.text), bodyContent: .viewController(Self.host(body())), appearance: appearance)
    }

    convenience init<Title: View>(
        message: String?,
        appearance: VAAlertAppearance? = nil,
        @ViewBuilder title: () -> Title
    ) {
        self.init(titleContent: .viewController(Self.host(title())), bodyContent: message.map(Content.text), appearance: appearance)
    }

    convenience init<Title: View, Body: View>(
        appearance: VAAlertAppearance? = nil,
        @ViewBuilder title: () -> Title,
        @ViewBuilder body: () -> Body
    ) {
        self.init(titleContent: .viewController(Self.host(title())), bodyContent: .viewController(Self.host(body())), appearance: appearance)
    }

    private static func host<Content: View>(_ content: Content) -> UIHostingController<Content> {
        let controller = UIHostingController(rootView: content)
        controller.view.backgroundColor = .clear
        if #available(iOS 16.0, *) { controller.sizingOptions = .intrinsicContentSize }
        return controller
    }
}
