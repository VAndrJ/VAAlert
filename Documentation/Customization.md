# Customizing VAAlert

Use these examples on the main actor.

## Custom title and body

Combine strings and UIKit views in either section:

```swift
VAAlertController(title: "Profile", bodyView: profileView)
VAAlertController(titleView: customTitleView, message: "Changes are saved automatically.")
VAAlertController(titleView: customTitleView, bodyView: customBodyView)
```

Or use SwiftUI builders:

```swift
import SwiftUI
import VAAlert

let alert = VAAlertController(title: "Notifications") {
    Label("Stay informed about new activity", systemImage: "bell.badge")
        .padding(.vertical, 8)
}

let anotherAlert = VAAlertController(message: "Choose how to continue.") {
    Label("Ready", systemImage: "checkmark.circle")
}

let fullyCustomAlert = VAAlertController(
    title: { Text("Welcome").font(.headline) },
    body: { Label("Your account is ready", systemImage: "person.crop.circle.badge.checkmark") }
)
```

The designated initializer accepts `Content.text`, `.view`, or `.viewController` for
either section. Custom views should have an intrinsic size or Auto Layout constraints
that determine their height at a constrained width. Content view controllers,
including SwiftUI hosting controllers, keep proper child-controller containment.
Decorative SF Symbols can be hidden from accessibility; label meaningful icons in
your custom content.

Update content before or after presentation:

```swift
alert.title = "Upload complete"
alert.message = "Your file is ready."
alert.bodyContent = .view(progressView)
```

`title` and `message` return text content, or nil for a custom view. Assigning a
string replaces the corresponding custom content; assigning nil removes it.
Updating one section preserves the other section and its child controller.

Custom inputs choose their own initial focus. For example, after adding actions,
present an alert containing a text field with:

```swift
present(alert, animated: true) {
    textField.becomeFirstResponder()
}
```

An input that becomes first responder in a child controller's `viewDidAppear`
also keeps its focus. VAAlert takes keyboard-command focus only when no content
input has already taken it.

## Actions and appearance

```swift
var appearance = VAAlertAppearance()
appearance.tintColor = .systemPurple
appearance.preferredWidth = 360
appearance.actionLayout = .automatic

let alert = VAAlertController(title: "Sync paused", message: "Try again when you are ready.", appearance: appearance)
alert.addAction(VAAlertAction(title: "Later", style: .cancel))
let retry = VAAlertAction(title: "Retry", tintColor: .systemOrange) { _ in
    // Retry the operation.
}
alert.addAction(retry)
alert.preferredAction = retry

retry.isEnabled = false
retry.tintColor = .systemGreen
```

`VAAlertAppearance` controls fonts, colors, width, corner radius, insets, spacing,
material, and action layout. Preferred actions use a filled accent surface and
emphasized text. Other actions use a neutral surface, with optional individual tints.
Action state and tint changes update an alert that is already visible. Add an action
before setting it as `preferredAction`; unattached or foreign actions are ignored.
Set `dismissesAlert = false` on an action to run its handler immediately and keep
the alert open; the default dismisses first.

The automatic layout puts short pairs of actions side by side, and stacks longer
labels, larger action lists, and accessibility text sizes. Content and actions scroll
independently when space is limited. Keyboard changes, safe areas, rotation, and
window resizing update the layout.

As in UIKit, Cancel appears at the leading edge of a horizontal row and at the
bottom of a vertical list. The `actions` array keeps insertion order. Each action
belongs to one alert, and an alert accepts at most one cancel action. Default action
text uses medium weight; the preferred action uses at least semibold weight.

Background taps keep the alert open by default. Set `dismissesOnBackgroundTap = true`
to let a background tap invoke an enabled cancel action.

## Reusable presets

Expose just the handlers callers need:

```swift
import VAAlert

@MainActor
final class RetryAlert: VAAlertController {
    init(onCancel: (() -> Void)? = nil, onRetry: @escaping () -> Void) {
        super.init(
            titleContent: .text("Connection failed"),
            bodyContent: .text("Check your connection and try again.")
        )
        addAction(VAAlertAction(title: "Cancel", style: .cancel) { _ in onCancel?() })
        let retry = VAAlertAction(title: "Retry") { _ in onRetry() }
        addAction(retry)
        preferredAction = retry
    }
}
```

Override `makeButton(for:)` and `updateButton(_:for:)` to use your own button
components. The controller wires action events and mirrors the enabled state,
preserving custom accessibility traits while maintaining `.button` and `.notEnabled`.

## Accessibility

- Dynamic Type scales text and switches action layout when needed.
- VoiceOver focus enters the content, stays inside the modal, and returns on dismissal.
  Full-screen child presentations preserve the original return target; reusing the alert captures a new one.
- VoiceOver Escape or keyboard Escape invokes an enabled cancel action.
- Keyboard Return invokes the enabled preferred action.
- Disabled actions expose the disabled trait; preferred actions are not marked selected.
- Reduce Motion uses a fade without scaling.
- Reduce Transparency replaces the material with an opaque surface.
- Increase Contrast strengthens the surface border.

Custom content remains responsible for its own accessibility labels, grouping, and
reading order. Use the comparison app's [manual checklist](../Examples/VAAlertComparison/README.md#accessibility-and-behavior-review)
to review VoiceOver speech and gestures with your own views.

## iPhone Duo and adaptive layout

On iOS 27.1+, the alert reads the view's active division reserved regions. A vertical
fold places the alert in the left pane; a horizontal fold places it in the bottom
pane. Flat displays keep the alert centered. Region geometry determines placement,
including when orientation is locked.

The package's minimum toolchain is Swift 6.2 / Xcode 26. The division-region bridge
is compiled only with an iOS 27.1+ SDK; older SDKs retain standard safe-area placement.

Keyboard avoidance supports docked and floating keyboards. The preferred pane stays
in use while it can fit content and an action. Otherwise the alert uses another
unobstructed pane, never crossing the fold. When the keyboard hides, placement
returns to the preferred pane. If no region can fit the content and an action, editing
ends and the alert returns to its normal pane. During that recovery the card is hidden
rather than showing controls in a zero-height viewport. A keyboard outside the
preferred pane leaves its placement unchanged.

Keyboard frames are converted from screen coordinates on every layout, so avoidance
stays aligned during a fold, rotation, or window resize. Notifications explicitly
marked as belonging to another app are ignored. Keyboard animations follow the
system-provided duration and curve.

Override `presentationRegion()` to supply a different pane policy, and
`keyboardFallbackRegions()` to restrict the alternative regions your app permits.

[Back to the README](../README.md)
