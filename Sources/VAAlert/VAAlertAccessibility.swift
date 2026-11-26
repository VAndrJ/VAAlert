import UIKit

/// Instance-scoped system access keeps focus lifecycle tests independent of VoiceOver settings.
@MainActor
struct VAAlertAccessibility {
    var focusedElement: @MainActor () -> AnyObject? = {
        guard UIAccessibility.isVoiceOverRunning else { return nil }
        return UIAccessibility.focusedElement(using: .notificationVoiceOver) as AnyObject?
    }
    var screenChanged: @MainActor (Any?) -> Void = {
        UIAccessibility.post(notification: .screenChanged, argument: $0)
    }
}
