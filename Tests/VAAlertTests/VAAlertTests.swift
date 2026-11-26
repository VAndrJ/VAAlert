import SwiftUI
import UIKit
import XCTest
@testable import VAAlert

@MainActor
final class VAAlertTests: XCTestCase {
    func testFoldUsesLeftPaneForVerticalDivisionAndBottomPaneForHorizontalDivision() {
        let bounds = CGRect(x: 0, y: 24, width: 800, height: 900)
        XCTAssertEqual(
            VAAlertLayout.usableRegion(in: bounds, divisions: [CGRect(x: 380, y: 0, width: 40, height: 950)]),
            CGRect(x: 0, y: 24, width: 380, height: 900)
        )
        XCTAssertEqual(
            VAAlertLayout.usableRegion(in: bounds, divisions: [CGRect(x: 0, y: 430, width: 800, height: 40)]),
            CGRect(x: 0, y: 470, width: 800, height: 454)
        )
    }

    func testFlatDisplayAndDivisionsOutsideWindowKeepFullSafeArea() {
        let bounds = CGRect(x: 0, y: 24, width: 400, height: 750)
        for divisions in [[], [CGRect(x: 200, y: 0, width: 0, height: 800)], [CGRect(x: 600, y: 0, width: 40, height: 800)]] {
            XCTAssertEqual(VAAlertLayout.usableRegion(in: bounds, divisions: divisions), bounds)
        }
    }

