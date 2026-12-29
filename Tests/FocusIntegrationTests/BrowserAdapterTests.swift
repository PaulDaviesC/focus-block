import FocusCore
import XCTest
@testable import FocusBlock

final class BrowserAdapterTests: XCTestCase {
    func testScriptsContainRunningGuardAndBrowserWording() {
        let safari = BrowserScripts.readActiveTabs(browser: .safari)
        XCTAssertTrue(BrowserScripts.containsRunningGuard(safari, bundleIdentifier: "com.apple.Safari"))
        XCTAssertTrue(safari.contains("current tab"))
        XCTAssertFalse(safari.contains("active tab"))
        XCTAssertTrue(safari.contains("ASCII character 9"))
        XCTAssertFalse(safari.contains("& tab &"))

        for browser in [SupportedBrowser.chrome, .edge, .brave] {
            let script = BrowserScripts.readActiveTabs(browser: browser)
            XCTAssertTrue(BrowserScripts.containsRunningGuard(script, bundleIdentifier: browser.bundleIdentifier))
            XCTAssertTrue(script.contains("active tab"))
            XCTAssertFalse(script.contains("current tab"))
        }

        let redirect = BrowserScripts.redirectTab(browser: .chrome, windowIndex: 1, to: "http://127.0.0.1:9/blocked")
        XCTAssertTrue(BrowserScripts.containsRunningGuard(redirect, bundleIdentifier: "com.google.Chrome"))
    }

    func testNonRunningBrowsersAreSkipped() {
        let engine = FakeBrowserEngine()
        engine.running = []
        let blocker = WebsiteBlocker(engine: engine)
        blocker.startEnforcing(rules: ["example.com"], blockPageURL: URL(string: "http://127.0.0.1:9/blocked"))
        blocker.waitUntilIdleForTests()
        XCTAssertTrue(engine.scripts.isEmpty)
        blocker.stopEnforcing()
        blocker.waitUntilIdleForTests()
    }

    func testBlockedURLRedirectsAndAllowedURLDoesNot() {
        let engine = FakeBrowserEngine()
        engine.running = ["com.apple.Safari"]
        engine.responses = [
            "1\thttps://www.example.com/path\n",
            "",
            "1\thttps://apple.com\n"
        ]
        let blocker = WebsiteBlocker(engine: engine)
        let page = URL(string: "http://127.0.0.1:4242/blocked")
        blocker.startEnforcing(rules: ["example.com"], blockPageURL: page)
        blocker.waitUntilIdleForTests()
        blocker.pollOnceForTests()
        XCTAssertGreaterThanOrEqual(engine.scripts.count, 2)
        XCTAssertTrue(engine.scripts.contains { $0.contains("http://127.0.0.1:4242/blocked") })

        let readsBefore = engine.scripts.filter { $0.contains("URL of current tab") }.count
        engine.scripts.removeAll()
        engine.responses = ["1\thttps://apple.com\n"]
        blocker.pollOnceForTests()
        XCTAssertEqual(engine.scripts.count, 1)
        XCTAssertGreaterThanOrEqual(readsBefore, 1)
        blocker.stopEnforcing()
        blocker.waitUntilIdleForTests()
    }

    func testBlockPageItselfIsNotRedirected() {
        let engine = FakeBrowserEngine()
        engine.running = ["com.google.Chrome"]
        engine.responses = ["1\thttp://127.0.0.1:4242/blocked\n"]
        let blocker = WebsiteBlocker(engine: engine)
        blocker.startEnforcing(rules: ["example.com"], blockPageURL: URL(string: "http://127.0.0.1:4242/blocked"))
        blocker.waitUntilIdleForTests()
        XCTAssertFalse(engine.scripts.contains { $0.contains("set URL of") })
        blocker.stopEnforcing()
        blocker.waitUntilIdleForTests()
    }

    func testWindowsWithNoTabsProduceNoRedirect() {
        let engine = FakeBrowserEngine()
        engine.running = ["com.apple.Safari"]
        engine.responses = [""]
        let blocker = WebsiteBlocker(engine: engine)
        blocker.startEnforcing(rules: ["example.com"], blockPageURL: URL(string: "http://127.0.0.1:9/blocked"))
        blocker.waitUntilIdleForTests()
        XCTAssertFalse(engine.scripts.isEmpty)
        XCTAssertTrue(engine.scripts.allSatisfy { $0.contains("count of tabs") || $0.contains("is running") })
        XCTAssertFalse(engine.scripts.contains { $0.contains("set URL of") })
        blocker.stopEnforcing()
        blocker.waitUntilIdleForTests()
    }

    func testDeniedBrowserIsSkippedUntilPermissionIsGranted() {
        let engine = FakeBrowserEngine()
        engine.running = ["com.apple.Safari"]
        engine.error = BrowserScriptError.executionFailed(Int(errAEEventNotPermitted))
        let permissions = FakeAutomationStatusChecker()
        permissions.denied = ["com.apple.Safari"]
        let blocker = WebsiteBlocker(engine: engine, permissionChecker: permissions)
        blocker.startEnforcing(rules: ["example.com"], blockPageURL: URL(string: "http://127.0.0.1:9/blocked"))
        blocker.waitUntilIdleForTests()
        XCTAssertEqual(engine.scripts.count, 1)

        engine.scripts.removeAll()
        blocker.pollOnceForTests()
        XCTAssertTrue(engine.scripts.isEmpty, "A still-denied browser should stay skipped")

        permissions.denied = []
        engine.error = nil
        engine.responses = ["1\thttps://example.com\n", ""]
        blocker.pollOnceForTests()
        XCTAssertGreaterThanOrEqual(engine.scripts.count, 1)
        XCTAssertTrue(engine.scripts.contains { $0.contains("URL of current tab") })
        blocker.stopEnforcing()
        blocker.waitUntilIdleForTests()
    }
}
