import SwiftUI
import UIKit
@testable import VAAlert
import XCTest
@testable import VAAlertComparison

@MainActor
final class VAAlertComparisonTests: XCTestCase {
    func testNativeFixtureUsesTheSameContentAndActions() throws {
        let controller = ComparisonViewController()
        let alert = try XCTUnwrap(controller.makeAlert(native: true) as? UIAlertController)
        XCTAssertEqual(alert.title, AlertScenario.confirmation.title)
        XCTAssertEqual(alert.message, AlertScenario.confirmation.message)
        XCTAssertEqual(alert.actions.compactMap(\.title), AlertScenario.confirmation.actionTitles)
        XCTAssertEqual(alert.actions.map(\.style), [.cancel, .default])
        XCTAssertEqual(alert.preferredAction?.title, "Allow")
    }

    func testRealModalLifecycleAndTintRestorationForBothImplementations() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let presenter = ComparisonViewController()
        window.rootViewController = presenter
        window.makeKeyAndVisible()
        presenter.view.layoutIfNeeded()
        defer {
            window.isHidden = true
            previousKeyWindow?.makeKey()
        }

        for native in [true, false] {
            let alert = presenter.makeAlert(native: native)
            let originalTintMode = presenter.view.tintAdjustmentMode
            for _ in 0..<2 {
                let appeared = expectation(description: "Presented \(native)")
                presenter.present(alert, animated: true) { appeared.fulfill() }
                wait(for: [appeared], timeout: 8)
                XCTAssertNotNil(alert.presentingViewController)
                XCTAssertTrue(alert.view.window === window)
                if !native { XCTAssertTrue(alert.view.accessibilityViewIsModal) }

                let dismissed = expectation(description: "Dismissed \(native)")
                alert.dismiss(animated: true) { dismissed.fulfill() }
                wait(for: [dismissed], timeout: 8)
                XCTAssertNil(alert.presentingViewController)
                XCTAssertEqual(presenter.view.tintAdjustmentMode, originalTintMode)
            }
        }
    }
}

