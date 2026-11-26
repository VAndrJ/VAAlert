# Native alert parity review

Reviewed on November 24, 2026. The reference is `UIAlertController` with
`preferredStyle: .alert`, using identical text, actions, and preferred action.

VAAlert provides a customizable approximation of the iOS 26 alert. UIKit owns the
native implementation and can change its materials, motion, and metrics in later
releases. Exact pixel or animation parity is not an API guarantee.

## Findings and corrections

| Area | Result |
| --- | --- |
| Default text | The reference uses a 17 pt semibold title, 15 pt regular message, 17 pt medium action text, and semibold preferred action text. Defaults now retain UIKit text-style leading as well as matching size and weight, so wrapping text has the same baseline spacing. |
| Default spacing | Reduced the top inset from 24 to 22 pt and the content-to-action gap from 24 to 20 pt after measuring one-line and wrapping messages. |
| Action order | Cancel leads a horizontal row and ends a vertical list, independent of insertion order. Corrected VAAlert's display and accessibility order; the public array retains insertion order. |
| Action identity | Enabled state, tint, preferred action, and handlers remain attached to the same action after display reordering. At most one cancel action is accepted, as in UIKit. |
| Custom content | UIKit views and contained view controllers, including SwiftUI hosts, support live sizing and replacement. Their own constraints and accessibility determine content quality. |
| Keyboard | Docked/floating avoidance and pane fallback remain supported. Frames now reproject from screen coordinates on each layout, nonlocal notifications are ignored, and animation uses the supplied keyboard curve. |
| Pane boundaries | Removed outward integral rounding, which could expand a card beyond a fractional region. Fold margins touching a window edge are also excluded. |
| Appearance updates | Border colors now resolve against the alert's own traits. A notification delivered under a light host's traits no longer gives a dark alert a dark border. |
| Modal lifecycle | Existing checks cover repeated presentation, tint restoration, action delivery after dismissal, an action during presentation, and nested modal accessibility return targets. |

Typography and ordering were measured against the running native controller,
including alerts without an explicitly preferred action. UI tests retain native
and package screenshots; reference tests also record font and geometry metrics.

## iPhone Duo

Placement reads active division reserved regions in the presented view's
coordinates. It follows geometry and asymmetric safe areas rather than device
names, screen aspect ratio, or interface orientation.

| Pose | Placement policy |
| --- | --- |
| Closed, cover display | Center in the current window's safe area. |
| Fully open, inner display | Center in the current window's safe area. |
| Partially open, vertical division | Use the left pane. |
| Partially open, horizontal division | Use the bottom pane. |
| Division clipped by a window edge | Use the remaining unobstructed area. |
| Keyboard covers the preferred pane | Use a fitting unobstructed area, then another permitted pane; end editing if no area fits. |

The native and custom alerts were inspected while opening, closing, rotating, and
partially folding the iOS 27.2 Duo simulator. An integration reference test measures
their centers, width, and height in the current device pose. One-line and wrapping
message fixtures matched within one point in all four poses. Geometry tests additionally
cover clipped divisions, fractional regions, narrow windows, and keyboard fallback.

Duo division detection requires both an iOS 27.1+ SDK and runtime. The Objective-C
bridge compiles out with older SDKs. Build the host app with the current SDK to
adopt Duo's full display behavior; a package cannot set the host app's SDK or
scene configuration.

Apple's guidance explains the [Duo safe areas and resizing model](https://developer.apple.com/videos/play/tech-talks/111461/)
and the public [reserved-region API](https://developer.apple.com/documentation/uikit/uiviewreservedregion).

## Local validation

All selected checks below passed. Counts are per run, including repeated regression
checks; they are not counts of distinct tests across the whole matrix.

| Destination | Result |
| --- | --- |
| iPhone Duo, iOS 27.2 | 51 package/integration checks passed. Additional native geometry comparisons passed closed, open, book, and tabletop poses, with both message lengths. |
| iPhone 17, iOS 26.5 | 51 package/integration checks passed, including native font metrics and card geometry. |
| iPhone Air, iOS 27.2 | 54 package/integration/UI checks passed. Input and keyboard handling, long content in landscape, and modal accessibility audits were repeated after font/spacing calibration. All 33 package regressions passed again after the border-trait correction. |
| iPhone 16, iOS 18.4 | 49 package/integration checks passed; two iOS 26 visual references skipped. The border-trait regression also passed on the blur path. |
| iPad Pro 11-inch (M5), iOS 27.2 | 38 selected package/integration checks passed, including native geometry, UIKit/SwiftUI sizing, accessibility action labels, and keyboard fallback. |
| Standalone SPM, Xcode 26.6 | Release builds passed for generic iOS devices and Simulators at iOS 15 deployment, with Swift/Clang warnings treated as errors. |
| Comparison app, Xcode 27.2 | Built successfully through the open Xcode project for the Duo Simulator, in addition to command-line validation. |

The broader iPhone 18 Pro UI run also exercised comparison sequences, repeated
actions, RTL, and forced blur. Synthetic hardware-key delivery failed against the
native alert on that runtime, so the conditional test skipped; responder-chain
routing and input-focus preservation passed integration checks.

Final validation logs contained no Auto Layout constraint warnings. These are
local Simulator/build results, not a claim that remote CI or hardware release
testing has completed. The configured minimum-toolchain CI job uses Xcode 26.0.1 /
Swift 6.2; the locally available older toolchain was Xcode 26.6.

## Intentional differences and release checks

- VAAlert implements alert-style presentation. It does not implement action sheets,
  UIKit's text-field API, or private native content injection. Use custom body views
  for fields, progress, or other interactive content, and choose their initial input
  focus explicitly. Invalid preferred actions are ignored instead of raising UIKit's
  programmer-error exception.
- Glass uses public `UIGlassEffect`; shadow, border, and transition are VAAlert's
  own implementation. Native refraction, shadow rendering, and timing can differ.
- iOS 15–25 uses the same custom layout with a semantic blur, rather than copying
  those systems' older alert appearance.
- Custom widths, forced action axes, materials, fonts, and `dismissesAlert = false`
  intentionally allow behavior beyond the native reference.
- System VoiceOver speech/gestures, Switch Control, physical keyboards, and real
  Duo hardware need an interactive release pass. Automated accessibility audits
  and responder-chain tests do not establish every assistive-technology behavior.
- iOS 15–16 deployment is build-checked. Local runtime checks used iOS 18.4, 26.5,
  and 27.2; CI also configures iOS 17.4. The current XCTest runtime requires iOS 17+.

See the [comparison app guide](../Examples/VAAlertComparison/README.md) for running
the suite and the manual accessibility checklist.
