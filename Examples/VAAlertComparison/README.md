# VAAlert comparison app

Open `Examples/VAAlertComparison/VAAlertComparison.xcodeproj`, select **VAAlertComparison**, and run on
an iOS Simulator or device. This standalone app links the repository's `VAAlert` product directly and has no remote dependencies.

Use Xcode 27.2 for the JSON-format comparison project, with an iOS 15+
run destination. iOS 26+ uses Liquid Glass; earlier runtimes retain the same package
layout and behavior with a material blur. Native alerts on earlier iOS versions
retain Apple's older appearance, so they are a behavioral reference on those systems.

## Compare interactively

1. Pick Confirmation, Destructive, Long content, Multiple actions, or Custom content.
2. Tap **Present Native**, interact, then tap **Present VAAlert** with the same setup.
3. Change appearance, text size, tint, layout direction, forced blur, or animation and repeat.
   In Custom content, entering a name enables the preferred action; the package
   uses a custom title/body with an SF Symbol and a text field.
4. Use **Run comparison sequence** to watch alternating presentation and dismissal.
   The event log records completion times, callbacks, and sampled scale/opacity.
5. Rotate, resize, or partially fold Duo with an alert open. VAAlert moves to the
   left of a vertical fold or below a horizontal fold, using the package's default pane policy.

The native and package fixtures receive identical title/message strings, action
order, and preferred action. Custom content deliberately adds an SF Symbol inside
the package body; the native control receives its equivalent plain text. The
package remains fully customizable; the defaults are calibrated to the iOS 26 alert.

Text-size overrides use public trait overrides on iOS 17+. On iOS 15–16, set the
system text size in Settings instead. Accessibility settings are read from the OS,
never simulated by overriding private APIs.

## Accessibility and behavior review

Repeat these checks for both buttons after changing each setting:

- **VoiceOver:** focus enters the title/content, follows the visual reading order,
  reaches every action, stays within the modal, and returns to the trigger on dismissal.
  A preferred action should not be announced as “selected.”
- **Escape:** a VoiceOver scrub or keyboard Escape invokes the enabled cancel action.
  A preferred enabled action responds to keyboard Return.
- **Reduce Motion:** the package fades without scaling, on both presentation and dismissal.
- **Reduce Transparency:** the package uses an opaque semantic background.
- **Increase Contrast:** check text contrast, action state, and the stronger surface border.
- **Dynamic Type:** content scrolls, actions remain reachable, and long labels stack.
- **Actions:** tap Cancel, a preferred action, and a destructive action. Reopen and repeat.
  Handlers run once, after dismissal, so they can safely start navigation.
- **Short layouts:** rotate long content to landscape and check both scrolling and actions.

The package uses public custom-presentation APIs and its own scale/fade transition.
It does not subclass UIAlertController or depend on its private hierarchy. Native
animation curves and materials may change between OS releases; this app provides
the live reference for checking those differences rather than claiming identical
system internals. Motion samples observe public presentation-layer properties in
the demo only.

## Automated checks

The package and comparison app deploy to iOS 15+. Xcode 27.2's XCTest framework
requires iOS 17+, so automated runtime tests start at iOS 17.4. The minimum-toolchain
CI job separately builds the package for iOS 15 devices and Simulators with Swift 6.2.
Those builds do not replace a runtime smoke check on iOS 15–16.

Run the **VAAlertComparison** scheme's unit/UI tests, or from the repository root:

```sh
xcodebuild test \
  -project Examples/VAAlertComparison/VAAlertComparison.xcodeproj \
  -scheme VAAlertComparison \
  -destination 'platform=iOS Simulator,name=iPhone Air,OS=27.2' \
  -parallel-testing-enabled NO
```

The unit checks exercise real modal presentation/dismissal and tint restoration.
UI checks capture native/package screenshots and button/title rectangles, perform
repeated actions, keep long-content actions reachable in landscape, and run the
alternating sequence. Screenshots and geometry are retained as XCTest attachments. Screenshots
from each active display are retained separately for Duo.

The same scheme includes **VAAlertPackageTests** for blur/glass, fold geometry,
keyboard commands, action reuse, and accessibility-trait regressions. Run just those
checks on iPhone Duo with:

```sh
xcodebuild test \
  -project Examples/VAAlertComparison/VAAlertComparison.xcodeproj \
  -scheme VAAlertComparison \
  -destination 'platform=iOS Simulator,name=iPhone Duo,OS=27.2' \
  -only-testing:VAAlertPackageTests
```

Use an older installed iOS Simulator to check the automatic blur fallback. On current
runtimes, the demo’s **Force blur** switch previews the same blur material.

Automated checks also cover live UIKit/SwiftUI resizing, content replacement and
containment, keyboard fallback, RTL action order, compact window sizes, action
ownership, and custom button accessibility traits. UI tests audit modal contrast,
hit regions, descriptions, traits, and clipping for both implementations. OCR-based
element detection is excluded because it reports obscured background text behind
native alerts too. Hardware-key UI checks first verify that the native control can
receive synthetic keys; they skip on runtimes that cannot. Responder-chain routing
and preservation of custom input focus are always covered by integration tests.

VoiceOver speech/focus gestures and system accessibility settings still warrant the
interactive checks above; screenshot assertions do not validate spoken output.

`testNativeActionOrderingReference` compares Cancel placement with the running
native controller, and `testNativeDefaultTypographyReference` compares default
and preferred fonts on iOS 26+. `testNativePlacementMatchesCurrentDisplayPose`
measures both alert centers and widths. On Duo, select each pose in Device Hub
and rerun that placement test to check the actual reserved regions:

```sh
xcodebuild test \
  -project Examples/VAAlertComparison/VAAlertComparison.xcodeproj \
  -scheme VAAlertComparison \
  -destination 'platform=iOS Simulator,name=iPhone Duo,OS=27.2' \
  -only-testing:VAAlertComparisonTests/VAAlertReadinessTests/testNativePlacementMatchesCurrentDisplayPose \
  -parallel-testing-enabled NO
```

The CI matrix runs in each simulator's current/default pose; it does not operate
Device Hub's fold controls. See the [parity review](../../Documentation/NativeParity.md)
for the recorded local validation and differences from UIKit.

On iOS 15–16, run the app and manually check presentation, blur, live SwiftUI sizing,
keyboard input, and dismissal. On iPad, repeat while resizing Split View or Stage
Manager windows.

## Continuous integration

The workflow uses GitHub-hosted `macos-26` and `xcode-27` runners. It builds the
standalone package with Xcode 26.0.1 / Swift 6.2 at the iOS 15 deployment target, and
runs the comparison suite on iOS 17.4, 18.4, 26.5, and 27.2, including Air, Duo, and
iPad. Missing standard Simulator runtimes are downloaded during setup. The workflow
runs for pull requests, main-branch pushes, version tags, and manual dispatch.

The public CI run can be verified after this repository is published. Builds with
an older SDK do not include Duo's division-region detection; use Xcode 27.2 for it.

The project and shared scheme are checked in. The project uses Xcode 27.2’s
[JSON configuration format](https://developer.apple.com/documentation/xcode/updating-your-xcode-project-configuration-file-format),
stored as `VAAlertComparison.xcodeproj/project.xcproj`. Edit the project directly in
Xcode; no project generator is required.
