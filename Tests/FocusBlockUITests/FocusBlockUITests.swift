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

    func testAnnouncementsToggleDefaultsOnAndPersistsOff() {
        var app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        let toggle = announcementToggle(in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        XCTAssertEqual(toggleValue(toggle), 1)

        toggle.click()
        XCTAssertEqual(toggleValue(toggle), 0)
        app.terminate()

        app = launchApp()
        XCTAssertTrue(app.windows["Focus Block Settings"].waitForExistence(timeout: 5))
        let restored = announcementToggle(in: app)
        XCTAssertTrue(restored.waitForExistence(timeout: 3))
        XCTAssertEqual(toggleValue(restored), 0)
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
        var statusItem = app.statusItems.firstMatch
        if !statusItem.waitForExistence(timeout: 3) {
            throw XCTSkip("Menu bar status items are not reachable on this runner; menu coverage is on the manual checklist.")
        }
        statusItem.click()
        let start = app.menuItems["Start Focus (25 min)"]
        guard start.waitForExistence(timeout: 2) else {
            throw XCTSkip("Menu bar menu could not be driven on this runner; menu coverage is on the manual checklist.")
        }
        start.click()
        statusItem = app.statusItems.firstMatch
        XCTAssertTrue(
            waitForStatusTitle(statusItem, timeout: 3) { title in
                title.range(of: #"^\d+:\d{2}$"#, options: .regularExpression) != nil
            },
            "Status item should show an mm:ss countdown after Start, got \(statusTitle(statusItem))"
        )
        openMenu(app)
        XCTAssertTrue(app.menuItems["Pause"].waitForExistence(timeout: 2))
        app.typeKey(.escape, modifierFlags: [])
        // After the status item title becomes a countdown, XCUITest often cannot
        // activate later MenuBarExtra items. Drive Pause through the Debug-only
        // UI-test command, then assert the status item title.
        postUITestCommand("toggle")
        statusItem = app.statusItems.firstMatch
        XCTAssertTrue(
            waitForStatusTitle(statusItem, timeout: 3) { $0.contains("⏸") },
            "Status item should show the paused marker after Pause, got \(statusTitle(statusItem))"
        )
        openMenu(app)
        XCTAssertTrue(app.menuItems["Resume"].waitForExistence(timeout: 2))
        app.typeKey(.escape, modifierFlags: [])
        postUITestCommand("toggle")
        openMenu(app)
        XCTAssertTrue(app.menuItems["Terminate"].waitForExistence(timeout: 2))
        app.typeKey(.escape, modifierFlags: [])
        postUITestCommand("terminate")
        statusItem = app.statusItems.firstMatch
        XCTAssertTrue(
            waitForStatusTitle(statusItem, timeout: 3) { $0 == "Focus Block" },
            "Status item should return to Focus Block after Terminate, got \(statusTitle(statusItem))"
        )
        openMenu(app)
        XCTAssertTrue(app.menuItems["Start Focus (25 min)"].waitForExistence(timeout: 2))
    }

    private func announcementToggle(in app: XCUIApplication) -> XCUIElement {
        let identified = app.descendants(matching: .any)["chime-toggle"]
        if identified.exists {
            return identified
        }
        return app.checkBoxes["Play a chime when focus mode starts, pauses, resumes, or stops"]
    }

    private func toggleValue(_ toggle: XCUIElement) -> Int {
        if let number = toggle.value as? Int {
            return number
        }
        if let string = toggle.value as? String, let number = Int(string) {
            return number
        }
        return toggle.value as? Bool == true ? 1 : 0
    }

    private func openMenu(_ app: XCUIApplication) {
        app.statusItems.firstMatch.click()
    }

    private func postUITestCommand(_ command: String) {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.pauldaviesc.focusblock.uitest"),
            object: command,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private func statusTitle(_ statusItem: XCUIElement) -> String {
        let candidates = [statusItem.title, statusItem.label, statusItem.value as? String ?? ""]
        return candidates.first { !$0.isEmpty } ?? ""
    }

    private func waitForStatusTitle(_ statusItem: XCUIElement, timeout: TimeInterval, predicate: (String) -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if predicate(statusTitle(statusItem)) {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return predicate(statusTitle(statusItem))
    }
}
