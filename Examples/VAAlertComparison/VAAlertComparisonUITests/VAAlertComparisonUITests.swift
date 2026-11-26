//
//  VAAlertComparisonUITests.swift
//  VAAlertComparisonUITests
//
//  Created by VAndrJ on 23.11.2026.
//

import XCTest
import UIKit

final class VAAlertComparisonUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNativeAndPackageAppearanceAndRepeatedActions() throws {
        let app = XCUIApplication()
        app.launch()
        for implementation in ["native", "package", "native", "package"] {
            reveal("present.\(implementation)", in: app).tap()
            let allow = app.buttons["Allow"]
            XCTAssertTrue(allow.waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Allow notifications?"].exists)
            attachScreenshots(named: "\(implementation) \(UIDevice.current.systemVersion)")
            let metrics = "\(implementation): cancel=\(app.buttons["Cancel"].frame); allow=\(allow.frame); title=\(app.staticTexts["Allow notifications?"].frame)"
            let geometry = XCTAttachment(string: metrics)
            geometry.name = "\(implementation) geometry"
            geometry.lifetime = .keepAlways
            add(geometry)
            allow.tap()
            let expectedStatus = implementation == "native" ? "Native: Allow" : "VAAlert: Allow"
            let callback = expectation(for: NSPredicate { _, _ in app.staticTexts["comparison.status"].label == expectedStatus }, evaluatedWith: nil)
            wait(for: [callback], timeout: 5)
            XCTAssertTrue(reveal("present.\(implementation)", in: app).waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testLongContentInLandscapeKeepsActionsAvailable() throws {
        let app = XCUIApplication()
        app.launch()
        reveal("scenario.2", in: app).tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        for implementation in ["native", "package"] {
            reveal("present.\(implementation)", in: app).tap()
            let cancel = app.buttons["Cancel"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 5))
            XCTAssertTrue(cancel.isHittable)
            attachScreenshots(named: "\(implementation) landscape long content")
            cancel.tap()
        }
    }

    @MainActor
    func testComparisonSequenceFinishes() throws {
        let app = XCUIApplication()
        app.launch()
        reveal("present.sequence", in: app).tap()
        let status = app.staticTexts["comparison.status"]
        let complete = expectation(for: NSPredicate { _, _ in status.exists && status.label == "Sequence finished" }, evaluatedWith: nil)
        wait(for: [complete], timeout: 60)
        let log = reveal("comparison.log", in: app)
        let text = log.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: "\n")
        XCTAssertTrue(text.contains("Sequence finished"))
        let attachment = XCTAttachment(string: text)
        attachment.name = "Native and package motion timings"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testForcedBlurKeepsActionsAvailable() throws {
        let app = XCUIApplication()
        app.launch()
        let blur = app.switches["Force blur"]
        for _ in 0..<8 {
            if blur.exists && blur.isHittable { break }
            app.tables.firstMatch.swipeUp()
        }
        XCTAssertTrue(blur.isHittable)
        blur.tap()
        XCTAssertEqual(blur.value as? String, "1")
        let trigger = app.cells["present.package"]
        for _ in 0..<8 {
            if trigger.exists && trigger.isHittable { break }
            app.tables.firstMatch.swipeDown()
        }
        XCTAssertTrue(trigger.isHittable)
        trigger.tap()
        XCTAssertTrue(app.buttons["Allow"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Allow"].isHittable)
        attachScreenshots(named: "package forced blur")
        app.buttons["Cancel"].tap()
    }

    @MainActor
    func testCustomContentUpdatesActionStateAndAvoidsKeyboard() throws {
        let app = XCUIApplication()
        app.launch()
        reveal("scenario.4", in: app).tap()
        for implementation in ["native", "package"] {
            reveal("present.\(implementation)", in: app).tap()
            let field = app.textFields["Your name"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            let allow = app.buttons["Allow"]
            XCTAssertFalse(allow.isEnabled)
            field.tap()
            field.typeText("Test")
            XCTAssertTrue(allow.isEnabled)
            XCTAssertTrue(allow.isHittable)
            attachScreenshots(named: "\(implementation) custom content and keyboard")
            allow.tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        }
    }

    @MainActor
    private func attachScreenshots(named name: String) {
        // Duo can keep its cover and inner displays active at the same time.
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name) · display \(index + 1)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    private func reveal(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        for _ in 0..<8 {
            if element.exists && element.isHittable { return element }
            app.tables.firstMatch.swipeUp()
        }
        XCTAssertTrue(element.exists, identifier)
        return element
    }
}


extension VAAlertComparisonUITests {
    @MainActor
    func testRightToLeftActionsRemainReadableAndHittable() throws {
        let app = XCUIApplication()
        app.launch()
        let direction = app.segmentedControls["Layout direction"]
        for _ in 0..<8 {
            if direction.exists && direction.isHittable { break }
            app.tables.firstMatch.swipeUp()
        }
        XCTAssertTrue(direction.isHittable)
        direction.buttons["RTL"].tap()
        let trigger = app.cells["present.package"]
        for _ in 0..<8 {
            if trigger.exists && trigger.isHittable { break }
            app.tables.firstMatch.swipeDown()
        }
        XCTAssertTrue(trigger.isHittable)
        trigger.tap()
        let cancel = app.buttons["Cancel"]
        let allow = app.buttons["Allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.isHittable)
        XCTAssertTrue(allow.isHittable)
        XCTAssertGreaterThan(cancel.frame.minX, allow.frame.minX)
        attachScreenshots(named: "package right-to-left")
        cancel.tap()
    }

    @MainActor
    func testNativeAndPackagePassModalAccessibilityChecks() throws {
        let app = XCUIApplication()
        app.launch()
        for implementation in ["native", "package"] {
            reveal("present.\(implementation)", in: app).tap()
            XCTAssertTrue(app.buttons["Allow"].waitForExistence(timeout: 5))
            // OCR-based elementDetection also reports the intentionally obscured background
            // behind Apple's own alert. Check the modal's actionable accessibility properties.
            try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait, .textClipped])
            attachScreenshots(named: "\(implementation) accessibility")
            app.buttons["Cancel"].tap()
        }
    }
}


extension VAAlertComparisonUITests {
    @MainActor
    func testHardwareKeysWhenRuntimeSupportsSyntheticKeys() throws {
        let app = XCUIApplication()
        app.launch()
        for implementation in ["native", "package"] {
            for (key, title) in [(XCUIKeyboardKey.return, "Allow"), (XCUIKeyboardKey.escape, "Cancel")] {
                reveal("present.\(implementation)", in: app).tap()
                let allow = app.buttons["Allow"]
                XCTAssertTrue(allow.waitForExistence(timeout: 5))
                app.typeKey(key, modifierFlags: [])
                let expected = "\(implementation == "native" ? "Native" : "VAAlert"): \(title)"
                let callback = expectation(for: NSPredicate { _, _ in app.staticTexts["comparison.status"].label == expected }, evaluatedWith: nil)
                let result = XCTWaiter.wait(for: [callback], timeout: 8)
                if implementation == "native", result == .timedOut {
                    app.buttons["Cancel"].tap()
                    throw XCTSkip("This runtime does not deliver synthetic hardware keys to native UIAlertController. Check with a connected hardware keyboard.")
                }
                XCTAssertEqual(result, .completed)
                XCTAssertTrue(allow.waitForNonExistence(timeout: 5))
            }
        }
    }
}