@MainActor
final class VAAlertReadinessTests: XCTestCase {
    func testNativePlacementMatchesCurrentDisplayPose() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Placement reference targets the iOS 26 alert style.") }
        try withWindow { window, presenter in
            for message in ["Message", AlertScenario.confirmation.message] {
                let native = UIAlertController(title: "Title", message: message, preferredStyle: .alert)
                native.traitOverrides.preferredContentSizeCategory = .large
                native.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                let confirm = UIAlertAction(title: "Continue", style: .default)
                native.addAction(confirm)
                native.preferredAction = confirm
                presentAndWait(native, by: presenter)
                let nativeFrame = native.view.convert(native.view.bounds, to: window)
                dismissAndWait(native)

                let custom = VAAlertController(title: "Title", message: message)
                custom.traitOverrides.preferredContentSizeCategory = .large
                custom.addAction(VAAlertAction(title: "Cancel", style: .cancel))
                let action = VAAlertAction(title: "Continue")
                custom.addAction(action)
                custom.preferredAction = action
                presentAndWait(custom, by: presenter)
                defer { dismissAndWait(custom) }
                let frame = custom.transitionCard.convert(custom.transitionCard.bounds, to: window)
                let region = custom.presentationRegion()
                let metrics = "window=\(window.bounds) safeInsets=\(custom.view.safeAreaInsets) region=\(region) native=\(nativeFrame) package=\(frame)"
                print("Placement reference: \(metrics)")
                let attachment = XCTAttachment(string: metrics)
                attachment.name = "Native and VAAlert placement in current pose"
                attachment.lifetime = .keepAlways
                add(attachment)
                XCTAssertTrue(region.contains(custom.transitionCard.frame))
                XCTAssertEqual(frame.midX, nativeFrame.midX, accuracy: 2)
                XCTAssertEqual(frame.midY, nativeFrame.midY, accuracy: 2)
                XCTAssertEqual(frame.width, nativeFrame.width, accuracy: 1)
                XCTAssertEqual(frame.height, nativeFrame.height, accuracy: 1)
            }
        }
    }

    func testNativeActionOrderingReference() throws {
        try withWindow { _, presenter in
            for titles in [["Continue", "Cancel"], ["Cancel", "Continue"], ["First", "Cancel", "Last"]] {
                for native in [true, false] {
                    let alert: UIViewController
                    if native {
                        let system = UIAlertController(title: "Title", message: "Message", preferredStyle: .alert)
                        system.traitOverrides.preferredContentSizeCategory = .large
                        for title in titles {
                            system.addAction(UIAlertAction(title: title, style: title == "Cancel" ? .cancel : .default))
                        }
                        alert = system
                    } else {
                        let custom = VAAlertController(title: "Title", message: "Message")
                        custom.traitOverrides.preferredContentSizeCategory = .large
                        for title in titles {
                            custom.addAction(VAAlertAction(title: title, style: title == "Cancel" ? .cancel : .default))
                        }
                        alert = custom
                    }
                    presentAndWait(alert, by: presenter)
                    let labels = descendants(alert.view).compactMap { $0 as? UILabel }.filter { titles.contains($0.text ?? "") }
                    let ordered = labels.sorted {
                        let lhs = $0.convert($0.bounds, to: alert.view)
                        let rhs = $1.convert($1.bounds, to: alert.view)
                        return abs(lhs.midY - rhs.midY) < 2 ? lhs.midX < rhs.midX : lhs.midY < rhs.midY
                    }
                    print("Action reference native=\(native) insertion=\(titles) visual=\(ordered.compactMap(\.text)) fonts=\(ordered.map { $0.font.fontName })")
                    let expected = titles.count == 2 ? ["Cancel", "Continue"] : ["First", "Last", "Cancel"]
                    XCTAssertEqual(ordered.compactMap(\.text), expected)
                    dismissAndWait(alert)
                }
            }
        }
    }

    func testNativeDefaultTypographyReference() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("Default typography targets iOS 26 and later.") }
        try withWindow { _, presenter in
            for preferred in [false, true] {
                var reference: [String: UIFont] = [:]
                for native in [true, false] {
                    let alert: UIViewController
                    if native {
                        let system = UIAlertController(title: "Title", message: "Message", preferredStyle: .alert)
                        system.traitOverrides.preferredContentSizeCategory = .large
                        system.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                        let confirm = UIAlertAction(title: "Continue", style: .default)
                        system.addAction(confirm)
                        if preferred { system.preferredAction = confirm }
                        alert = system
                    } else {
                        let custom = VAAlertController(title: "Title", message: "Message")
                        custom.traitOverrides.preferredContentSizeCategory = .large
                        custom.addAction(VAAlertAction(title: "Cancel", style: .cancel))
                        let confirm = VAAlertAction(title: "Continue")
                        custom.addAction(confirm)
                        if preferred { custom.preferredAction = confirm }
                        alert = custom
                    }
                    presentAndWait(alert, by: presenter)
                    for label in descendants(alert.view).compactMap({ $0 as? UILabel }) {
                        guard let text = label.text, ["Title", "Message", "Cancel", "Continue"].contains(text) else { continue }
                        let effectiveFont = label.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont ?? label.font!
                        print("Typography native=\(native) preferred=\(preferred) text=\(text) font=\(effectiveFont.fontName) size=\(effectiveFont.pointSize) lineHeight=\(effectiveFont.lineHeight) leading=\(effectiveFont.leading)")
                        if native { reference[text] = effectiveFont }
                        else {
                            let expected = try XCTUnwrap(reference[text])
                            XCTAssertEqual(effectiveFont.fontName, expected.fontName, text)
                            XCTAssertEqual(effectiveFont.pointSize, expected.pointSize, accuracy: 0.01, text)
                            XCTAssertEqual(effectiveFont.lineHeight, expected.lineHeight, accuracy: 0.01, text)
                            XCTAssertEqual(effectiveFont.leading, expected.leading, accuracy: 0.01, text)
                        }
                    }
                    dismissAndWait(alert)
                }
            }
        }
    }

    private func descendants(_ view: UIView) -> [UIView] {
        view.subviews.flatMap { [$0] + descendants($0) }
    }

    private func pauseForLayout() {
        let settled = expectation(description: "Layout settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { settled.fulfill() }
        wait(for: [settled], timeout: 8)
    }

    private func withWindow(
        windowFactory: @MainActor (UIWindowScene) -> UIWindow = { UIWindow(windowScene: $0) },
        _ body: (UIWindow, UIViewController) throws -> Void
    ) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = windowFactory(scene)
        let presenter = UIViewController()
        presenter.view.backgroundColor = .systemBackground
        window.rootViewController = presenter
        window.makeKeyAndVisible()
        presenter.view.layoutIfNeeded()
        defer { window.isHidden = true; previous?.makeKey() }
        try body(window, presenter)
    }

    func testUIKitBodyUpdatesCardHeightWithoutManualInvalidation() throws {
        try withWindow { window, presenter in
            let body = UILabel()
            body.numberOfLines = 0
            body.text = "Short"
            let alert = VAAlertController(title: "Live status", bodyView: body)
            alert.addAction(VAAlertAction(title: "OK"))
            presenter.present(alert, animated: false)
            pauseForLayout()
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            let before = card.bounds.height
            body.text = String(repeating: "New content now needs more lines. ", count: 16)
            pauseForLayout()
            window.layoutIfNeeded()
            let automatic = card.bounds.height
            alert.view.setNeedsLayout()
            alert.view.layoutIfNeeded()
            print("Readiness UIKit dynamic: before=\(before), automatic=\(automatic), forced=\(card.bounds.height), body=\(body.bounds)")
            XCTAssertGreaterThan(automatic, before + 30, "A live UIKit body should resize its containing alert without callers knowing its private layout")
            alert.dismiss(animated: false)
        }
    }

    func testSwiftUIBodyUpdatesCardHeightWithoutManualInvalidation() throws {
        try withWindow { window, presenter in
            let model = AuditBodyModel()
            let alert = VAAlertController(title: "Live status") { AuditBody(model: model) }
            alert.addAction(VAAlertAction(title: "OK"))
            presenter.present(alert, animated: false)
            pauseForLayout()
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            let before = card.bounds.height
            model.text = String(repeating: "New content now needs more lines. ", count: 16)
            pauseForLayout()
            window.layoutIfNeeded()
            let automatic = card.bounds.height
            alert.view.setNeedsLayout()
            alert.view.layoutIfNeeded()
            print("Readiness SwiftUI dynamic: before=\(before), automatic=\(automatic), forced=\(card.bounds.height)")
            XCTAssertGreaterThan(automatic, before + 30, "A changing SwiftUI body should resize its containing alert")
            alert.dismiss(animated: false)
        }
    }

    func testLongAccessibilityActionsHaveEnoughHeightForAllText() throws {
        let alert = VAAlertController(title: "Title", message: "Message")
        let title = "Continue using the current account and save all changes"
        alert.addAction(VAAlertAction(title: title))
        alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
        alert.loadViewIfNeeded()
        alert.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        alert.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        alert.view.layoutIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        button.layoutIfNeeded()
        let label = try XCTUnwrap(button.titleLabel)
        // UILabel includes leading between lines, while NSString's usesFontLeading
        // also reserves it after the last line. Compare with UIKit's visible label size.
        let reference = UILabel()
        reference.font = label.font
        reference.attributedText = label.attributedText
        reference.numberOfLines = 0
        reference.lineBreakMode = label.lineBreakMode
        let required = reference.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
        print("Readiness long action: button=\(button.bounds), label=\(label.bounds), lines=\(label.numberOfLines), font=\(label.font.pointSize), requiredHeight=\(required)")
        XCTAssertGreaterThanOrEqual(label.bounds.height + 2, required, "Long action labels must remain readable at accessibility sizes")
    }

    func testKeyboardCoveringBottomPaneDoesNotLeaveCardBehindKeyboard() throws {
        try withWindow { _, presenter in
            let alert = AuditBottomPaneAlert(title: "Enter a value", bodyView: UITextField())
            alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            presenter.present(alert, animated: false)
            pauseForLayout()
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            let before = card.frame
            let keyboard = alert.presentationRegion()
            let screenKeyboard = alert.view.convert(keyboard, to: alert.view.window!.screen.coordinateSpace)
            NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: screenKeyboard, UIResponder.keyboardAnimationDurationUserInfoKey: 0.0])
            alert.view.layoutIfNeeded()
            print("Readiness covered bottom pane: region=\(keyboard), before=\(before), after=\(card.frame)")
            XCTAssertFalse(card.frame.intersects(keyboard), "When the keyboard consumes a selected pane, layout must choose a usable fallback")
            alert.dismiss(animated: false)
        }
    }

    func testActionDuringPresentationFinishesDismissalAndHandler() throws {
        try withWindow { _, presenter in
            let alert = VAAlertController(title: "Quick tap", message: "Can tap before animation settles")
            var calls = 0
            alert.addAction(VAAlertAction(title: "Confirm") { _ in calls += 1 })
            let shown = expectation(description: "Presented")
            presenter.present(alert, animated: true) { shown.fulfill() }
            let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
            print("Readiness early tap: beingPresented=\(alert.isBeingPresented)")
            button.sendActions(for: .touchUpInside)
            wait(for: [shown], timeout: 10)
            let settled = expectation(description: "Dismiss settled")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { settled.fulfill() }
            wait(for: [settled], timeout: 8)
            print("Readiness early tap: stillPresented=\(alert.presentingViewController != nil), enabled=\(button.isEnabled), calls=\(calls)")
            XCTAssertNil(alert.presentingViewController)
            XCTAssertEqual(calls, 1)
            alert.dismiss(animated: false)
        }
    }

    func testSubclassCanCustomizeActionAccessibilityTraits() throws {
        let alert = AuditCustomButtonAlert(title: "Playback", message: "Play preview")
        alert.addAction(VAAlertAction(title: "Play"))
        alert.loadViewIfNeeded()
        let button = try XCTUnwrap(descendants(alert.view).compactMap { $0 as? UIButton }.first)
        print("Readiness custom AX: startsMediaSession=\(button.accessibilityTraits.contains(.startsMediaSession))")
        XCTAssertTrue(button.accessibilityTraits.contains(.startsMediaSession), "The documented styling hook should preserve custom accessibility traits")
    }

    func testPreferredActionCannotExecuteAnActionFromAnotherAlert() {
        let alert = VAAlertController(title: "Confirm?", message: "Only Cancel is shown")
        alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
        let otherAlert = VAAlertController(title: "Delete?", message: "Other alert")
        var calls = 0
        let foreign = VAAlertAction(title: "Delete everything", style: .destructive) { _ in calls += 1 }
        foreign.dismissesAlert = false
        otherAlert.addAction(foreign)
        alert.preferredAction = foreign
        alert.loadViewIfNeeded()
        let command = alert.keyCommands!.first { $0.input == "\r" }!
        _ = alert.perform(command.action, with: command)
        print("Readiness foreign preferred action: displayed=\(alert.actions.map(\.title)), unexpectedHandlerCalls=\(calls)")
        XCTAssertEqual(calls, 0, "Keyboard confirmation must not run an action belonging to another alert")
    }

    func testUIViewControllerTitleMatchesRenderedTitleAndCanBeUpdated() throws {
        let alert = VAAlertController(title: "Initial", message: "Body")
        alert.loadViewIfNeeded()
        let initialTitle = alert.title
        alert.title = "Updated"
        let labels = descendants(alert.view).compactMap { $0 as? UILabel }.compactMap(\.text)
        print("Readiness title API: initial=\(String(describing: initialTitle)), rendered=\(labels)")
        XCTAssertEqual(initialTitle, "Initial", "The standard UIViewController.title should reflect the title initializer")
        XCTAssertTrue(labels.contains("Updated"), "Changing the inherited title should update its rendered title")
    }

}