    func testDivisionAtWindowEdgeStillExcludesItsInteractiveMargin() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 700)
        for division in [
            CGRect(x: -20, y: 0, width: 40, height: 900),
            CGRect(x: 380, y: 0, width: 40, height: 900),
            CGRect(x: 0, y: -20, width: 800, height: 40),
            CGRect(x: 0, y: 680, width: 800, height: 40),
        ] {
            let region = VAAlertLayout.usableRegion(in: bounds, divisions: [division])
            XCTAssertTrue(bounds.contains(region))
            XCTAssertFalse(region.isEmpty)
            XCTAssertFalse(region.intersects(division))
        }
    }

    func testFoldGeometryWinsOverWindowAspectRatio() {
        // Covers orientation lock and a resized window: no portrait/landscape heuristic.
        let bounds = CGRect(x: 0, y: 0, width: 900, height: 500)
        let result = VAAlertLayout.usableRegion(in: bounds, divisions: [CGRect(x: 0, y: 230, width: 900, height: 40)])
        XCTAssertEqual(result, CGRect(x: 0, y: 270, width: 900, height: 230))
    }

    func testKeyboardOutsideSelectedPaneDoesNotDisplaceAlert() {
        let region = CGRect(x: 0, y: 0, width: 380, height: 900)
        XCTAssertEqual(VAAlertLayout.avoidingKeyboard(CGRect(x: 420, y: 450, width: 380, height: 450), in: region), region)
        XCTAssertEqual(
            VAAlertLayout.avoidingKeyboard(CGRect(x: 0, y: 600, width: 800, height: 300), in: region),
            CGRect(x: 0, y: 0, width: 380, height: 600)
        )
    }

    func testCustomViewsAndHostingControllersKeepContainment() {
        let body = UILabel()
        body.text = "Custom body"
        let first = VAAlertController(title: "Title", bodyView: body)
        first.loadViewIfNeeded()
        XCTAssertTrue(body.isDescendant(of: first.view))
        let second = VAAlertController(message: "Message") { Text("Custom title") }
        second.loadViewIfNeeded()
        XCTAssertEqual(second.children.count, 1)
        XCTAssertTrue(second.children[0].parent === second)
        let both = VAAlertController(title: { Text("Title") }, body: { Text("Body") })
        both.loadViewIfNeeded()
        XCTAssertEqual(both.children.count, 2)
    }

    func testTintEnabledStateAndActionsAddedAfterLoadingUpdateButtons() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        alert.loadViewIfNeeded()
        let action = VAAlertAction(title: "Delete", style: .destructive, accessibilityIdentifier: "delete")
        alert.addAction(action)
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        XCTAssertEqual(button.tintColor, .systemRed)
        action.tintColor = .systemGreen
        action.isEnabled = false
        XCTAssertEqual(button.tintColor, .systemGreen)
        XCTAssertFalse(button.isEnabled)
    }

    func testHandlerRunsOnceAndOnlyAfterDismissalCompletes() throws {
        let alert = DeferredDismissAlert(title: "Title", message: "Message")
        var calls = 0
        alert.addAction(VAAlertAction(title: "Confirm") { _ in calls += 1 })
        alert.loadViewIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        button.sendActions(for: .touchUpInside)
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(calls, 0)
        XCTAssertEqual(alert.dismissals, 1)
        alert.completion?()
        XCTAssertEqual(calls, 1)
    }

    func testSameAlertCanPerformAnActionAfterBeingPresentedAgain() throws {
        let alert = DeferredDismissAlert(title: "Title", message: "Message")
        var calls = 0
        alert.addAction(VAAlertAction(title: "Confirm") { _ in calls += 1 })
        alert.loadViewIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        for _ in 0..<2 {
            button.sendActions(for: .touchUpInside)
            alert.completion?()
        }
        XCTAssertEqual(alert.dismissals, 2)
        XCTAssertEqual(calls, 2)
    }

    func testPreferredAndDisabledActionsExposeCorrectAccessibilityTraits() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        let action = VAAlertAction(title: "Confirm")
        alert.addAction(action)
        alert.preferredAction = action
        alert.loadViewIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        XCTAssertFalse(button.accessibilityTraits.contains(.selected))
        action.isEnabled = false
        XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))
        action.isEnabled = true
        XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled))
    }

    func testKeyboardReturnAndEscapeUsePreferredAndCancelActions() {
        let alert = DeferredDismissAlert(title: "Title", message: "Message")
        let preferred = VAAlertAction(title: "Confirm")
        alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(preferred)
        alert.preferredAction = preferred
        alert.loadViewIfNeeded()
        let commands = alert.keyCommands ?? []
        XCTAssertTrue(commands.contains { $0.input == UIKeyCommand.inputEscape })
        let enter = commands.first { $0.input == "\r" }!
        _ = alert.perform(enter.action, with: enter)
        XCTAssertEqual(alert.dismissals, 1)
        alert.completion?()
        let escape = commands.first { $0.input == UIKeyCommand.inputEscape }!
        _ = alert.perform(escape.action, with: escape)
        XCTAssertEqual(alert.dismissals, 2)
    }

    func testEscapeRequiresAnEnabledCancelAction() {
        let alert = DeferredDismissAlert(title: "Title", message: "Message")
        let cancel = VAAlertAction(title: "Cancel", style: .cancel)
        alert.addAction(cancel)
        cancel.isEnabled = false
        XCTAssertFalse(alert.accessibilityPerformEscape())
        cancel.isEnabled = true
        XCTAssertTrue(alert.accessibilityPerformEscape())
        XCTAssertEqual(alert.dismissals, 1)
    }

    func testShortPaneScrollsContentAndKeepsActionsInsideCard() throws {
        let alert = FixedRegionAlert(title: "Title", message: String(repeating: "Long message. ", count: 100))
        alert.region = CGRect(x: 0, y: 450, width: 800, height: 300)
        alert.addAction(VAAlertAction(title: "No", style: .cancel))
        alert.addAction(VAAlertAction(title: "Yes"))
        alert.loadViewIfNeeded()
        alert.view.frame = CGRect(x: 0, y: 0, width: 800, height: 800)
        alert.view.layoutIfNeeded()
        let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
        XCTAssertTrue(alert.region.contains(card.frame))
        for button in descendants(card).compactMap({ $0 as? UIButton }) {
            XCTAssertTrue(card.bounds.contains(button.convert(button.bounds, to: card)))
        }
        XCTAssertTrue(descendants(card).compactMap { $0 as? UIScrollView }.contains { $0.isScrollEnabled })
    }

    func testBlurMaterialIsAvailableOnEverySupportedOS() throws {
        var appearance = VAAlertAppearance()
        appearance.material = .blur
        let alert = VAAlertController(title: "Title", message: "Message", appearance: appearance)
        alert.loadViewIfNeeded()
        let effect = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIVisualEffectView }.first)
        if !UIAccessibility.isReduceTransparencyEnabled { XCTAssertTrue(effect.effect is UIBlurEffect) }
    }

    func testAutomaticMaterialUsesNativeGlassWhenAvailable() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        alert.loadViewIfNeeded()
        let effect = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIVisualEffectView }.first)
        guard !UIAccessibility.isReduceTransparencyEnabled else { return }
        if #available(iOS 26.0, *) {
            XCTAssertTrue(effect.effect is UIGlassEffect)
        } else {
            XCTAssertTrue(effect.effect is UIBlurEffect)
        }
    }

    func testMaterialUpdatesUseAlertTraitsInsteadOfAmbientTraits() throws {
        let alert = VAAlertController(title: "Dark alert", message: "Light host")
        alert.overrideUserInterfaceStyle = .dark
        alert.loadViewIfNeeded()
        XCTAssertEqual(alert.traitCollection.userInterfaceStyle, .dark)
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            NotificationCenter.default.post(name: UIContentSizeCategory.didChangeNotification, object: nil)
        }
        let effect = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIVisualEffectView }.first)
        let color = UIColor(cgColor: try XCTUnwrap(effect.layer.borderColor))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        XCTAssertGreaterThan(min(red, green, blue), 0.9, "A dark alert needs a light border even when the notification's ambient traits are light")
    }

    func testAccessibilityTextSizesStackActionsWithoutClipping() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        alert.addAction(VAAlertAction(title: "No", style: .cancel))
        alert.addAction(VAAlertAction(title: "Yes"))
        let container = UIViewController()
        container.addChild(alert)
        container.view.addSubview(alert.view)
        alert.didMove(toParent: container)
        if #available(iOS 17.0, *) {
            alert.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        } else {
            container.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge), forChild: alert)
        }
        alert.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        alert.view.layoutIfNeeded()
        let buttons = descendants(alert.view).compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons.count, 2)
        // UIKit places Cancel last when the actions become vertical.
        XCTAssertGreaterThanOrEqual(buttons[0].frame.minY, buttons[1].frame.maxY)
        XCTAssertEqual(buttons[0].frame.width, buttons[1].frame.width)
    }

    private func descendants(_ view: UIView) -> [UIView] {
        view.subviews.flatMap { [$0] + descendants($0) }
    }
}

