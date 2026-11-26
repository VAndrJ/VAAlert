# VAAlert

[![StandWithUkraine](https://raw.githubusercontent.com/vshymanskyy/StandWithUkraine/main/badges/StandWithUkraine.svg)](https://github.com/vshymanskyy/StandWithUkraine/blob/main/docs/README.md)
[![Support Ukraine](https://img.shields.io/badge/Support-Ukraine-FFD500?style=flat&labelColor=005BBB)](https://opensource.fb.com/support-ukraine)

[![Language](https://img.shields.io/badge/language-Swift%206.2%2B-orangered.svg?style=flat)](https://www.swift.org)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-iOS%2015%2B-lightgrey.svg)](Package.swift)
[![SPM](https://img.shields.io/badge/SPM-compatible-limegreen.svg?style=flat)](https://github.com/swiftlang/swift-package-manager)
[![Tests](https://github.com/VAndrJ/VAAlert/actions/workflows/swift.yml/badge.svg)](https://github.com/VAndrJ/VAAlert/actions/workflows/swift.yml)

Customizable iOS alerts with the iOS 26 look. Use UIKit or SwiftUI for the title
and body, and style each button. Liquid Glass on iOS 26+, blur on earlier versions.

**Requirements:** iOS 15+, Swift 6.2+, and Xcode 26+. The comparison app uses Xcode 27.2.
Duo fold detection requires the iOS 27.1+ SDK and runtime; older SDKs use standard placement.
See [validation coverage](Examples/VAAlertComparison/README.md#automated-checks) for tested runtimes and manual checks.
See the [native parity review](Documentation/NativeParity.md) for measured differences and release validation.

## Preview

Captured on iPhone Air and the open iPhone Duo, both running iOS 27.2.

| iPhone Air | iPhone Duo |
| :---: | :---: |
| <img src="Documentation/Images/iphone-air-vaalert.png" width="220" alt="VAAlert on iPhone Air"> | <img src="Documentation/Images/iphone-duo-vaalert.png" width="320" alt="VAAlert on the open iPhone Duo"> |

<details>
<summary>Compare with native alerts</summary>

| Device | Native | VAAlert |
| :--- | :---: | :---: |
| iPhone Air | <img src="Documentation/Images/iphone-air-native.png" width="220" alt="Native alert on iPhone Air"> | <img src="Documentation/Images/iphone-air-vaalert.png" width="220" alt="VAAlert on iPhone Air"> |
| iPhone Duo | <img src="Documentation/Images/iphone-duo-native.png" width="300" alt="Native alert on iPhone Duo"> | <img src="Documentation/Images/iphone-duo-vaalert.png" width="300" alt="VAAlert on iPhone Duo"> |

</details>

<details>
<summary>Custom content and blur</summary>

**Custom content**, with “Test” as the sample input:

| iPhone Air | iPhone Duo |
| :---: | :---: |
| <img src="Documentation/Images/iphone-air-custom-content.png" width="220" alt="Custom VAAlert with Test entered on iPhone Air"> | <img src="Documentation/Images/iphone-duo-custom-content.png" width="320" alt="Custom VAAlert with Test entered on iPhone Duo"> |

**Blur material**, using the demo’s Force blur option:

| iPhone Air | iPhone Duo |
| :---: | :---: |
| <img src="Documentation/Images/iphone-air-blur.png" width="220" alt="VAAlert using blur on iPhone Air"> | <img src="Documentation/Images/iphone-duo-blur.png" width="320" alt="VAAlert using blur on iPhone Duo"> |

</details>

<details>
<summary>Presentation and dismissal animations</summary>

The animations alternate native and VAAlert dialogs, slowed for comparison.

| iPhone Air | iPhone Duo |
| :---: | :---: |
| <img src="Documentation/Images/iphone-air-transitions.gif" width="220" alt="Native and VAAlert transitions on iPhone Air"> | <img src="Documentation/Images/iphone-duo-transitions.gif" width="320" alt="Native and VAAlert transitions on iPhone Duo"> |

</details>

<details>
<summary>iPhone Duo folded layouts</summary>

| Vertical fold · left pane | Horizontal fold · bottom pane |
| :---: | :---: |
| <img src="Documentation/Images/iphone-duo-fold-vertical.png" width="320" alt="VAAlert in the left pane of a partially folded Duo"> | <img src="Documentation/Images/iphone-duo-fold-horizontal.png" width="240" alt="VAAlert in the bottom pane after rotating the partially folded Duo"> |

</details>

## Install

In Xcode, add this URL under **Package Dependencies** and select the `VAAlert` product:

```text
https://github.com/VAndrJ/VAAlert.git
```

## Quick start

Present an alert from your view controller on the main actor:

```swift
import VAAlert

let alert = VAAlertController(
    title: "Delete recording?",
    message: "This cannot be undone."
)
alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))

let delete = VAAlertAction(title: "Delete", style: .destructive) { _ in
    // Delete the recording.
}
alert.addAction(delete)
alert.preferredAction = delete

present(alert, animated: true)
```

Action handlers run after dismissal, so they can safely open another screen.
Add an action before assigning it as `preferredAction`; unrelated actions are ignored.
Use at most one cancel action. Its button moves to the leading position in a row
or the bottom of a vertical list, matching UIKit.

## Custom content

Mix strings and UIKit views:

```swift
VAAlertController(title: "Profile", bodyView: profileView)
VAAlertController(titleView: headerView, message: "Your changes are saved.")
VAAlertController(titleView: headerView, bodyView: profileView)
```

Or use SwiftUI:

```swift
import SwiftUI

let alert = VAAlertController(title: "Notifications") {
    Label("Stay informed", systemImage: "bell.badge")
}
```

Use `VAAlertAppearance` to change fonts, colors, spacing, and layout. Actions support
individual tints and enabled states. Subclass `VAAlertController` to create reusable alerts.

See the [customization guide](Documentation/Customization.md) for appearance options,
custom buttons, live content updates, and preset examples.

## Accessibility and layout

Supports Dynamic Type, VoiceOver, keyboard actions, Reduce Motion, and Reduce
Transparency. Content scrolls when space is limited; custom views need their own
accessibility labels.

On a partially folded iPhone Duo (iOS 27.1+), alerts use the left pane for a vertical
fold and the bottom pane for a horizontal fold. If the keyboard leaves that pane
unusable, the alert moves to another unobstructed pane. If none is usable, it ends
editing to keep the alert's controls accessible.

## Try the demo

Open [VAAlertComparison.xcodeproj](Examples/VAAlertComparison/VAAlertComparison.xcodeproj)
and run the **VAAlertComparison** scheme. Compare native and VAAlert dialogs with
different content, text sizes, colors, and animations.

See the [comparison guide](Examples/VAAlertComparison/README.md) for tests and accessibility checks.

## Author and license

Volodymyr Andriienko · [MIT license](LICENSE).
