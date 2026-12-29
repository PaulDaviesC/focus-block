import AppKit
import FocusCore
import XCTest
@testable import FocusBlock

final class QuitEnforcementTests: XCTestCase {
    private var launched: [NSRunningApplication] = []

    override func tearDown() {
        for app in launched where !app.isTerminated {
            app.forceTerminate()
        }
        launched.removeAll()
        super.tearDown()
    }

    func testQuitOnRequestAppExitsAfterOneQuit() throws {
        let app = try launchQuitTestApp(ignoreQuit: false)
        let blocker = AppBlocker()
        blocker.startEnforcing(blockedBundleIDs: ["com.pauldaviesc.focusblock.quittest"])
        waitUntil(timeout: 5) { app.isTerminated }
        XCTAssertTrue(app.isTerminated)
        blocker.stopEnforcing()
    }

    func testIgnoringQuitAppIsAskedOnceThenHidden() throws {
        let app = try launchQuitTestApp(ignoreQuit: true)
        let blocker = AppBlocker()
        blocker.startEnforcing(blockedBundleIDs: ["com.pauldaviesc.focusblock.quittest"])
        waitUntil(timeout: 2) { !app.isTerminated }
        XCTAssertFalse(app.isTerminated)
        waitUntil(timeout: 5) { app.isHidden }
        XCTAssertTrue(app.isHidden)
        XCTAssertFalse(app.isTerminated)
        blocker.scan()
        XCTAssertFalse(app.isTerminated)
        blocker.stopEnforcing()
    }

    func testProtectedAppsAreNeverTouched() {
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        XCTAssertNotNil(finder)
        let blocker = AppBlocker()
        blocker.startEnforcing(blockedBundleIDs: ["com.apple.finder"])
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertFalse(finder?.isTerminated ?? true)
        blocker.stopEnforcing()
    }

    private func launchQuitTestApp(ignoreQuit: Bool) throws -> NSRunningApplication {
        let appURL = try XCTUnwrap(Self.quitTestAppURL(), "QuitTestApp.app was not found next to the test products")
        XCTAssertTrue(FileManager.default.fileExists(atPath: appURL.path), "QuitTestApp.app missing at \(appURL.path)")

        let config = NSWorkspace.OpenConfiguration()
        config.arguments = ignoreQuit ? ["--ignore-quit"] : []
        config.activates = false
        let launchedApp = expectation(description: "launch quit test app")
        var running: NSRunningApplication?
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, error in
            XCTAssertNil(error)
            running = app
            launchedApp.fulfill()
        }
        wait(for: [launchedApp], timeout: 10)
        let app = try XCTUnwrap(running)
        launched.append(app)
        waitUntil(timeout: 5) { app.isFinishedLaunching }
        return app
    }

    private static func quitTestAppURL() -> URL? {
        var candidates: [URL] = []
        if let products = ProcessInfo.processInfo.environment["BUILT_PRODUCTS_DIR"] {
            candidates.append(URL(fileURLWithPath: products).appendingPathComponent("QuitTestApp.app"))
        }
        var url = Bundle(for: QuitEnforcementTests.self).bundleURL
        for _ in 0..<6 {
            candidates.append(url.appendingPathComponent("QuitTestApp.app"))
            url.deleteLastPathComponent()
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func waitUntil(timeout: TimeInterval, predicate: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if predicate() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }
}