@MainActor
private final class DeferredDismissAlert: VAAlertController {
    var completion: (() -> Void)?
    var dismissals = 0

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        dismissals += 1
        self.completion = completion
    }
}

@MainActor
private final class FixedRegionAlert: VAAlertController {
    var region = CGRect.zero
    override func presentationRegion() -> CGRect { region }
}


extension VAAlertTests {
    func testCancelReordersWithAxisChangesAndKeepsActionIdentity() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        let confirm = VAAlertAction(title: "Continue")
        let cancel = VAAlertAction(title: "Cancel", style: .cancel)
        alert.addAction(confirm)
        alert.addAction(cancel)
        alert.loadViewIfNeeded()
        alert.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        alert.view.layoutIfNeeded()
        let buttons = descendants(alert.view).compactMap { $0 as? UIButton }
        let stack = try XCTUnwrap(buttons.first?.superview as? UIStackView)
        XCTAssertEqual(stack.arrangedSubviews.compactMap { ($0 as? UIButton)?.configuration?.title }, ["Cancel", "Continue"])
        XCTAssertTrue(alert.actions[0] === confirm)
        XCTAssertTrue(alert.actions[1] === cancel)
        let third = VAAlertAction(title: "Later")
        alert.addAction(third)
        alert.view.layoutIfNeeded()
        XCTAssertEqual(stack.arrangedSubviews.compactMap { ($0 as? UIButton)?.configuration?.title }, ["Continue", "Later", "Cancel"])
        XCTAssertEqual(stack.accessibilityElements?.compactMap { ($0 as? UIButton)?.accessibilityLabel }, ["Continue", "Later", "Cancel"])
        cancel.isEnabled = false
        XCTAssertFalse(try XCTUnwrap(buttons.first { $0.configuration?.title == "Cancel" }).isEnabled)
        XCTAssertTrue(try XCTUnwrap(buttons.first { $0.configuration?.title == "Continue" }).isEnabled)
    }

    func testFractionalPaneNeverExpandsAcrossItsBoundary() throws {
        var appearance = VAAlertAppearance()
        appearance.screenMargin = 0
        let alert = FixedRegionAlert(title: "Title", message: "Message", appearance: appearance)
        alert.region = CGRect(x: 20.25, y: 40.25, width: 240.25, height: 300.25)
        alert.addAction(VAAlertAction(title: "OK"))
        alert.loadViewIfNeeded()
        alert.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        alert.view.layoutIfNeeded()
        XCTAssertTrue(alert.region.contains(alert.transitionCard.frame))
    }

    func testPreferredActionRejectsUnattachedAndForeignActions() {
        let alert = VAAlertController(title: "Confirm", message: nil)
        var foreignCalls = 0
        let foreign = VAAlertAction(title: "Foreign") { _ in foreignCalls += 1 }
        foreign.dismissesAlert = false
        alert.preferredAction = foreign
        XCTAssertNil(alert.preferredAction)
        let other = VAAlertController()
        other.addAction(foreign)
        let own = VAAlertAction(title: "Own")
        alert.addAction(own)
        alert.preferredAction = own
        alert.preferredAction = foreign
        XCTAssertTrue(alert.preferredAction === own)
        alert.preferredAction = nil
        alert.loadViewIfNeeded()
        let command = alert.keyCommands!.first { $0.input == "\r" }!
        _ = alert.perform(command.action, with: command)
        XCTAssertEqual(foreignCalls, 0)
    }

    func testTitleAndMessageUpdateBeforeAndAfterLoading() {
        let alert = VAAlertController(title: "Initial", message: "Initial body")
        XCTAssertEqual(alert.title, "Initial")
        XCTAssertEqual(alert.message, "Initial body")
        alert.title = "Before loading"
        alert.message = "Body before loading"
        alert.loadViewIfNeeded()
        XCTAssertTrue(descendants(alert.view).compactMap { ($0 as? UILabel)?.text }.contains("Before loading"))
        alert.title = "After loading"
        alert.message = "Body after loading"
        let labels = descendants(alert.view).compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(labels.contains("After loading"))
        XCTAssertTrue(labels.contains("Body after loading"))
        XCTAssertFalse(labels.contains("Before loading"))
        alert.title = nil
        alert.message = nil
        XCTAssertTrue(descendants(alert.view).compactMap { $0 as? UILabel }.isEmpty)
    }

    func testReplacingContentDetachesOnlyTheChangedChildController() {
        let title = ContentLifecycleController()
        let body = ContentLifecycleController()
        let alert = VAAlertController(titleContent: .viewController(title), bodyContent: .viewController(body))
        alert.loadViewIfNeeded()
        let bodyView = body.view
        alert.title = "Text title"
        XCTAssertNil(title.parent)
        XCTAssertNil(title.view.superview)
        XCTAssertEqual(title.detachments, 1)
        XCTAssertTrue(body.parent === alert)
        XCTAssertTrue(body.view === bodyView)
        XCTAssertEqual(body.detachments, 0)
        let replacement = ContentLifecycleController()
        alert.bodyContent = .viewController(replacement)
        XCTAssertNil(body.parent)
        XCTAssertEqual(body.detachments, 1)
        XCTAssertTrue(replacement.parent === alert)
        XCTAssertNil(alert.message)
        alert.message = "Text body"
        XCTAssertNil(replacement.parent)
        XCTAssertEqual(replacement.detachments, 1)
        XCTAssertEqual(alert.children.count, 0)
    }

    func testCustomButtonTraitsSurviveStateTintAndPreferenceUpdates() throws {
        let alert = AccessibleButtonAlert(title: "Playback", message: "Preview")
        let action = VAAlertAction(title: "Play")
        alert.addAction(action)
        alert.loadViewIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        XCTAssertTrue(button.accessibilityTraits.contains(.startsMediaSession))
        action.isEnabled = false
        action.tintColor = .systemPurple
        alert.preferredAction = action
        XCTAssertTrue(button.accessibilityTraits.contains(.startsMediaSession))
        XCTAssertTrue(button.accessibilityTraits.contains(.button))
        XCTAssertTrue(button.accessibilityTraits.contains(.notEnabled))
        action.isEnabled = true
        XCTAssertTrue(button.accessibilityTraits.contains(.startsMediaSession))
        XCTAssertFalse(button.accessibilityTraits.contains(.notEnabled))
        XCTAssertFalse(button.accessibilityTraits.contains(.selected))
    }

    func testKeyboardCoveringBottomPaneFallsBackWithoutCrossingFold() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 700)
        let fold = CGRect(x: 0, y: 330, width: 800, height: 40)
        let preferred = VAAlertLayout.usableRegion(in: bounds, divisions: [fold])
        let alternatives = VAAlertLayout.unoccludedRegions(in: bounds, excluding: [fold])
        let result = VAAlertLayout.keyboardRegion(preferred: preferred, alternatives: alternatives, avoiding: preferred, minimumSize: CGSize(width: 100, height: 188))
        XCTAssertEqual(result, CGRect(x: 0, y: 0, width: 800, height: 330))
        XCTAssertFalse(result.intersects(fold))
        XCTAssertFalse(result.intersects(preferred))
    }

    func testFloatingKeyboardCanUseSpaceBelowOrBesideIt() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 900)
        for keyboard in [CGRect(x: 0, y: 0, width: 800, height: 200), CGRect(x: 0, y: 0, width: 300, height: 900), CGRect(x: 300, y: 300, width: 200, height: 200)] {
            let result = VAAlertLayout.avoidingKeyboard(keyboard, in: bounds)
            XCTAssertTrue(bounds.contains(result))
            XCTAssertFalse(result.isEmpty)
            XCTAssertFalse(result.intersects(keyboard))
        }
        XCTAssertEqual(VAAlertLayout.avoidingKeyboard(bounds, in: bounds), .zero)
    }

    func testUsablePreferredPaneWinsEvenWhenAnotherPaneIsLarger() {
        let preferred = CGRect(x: 0, y: 400, width: 800, height: 500)
        let result = VAAlertLayout.keyboardRegion(preferred: preferred, alternatives: [CGRect(x: 0, y: 0, width: 800, height: 350)], avoiding: CGRect(x: 0, y: 700, width: 800, height: 200), minimumSize: CGSize(width: 100, height: 188))
        XCTAssertEqual(result, CGRect(x: 0, y: 400, width: 800, height: 300))
    }

    func testLayoutAdaptsToCompactWindowsAndTabletSizes() throws {
        for size in [CGSize(width: 280, height: 300), CGSize(width: 320, height: 480), CGSize(width: 402, height: 874), CGSize(width: 1024, height: 768)] {
            let alert = FixedRegionAlert(title: "Title", message: String(repeating: "Long content. ", count: 100))
            alert.region = CGRect(origin: .zero, size: size)
            alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(VAAlertAction(title: "Continue"))
            alert.loadViewIfNeeded()
            alert.view.frame = alert.region
            alert.view.layoutIfNeeded()
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            XCTAssertTrue(alert.region.contains(card.frame), "\(size)")
            let button = try XCTUnwrap(descendants(card).compactMap { $0 as? UIButton }.first)
            XCTAssertTrue(card.bounds.intersects(button.convert(button.bounds, to: card)), "\(size)")
        }
    }

    func testRightToLeftLayoutMirrorsHorizontalActions() throws {
        let alert = VAAlertController(title: "عنوان", message: "رسالة")
        alert.addAction(VAAlertAction(title: "إلغاء", style: .cancel))
        alert.addAction(VAAlertAction(title: "موافق"))
        alert.loadViewIfNeeded()
        alert.view.semanticContentAttribute = .forceRightToLeft
        alert.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        alert.view.layoutIfNeeded()
        let buttons = descendants(alert.view).compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons.count, 2)
        XCTAssertGreaterThan(buttons[0].frame.minX, buttons[1].frame.minX)
    }
}

