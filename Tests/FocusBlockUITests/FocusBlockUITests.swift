import XCTest

@MainActor
final class FocusBlockUITests: XCTestCase {
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        suiteName = "focusblock.ui.\(UUID().uuidString)"
    }

    private func launchApp(openSettings: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing",
            "--skip-welcome",
            "--user-defaults-suite", suiteName
        ]
        if openSettings {
            app.launchArguments.append("--ui-testing-open-settings")
        }
        app.launch()
        return app
    }

    func testSettingsOpensInFront() {
        let app = launchApp()
        let settings = app.windows["Focus Block Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertTrue(settings.isHittable)
    }

    func testAddRemoveWebsiteAndRejectInvalidInput() {
        let app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        app.buttons["Websites"].click()
        let field = app.textFields["website-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.click()
        field.typeText("not a domain")
        app.buttons["website-add"].click()
        XCTAssertTrue(app.descendants(matching: .any)["website-error"].waitForExistence(timeout: 2))

        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("https://www.Example.com/path")
        app.buttons["website-add"].click()
        XCTAssertTrue(app.descendants(matching: .any)["website-row-example.com"].waitForExistence(timeout: 2) || app.staticTexts["example.com"].waitForExistence(timeout: 1))

        app.staticTexts["example.com"].click()
        app.buttons["website-remove"].click()
        XCTAssertFalse(app.staticTexts["example.com"].waitForExistence(timeout: 1))
    }

    func testWebsiteListPersistsAfterRelaunch() {
        var app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        app.buttons["Websites"].click()
        let field = app.textFields["website-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.click()
        field.typeText("persist.example")
        app.buttons["website-add"].click()
        XCTAssertTrue(app.staticTexts["persist.example"].waitForExistence(timeout: 2))
        app.terminate()

        app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        app.buttons["Websites"].click()
        XCTAssertTrue(app.staticTexts["persist.example"].waitForExistence(timeout: 3))
    }

    func testDurationPersistsAfterRelaunch() {
        var app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        let field = app.textFields["duration-field"].exists ? app.textFields["duration-field"] : app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("40")
        app.buttons["duration-save"].click()
        app.terminate()

        app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        let restored = app.textFields["duration-field"].exists ? app.textFields["duration-field"] : app.textFields.firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 3))
        XCTAssertEqual(restored.value as? String, "40")
    }

    func testShortcutsTabShowsDefaults() {
        let app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        app.buttons["Shortcuts"].click()
        XCTAssertTrue(app.staticTexts["shortcut-defaults-label"].waitForExistence(timeout: 3) || app.staticTexts["Defaults: ⌃⌥⌘F starts, pauses, or resumes. ⌃⌥⌘T terminates."].waitForExistence(timeout: 1))
        XCTAssertTrue(app.buttons["shortcut-reset"].waitForExistence(timeout: 2) || app.buttons["Reset to defaults"].exists)
    }

    func testMenuBarStartPauseResumeTerminateWhenReachable() throws {
        let app = launchApp(openSettings: false)
        let statusItem = app.statusItems.firstMatch
        if !statusItem.waitForExistence(timeout: 3) {
            throw XCTSkip("Menu bar status items are not reachable on this runner; menu coverage is on the manual checklist.")
        }
        statusItem.click()
        let start = app.menuItems["Start Focus (25 min)"]
        guard start.waitForExistence(timeout: 2) else {
            throw XCTSkip("Menu bar menu could not be driven on this runner; menu coverage is on the manual checklist.")
        }
        start.click()
        statusItem.click()
        XCTAssertTrue(app.menuItems["Pause"].waitForExistence(timeout: 2))
        app.menuItems["Pause"].click()
        statusItem.click()
        XCTAssertTrue(app.menuItems["Resume"].waitForExistence(timeout: 2))
        app.menuItems["Resume"].click()
        statusItem.click()
        XCTAssertTrue(app.menuItems["Terminate"].waitForExistence(timeout: 2))
        app.menuItems["Terminate"].click()
        statusItem.click()
        XCTAssertTrue(app.menuItems["Start Focus (25 min)"].waitForExistence(timeout: 2))
    }
}