@MainActor
private final class AuditBodyModel: ObservableObject {
    @Published var text = "Short"
}
private struct AuditBody: View {
    @ObservedObject var model: AuditBodyModel
    var body: some View { Text(model.text) }
}
@MainActor
private final class AuditBottomPaneAlert: VAAlertController {
    override func presentationRegion() -> CGRect {
        let bounds = view.bounds.inset(by: view.safeAreaInsets)
        return CGRect(x: bounds.minX, y: bounds.midY, width: bounds.width, height: bounds.height / 2)
    }
}

@MainActor
private final class AuditCustomButtonAlert: VAAlertController {
    override func updateButton(_ button: UIButton, for action: VAAlertAction) {
        super.updateButton(button, for: action)
        button.accessibilityTraits.insert(.startsMediaSession)
    }
}


extension VAAlertReadinessTests {
    func testKeyboardReprojectsAfterWindowGeometryChanges() throws {
        try withWindow { window, presenter in
            let alert = VAAlertController(title: "Resize with keyboard", message: "The card must remain above it.")
            alert.addAction(VAAlertAction(title: "OK"))
            presentAndWait(alert, by: presenter)
            defer { dismissAndWait(alert) }
            let keyboard = CGRect(x: 0, y: alert.view.bounds.maxY - 250, width: alert.view.bounds.width, height: 250)
            let screenFrame = alert.view.convert(keyboard, to: window.screen.coordinateSpace)
            postKeyboardFrame(keyboard, to: alert, in: window)
            // Changing a view's origin exercises the same coordinate conversion as
            // a scene moving/resizing while the keyboard's screen frame is unchanged.
            alert.view.bounds.origin.y = 300
            alert.view.setNeedsLayout()
            alert.view.layoutIfNeeded()
            let projected = alert.view.convert(screenFrame, from: window.screen.coordinateSpace)
            XCTAssertFalse(alert.transitionCard.frame.intersects(projected))
            XCTAssertFalse(alert.transitionCard.isHidden)
        }
    }