@MainActor
private final class ContentLifecycleController: UIViewController {
    var detachments = 0
    override func willMove(toParent parent: UIViewController?) {
        if parent == nil { detachments += 1 }
        super.willMove(toParent: parent)
    }
}

@MainActor
private final class AccessibleButtonAlert: VAAlertController {
    override func updateButton(_ button: UIButton, for action: VAAlertAction) {
        super.updateButton(button, for: action)
        button.accessibilityTraits.insert(.startsMediaSession)
    }
}


extension VAAlertTests {
    func testKeyboardRegionRejectsEveryUndersizedCandidate() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 320)
        let keyboard = CGRect(x: 0, y: 60, width: 400, height: 260)
        let minimum = CGSize(width: 100, height: 188)
        for alternatives in [[], [bounds], [CGRect(x: 500, y: 0, width: 70, height: 100)]] {
            XCTAssertEqual(VAAlertLayout.keyboardRegion(preferred: bounds, alternatives: alternatives, avoiding: keyboard, minimumSize: minimum), .zero)
        }
    }

    func testKeyboardRegionChoosesUsablePreferredAreaOverLargerNarrowStrip() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 10_000)
        let keyboard = CGRect(x: 10, y: 200, width: 390, height: 9_800)
        let result = VAAlertLayout.keyboardRegion(preferred: bounds, alternatives: [], avoiding: keyboard, minimumSize: CGSize(width: 100, height: 188))
        XCTAssertEqual(result, CGRect(x: 0, y: 0, width: 400, height: 200))
    }

    func testUnrelatedKeyboardKeepsAShortPreferredPane() {
        let preferred = CGRect(x: 0, y: 0, width: 380, height: 160)
        let otherPane = CGRect(x: 420, y: 0, width: 380, height: 900)
        let result = VAAlertLayout.keyboardRegion(preferred: preferred, alternatives: [otherPane], avoiding: CGRect(x: 420, y: 600, width: 380, height: 300), minimumSize: CGSize(width: 100, height: 188))
        XCTAssertEqual(result, preferred)
    }

    func testNilAccessibilityReturnTargetIsCapturedOncePerPresentation() {
        let alert = VAAlertController(title: "Title", message: nil)
        let state = AccessibilityFocusTestState()
        alert.accessibility = VAAlertAccessibility(
            focusedElement: { state.snapshots += 1; return state.focused },
            screenChanged: { state.restored = $0 as AnyObject? }
        )
        alert.viewWillAppear(false)
        let childTarget = UIView()
        state.focused = childTarget
        alert.viewWillAppear(false)
        alert.viewDidDisappear(false)
        XCTAssertEqual(state.snapshots, 1)
        XCTAssertNil(state.restored)
        alert.viewWillAppear(false)
        alert.viewDidDisappear(false)
        XCTAssertEqual(state.snapshots, 2)
        XCTAssertTrue(state.restored === childTarget)
    }

    func testAccessibilityReturnTargetIsNotRetained() {
        let alert = VAAlertController(title: "Title", message: nil)
        var target: UIView? = UIView()
        let weakTarget = { [weak target] in target }
        let state = AccessibilityFocusTestState()
        alert.accessibility = VAAlertAccessibility(
            focusedElement: { [weak target] in state.snapshots += 1; return target },
            screenChanged: { state.restored = $0 as AnyObject? }
        )
        alert.viewWillAppear(false)
        target = nil
        XCTAssertNil(weakTarget())
        alert.viewWillAppear(false)
        alert.viewDidDisappear(false)
        XCTAssertEqual(state.snapshots, 1)
        XCTAssertNil(state.restored)
    }
}

@MainActor
private final class AccessibilityFocusTestState {
    var focused: AnyObject?
    var restored: AnyObject?
    var snapshots = 0
}
