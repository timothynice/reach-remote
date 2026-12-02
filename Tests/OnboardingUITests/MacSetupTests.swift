import XCTest

/// Exercises the real first-run guide without connecting to or controlling any Mac.
final class MacSetupTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testCompleteGuideAndReopenFromHelp() throws {
        let setup = app.buttons["mac-setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 15))
        setup.tap()
        let title = app.staticTexts["mac-setup-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Get Reach for Mac")
        reveal(app.buttons["mac-download-share"])
        XCTAssertTrue(app.buttons["mac-download-share"].isHittable)
        XCTAssertTrue(app.links["mac-download-page"].exists || app.buttons["mac-download-page"].exists)
        attach("01-download")

        app.buttons["mac-setup-next"].tap()
        XCTAssertEqual(title.label, "Install on your Mac")
        revealText(containing: "Reach lives in the menu bar")
        attach("02-install")
        app.buttons["mac-setup-next"].tap()
        XCTAssertEqual(title.label, "Allow desktop access")
        revealText(containing: "turn on Allow connections")
        attach("03-permissions")

        app.buttons["mac-setup-back"].tap()
        XCTAssertEqual(title.label, "Install on your Mac")
        XCTAssertTrue(title.isHittable, "Going back should reset the scroll position")
        app.buttons["mac-setup-next"].tap()
        app.buttons["mac-setup-next"].tap()
        XCTAssertEqual(title.label, "Find your Mac")
        reveal(app.buttons["mac-open-settings"])
        XCTAssertTrue(app.buttons["mac-open-settings"].isHittable)
        attach("04-discovery")
        app.buttons["mac-setup-next"].tap()
        XCTAssertEqual(title.label, "Pair securely")
        revealText(containing: "Compare both codes")
        revealText(containing: "Approve on both devices")
        revealText(containing: "hosted remote-access service")
        attach("05-pairing")
        app.buttons["mac-setup-next"].tap()
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        XCTAssertFalse(title.exists)

        app.buttons["Device options"].tap()
        app.buttons["Connection help"].tap()
        app.buttons["Get, install, and pair the Mac companion"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Get Reach for Mac")
        app.buttons["mac-setup-close"].tap()
        XCTAssertTrue(app.navigationBars["Connection help"].waitForExistence(timeout: 5))
    }

    func testForgetEmptyMacListAndContinueSetup() {
        // These task-owned simulators have never paired with a Mac. Exercise both
        // confirmation actions and idempotent Keychain removal through the actual UI.
        XCTAssertTrue(app.buttons["mac-setup"].waitForExistence(timeout: 15))
        app.buttons["Device options"].tap()
        app.buttons["Forget trusted Macs"].tap()
        XCTAssertTrue(app.staticTexts["Forget trusted Macs?"].waitForExistence(timeout: 5))
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else {
            // Popover presentations omit the cancel row; tapping outside cancels.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)).tap()
        }
        app.buttons["Device options"].tap()
        app.buttons["Forget trusted Macs"].tap()
        app.buttons["Forget trusted Macs"].tap()
        app.buttons["mac-setup"].tap()
        XCTAssertTrue(app.staticTexts["mac-setup-title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["mac-setup-title"].label, "Get Reach for Mac")
    }

    private func revealText(containing fragment: String, file: StaticString = #filePath, line: UInt = #line) {
        let text = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
        reveal(text)
        XCTAssertTrue(text.isHittable, "Guide text is unreachable: \(fragment)", file: file, line: line)
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<16 {
            if element.exists && element.isHittable { return }
            app.scrollViews.firstMatch.swipeUp()
        }
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