    func testNonlocalKeyboardDoesNotMoveTheAlert() throws {
        try withWindow { window, presenter in
            let alert = VAAlertController(title: "Local scene", message: "Ignore another app's keyboard.")
            alert.addAction(VAAlertAction(title: "OK"))
            presentAndWait(alert, by: presenter)
            defer { dismissAndWait(alert) }
            let original = alert.transitionCard.frame
            let frame = alert.view.convert(alert.view.bounds, to: window.screen.coordinateSpace)
            NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
                UIResponder.keyboardFrameEndUserInfoKey: frame,
                UIResponder.keyboardIsLocalUserInfoKey: false,
                UIResponder.keyboardAnimationDurationUserInfoKey: 0.0,
            ])
            alert.view.layoutIfNeeded()
            XCTAssertEqual(alert.transitionCard.frame, original)
            XCTAssertFalse(alert.transitionCard.isHidden)
        }
    }

    func testResponderChainRoutesCommandsAndPreservesCustomInputFocus() throws {
        try withWindow { _, presenter in
            let alert = VAAlertController(title: "Keyboard commands", message: nil)
            var confirmations = 0
            var cancellations = 0
            let confirm = VAAlertAction(title: "Confirm") { _ in confirmations += 1 }
            confirm.dismissesAlert = false
            let cancel = VAAlertAction(title: "Cancel", style: .cancel) { _ in cancellations += 1 }
            cancel.dismissesAlert = false
            alert.addAction(cancel)
            alert.addAction(confirm)
            alert.preferredAction = confirm
            presenter.present(alert, animated: false)
            pauseForLayout()
            XCTAssertTrue(alert.isFirstResponder)
            for command in alert.keyCommands ?? [] {
                let selector = try XCTUnwrap(command.action)
                XCTAssertTrue(UIApplication.shared.sendAction(selector, to: nil, from: command, for: nil))
            }
            XCTAssertEqual(confirmations, 1)
            XCTAssertEqual(cancellations, 1)
            alert.dismiss(animated: false)

            let input = AutoFocusBodyController()
            let custom = VAAlertController(titleContent: .text("Custom input"), bodyContent: .viewController(input))
            custom.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            presenter.present(custom, animated: false)
            pauseForLayout()
            XCTAssertTrue(input.field.isFirstResponder)
            XCTAssertFalse(custom.isFirstResponder)
            custom.dismiss(animated: false)
        }
    }
}

