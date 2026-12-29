import FocusCore
import XCTest

final class SettingsAndPolicyTests: XCTestCase {
    func testDefaultDurationIs25Minutes() {
        XCTAssertEqual(AppSettings().durationMinutes, 25)
        XCTAssertEqual(AppSettings().durationSeconds, 1500)
    }

    func testDurationRange() {
        var settings = AppSettings()
        XCTAssertThrowsError(try settings.setDurationMinutes(0))
        XCTAssertThrowsError(try settings.setDurationMinutes(241))
        XCTAssertNoThrow(try settings.setDurationMinutes(1))
        XCTAssertNoThrow(try settings.setDurationMinutes(240))
    }

    func testDuplicateAppsRejected() {
        var settings = AppSettings()
        let app = BlockedApp(bundleIdentifier: "com.example.app", displayName: "Example", path: "/Applications/Example.app")
        XCTAssertNoThrow(try settings.addApp(app))
        XCTAssertThrowsError(try settings.addApp(app)) { error in
            XCTAssertEqual(error as? SettingsError, .duplicateApp("com.example.app"))
        }
    }

    func testProtectedAppsRejected() {
        var settings = AppSettings()
        for bundleID in ["com.apple.finder", "com.apple.dock", "com.apple.systempreferences", "com.apple.Spotlight", "com.pauldaviesc.focusblock"] {
            let app = BlockedApp(bundleIdentifier: bundleID, displayName: bundleID, path: "/System/\(bundleID)")
            XCTAssertThrowsError(try settings.addApp(app))
        }
        XCTAssertFalse(ProtectedApps.isProtected("com.apple.Terminal"))
        XCTAssertNoThrow(try settings.addApp(BlockedApp(bundleIdentifier: "com.apple.Terminal", displayName: "Terminal", path: "/System/Applications/Utilities/Terminal.app")))
    }

    func testWebsiteNormalizationAndDuplicates() {
        var settings = AppSettings()
        XCTAssertEqual(try settings.addWebsite("https://www.Facebook.com/login"), "facebook.com")
        XCTAssertThrowsError(try settings.addWebsite("facebook.com"))
        XCTAssertThrowsError(try settings.addWebsite("not a site"))
        XCTAssertEqual(settings.blockedWebsites, ["facebook.com"])
    }

    func testShortcutMappingPerState() {
        XCTAssertEqual(ShortcutMapping.toggleAction(for: .idle), .start)
        XCTAssertEqual(ShortcutMapping.toggleAction(for: .running), .pause)
        XCTAssertEqual(ShortcutMapping.toggleAction(for: .paused), .resume)
        XCTAssertFalse(ShortcutMapping.terminateHasEffect(for: .idle))
        XCTAssertTrue(ShortcutMapping.terminateHasEffect(for: .running))
        XCTAssertTrue(ShortcutMapping.terminateHasEffect(for: .paused))
    }

    func testQuitPolicyAsksOnceThenHidesAfterGrace() {
        var policy = QuitPolicy(gracePeriod: 3)
        let process = RunningProcess(pid: 42, bundleIdentifier: "com.example.app")
        let blocked: Set<String> = ["com.example.app"]

        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: blocked, now: 10), [.requestQuit(pid: 42)])
        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: blocked, now: 11), [])
        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: blocked, now: 13), [.hide(pid: 42)])
        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: blocked, now: 14), [.hide(pid: 42)])
    }

    func testQuitPolicyHidesImmediatelyWhenQuitRefused() {
        var policy = QuitPolicy(gracePeriod: 3)
        let process = RunningProcess(pid: 7, bundleIdentifier: "com.example.app")
        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: ["com.example.app"], now: 0), [.requestQuit(pid: 7)])
        XCTAssertEqual(
            policy.recordQuitResult(pid: 7, accepted: false, stillRunning: true, isHidden: false, now: 0),
            .hide(pid: 7)
        )
    }

    func testQuitPolicyDoesNotAskSameProcessTwice() {
        var policy = QuitPolicy()
        let process = RunningProcess(pid: 9, bundleIdentifier: "com.example.app")
        _ = policy.scan(processes: [process], blockedBundleIDs: ["com.example.app"], now: 0)
        XCTAssertEqual(policy.scan(processes: [process], blockedBundleIDs: ["com.example.app"], now: 1), [])
        XCTAssertNil(policy.recordQuitResult(pid: 9, accepted: true, stillRunning: true, isHidden: false, now: 1))
    }

    func testNewProcessGetsANewQuitRequest() {
        var policy = QuitPolicy()
        let first = RunningProcess(pid: 1, bundleIdentifier: "com.example.app")
        _ = policy.scan(processes: [first], blockedBundleIDs: ["com.example.app"], now: 0)
        let gone = RunningProcess(pid: 1, bundleIdentifier: "com.example.app", isTerminated: true)
        _ = policy.scan(processes: [gone], blockedBundleIDs: ["com.example.app"], now: 1)
        let second = RunningProcess(pid: 2, bundleIdentifier: "com.example.app")
        XCTAssertEqual(
            policy.scan(processes: [second], blockedBundleIDs: ["com.example.app"], now: 2),
            [.requestQuit(pid: 2)]
        )
    }

    func testProtectedProcessesAreNeverActedOn() {
        var policy = QuitPolicy()
        let finder = RunningProcess(pid: 3, bundleIdentifier: "com.apple.finder")
        XCTAssertEqual(policy.scan(processes: [finder], blockedBundleIDs: ["com.apple.finder"], now: 0), [])
    }

    func testActivateHidesWithoutSecondQuit() {
        var policy = QuitPolicy()
        let process = RunningProcess(pid: 5, bundleIdentifier: "com.example.app")
        _ = policy.scan(processes: [process], blockedBundleIDs: ["com.example.app"], now: 0)
        XCTAssertEqual(policy.hideOnActivate(process: process, blockedBundleIDs: ["com.example.app"]), .hide(pid: 5))
    }

    func testCountdownFormatting() {
        XCTAssertEqual(TimeFormatting.countdown(25 * 60), "25:00")
        XCTAssertEqual(TimeFormatting.countdown(73), "1:13")
        XCTAssertEqual(TimeFormatting.countdown(0), "0:00")
    }
}