@MainActor
private final class AutoFocusBodyController: UIViewController {
    let field = UITextField()
    override func loadView() { view = field }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        field.becomeFirstResponder()
    }
}


extension VAAlertReadinessTests {
    func testUndersizedKeyboardRegionEndsEditingAndRestoresActions() throws {
        try withWindow(windowFactory: { KeyboardRecoveryWindow(windowScene: $0) }) { window, presenter in
            let window = try XCTUnwrap(window as? KeyboardRecoveryWindow)
            let field = UITextField()
            field.text = "Test"
            let alert = CompactKeyboardAlert(title: "Enter a value", bodyView: field)
            alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            presentAndWait(alert, by: presenter)
            defer {
                window.onEndEditing = nil
                dismissAndWait(alert)
            }
            field.becomeFirstResponder()
            pauseForLayout()
            XCTAssertTrue(field.isFirstResponder)
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            let button = try XCTUnwrap(descendants(card).compactMap { $0 as? UIButton }.first)
            var ancestor = button.superview
            while ancestor != nil && !(ancestor is UIScrollView) { ancestor = ancestor?.superview }
            let viewport = try XCTUnwrap(ancestor as? UIScrollView)
            let recovered = expectation(description: "Keyboard recovery ended editing")
            window.onEndEditing = { force in
                XCTAssertTrue(force)
                // Pair the synthetic occlusion with the keyboard-hide event from ending editing.
                NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil, userInfo: [UIResponder.keyboardAnimationDurationUserInfoKey: 0.0])
                recovered.fulfill()
            }
            let region = alert.presentationRegion()
            let keyboard = CGRect(x: region.minX, y: region.minY + 60, width: region.width, height: alert.view.bounds.height)
            postKeyboardFrame(keyboard, to: alert, in: window)
            XCTAssertTrue(card.isHidden)
            wait(for: [recovered], timeout: 8)
            alert.view.layoutIfNeeded()
            XCTAssertFalse(field.isFirstResponder)
            XCTAssertEqual(field.text, "Test")
            XCTAssertFalse(card.isHidden)
            XCTAssertGreaterThanOrEqual(button.convert(button.bounds, to: viewport).intersection(viewport.bounds).height, 44)
        }
    }

    func testKeyboardRecoveryIsCancelledWhenSpaceBecomesUsable() throws {
        try withWindow(windowFactory: { KeyboardRecoveryWindow(windowScene: $0) }) { window, presenter in
            let window = try XCTUnwrap(window as? KeyboardRecoveryWindow)
            let field = UITextField()
            let alert = CompactKeyboardAlert(title: "Enter a value", bodyView: field)
            alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            presentAndWait(alert, by: presenter)
            defer {
                window.onEndEditing = nil
                dismissAndWait(alert)
            }
            field.becomeFirstResponder()
            pauseForLayout()
            XCTAssertTrue(field.isFirstResponder)
            var recoveries = 0
            window.onEndEditing = { _ in recoveries += 1 }
            let region = alert.presentationRegion()
            postKeyboardFrame(CGRect(x: region.minX, y: region.minY + 60, width: region.width, height: alert.view.bounds.height), to: alert, in: window)
            // A floating keyboard moves away before the queued recovery can run.
            postKeyboardFrame(CGRect(x: region.maxX + 100, y: region.minY, width: 200, height: 200), to: alert, in: window)
            let nextTurn = expectation(description: "Queued recovery checked current geometry")
            DispatchQueue.main.async { nextTurn.fulfill() }
            wait(for: [nextTurn], timeout: 8)
            XCTAssertEqual(recoveries, 0)
            XCTAssertTrue(field.isFirstResponder)
            let card = try XCTUnwrap(descendants(alert.view).first { $0.accessibilityIdentifier == "glassAlert.card" })
            XCTAssertFalse(card.isHidden)
        }
    }

    func testVoiceOverReturnTargetSurvivesNestedModalAndAlertReuse() throws {
        try withWindow { _, presenter in
            let firstTrigger = UIButton(type: .system)
            firstTrigger.frame = CGRect(x: 20, y: 120, width: 200, height: 48)
            presenter.view.addSubview(firstTrigger)
            let secondTrigger = UIButton(type: .system)
            secondTrigger.frame = CGRect(x: 20, y: 180, width: 200, height: 48)
            presenter.view.addSubview(secondTrigger)
            let state = AccessibilityReturnTestState()
            state.focused = firstTrigger
            let alert = VAAlertController(title: "Preview", message: "Open a full-screen preview")
            alert.addAction(VAAlertAction(title: "Cancel", style: .cancel))
            alert.accessibility = VAAlertAccessibility(
                focusedElement: { state.snapshots += 1; return state.focused },
                screenChanged: { target in
                    state.focused = target as AnyObject?
                    state.posts.append(state.focused)
                }
            )
            presentAndWait(alert, by: presenter)
            let preview = UIViewController()
            preview.modalPresentationStyle = .fullScreen
            preview.view.backgroundColor = .systemBackground
            let previewButton = UIButton(type: .system)
            previewButton.frame = CGRect(x: 20, y: 120, width: 200, height: 48)
            preview.view.addSubview(previewButton)
            presentAndWait(preview, by: alert)
            state.focused = previewButton
            dismissAndWait(preview)
            pauseForLayout()
            state.posts.removeAll()
            dismissAndWait(alert)
            XCTAssertTrue((state.posts.last ?? nil) === firstTrigger)
            XCTAssertEqual(state.snapshots, 1)

            state.focused = secondTrigger
            state.posts.removeAll()
            presentAndWait(alert, by: presenter)
            dismissAndWait(alert)
            XCTAssertTrue((state.posts.last ?? nil) === secondTrigger)
            XCTAssertEqual(state.snapshots, 2)
        }
    }

    private func presentAndWait(_ alert: UIViewController, by presenter: UIViewController) {
        let shown = expectation(description: "Presentation complete")
        presenter.present(alert, animated: false) { shown.fulfill() }
        wait(for: [shown], timeout: 8)
        pauseForLayout()
    }

    private func dismissAndWait(_ alert: UIViewController) {
        let gone = expectation(description: "Dismissal complete")
        alert.dismiss(animated: false) { gone.fulfill() }
        wait(for: [gone], timeout: 8)
    }

    private func postKeyboardFrame(_ frame: CGRect, to alert: VAAlertController, in window: UIWindow) {
        let screenFrame = alert.view.convert(frame, to: window.screen.coordinateSpace)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: screenFrame, UIResponder.keyboardAnimationDurationUserInfoKey: 0.0])
        alert.view.layoutIfNeeded()
    }
}

@MainActor
private final class CompactKeyboardAlert: VAAlertController {
    override func presentationRegion() -> CGRect {
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        return CGRect(x: safe.minX, y: safe.minY, width: safe.width, height: 320)
    }
    override func keyboardFallbackRegions() -> [CGRect] { [presentationRegion()] }
}

@MainActor
private final class KeyboardRecoveryWindow: UIWindow {
    var onEndEditing: ((Bool) -> Void)?
    override func endEditing(_ force: Bool) -> Bool {
        let result = super.endEditing(force)
        onEndEditing?(force)
        return result
    }
}

@MainActor
private final class AccessibilityReturnTestState {
    var focused: AnyObject?
    var posts: [AnyObject?] = []
    var snapshots = 0
}
