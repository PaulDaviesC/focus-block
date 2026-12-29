import FocusCore
import XCTest

final class SessionControllerTests: XCTestCase {
    private func makeController(
        clock: FakeClock = FakeClock(),
        sessionStore: InMemorySessionStore = InMemorySessionStore(),
        settingsStore: InMemorySettingsStore = InMemorySettingsStore()
    ) -> (SessionController, FakeClock, NoOpAppBlocker, NoOpWebsiteBlocker, NoOpBlockPageServer, InMemorySessionStore) {
        let apps = NoOpAppBlocker()
        let sites = NoOpWebsiteBlocker()
        let server = NoOpBlockPageServer()
        let controller = SessionController(
            clock: clock,
            sessionStore: sessionStore,
            settingsStore: settingsStore,
            appBlocker: apps,
            websiteBlocker: sites,
            blockPageServer: server
        )
        return (controller, clock, apps, sites, server, sessionStore)
    }

    func testStartTurnsEnforcementOn() {
        let (controller, _, apps, sites, server, _) = makeController()
        controller.handle(.start)
        XCTAssertEqual(controller.snapshot.phase, .running)
        XCTAssertTrue(apps.isEnforcing)
        XCTAssertTrue(sites.isEnforcing)
        XCTAssertTrue(server.isRunning)
    }

    func testPauseLiftsEnforcementAndResumeRestoresIt() {
        let (controller, clock, apps, sites, server, _) = makeController()
        controller.handle(.start)
        clock.advance(by: 10)
        controller.handle(.pause)
        XCTAssertEqual(controller.snapshot.phase, .paused)
        XCTAssertFalse(apps.isEnforcing)
        XCTAssertFalse(sites.isEnforcing)
        XCTAssertFalse(server.isRunning)

        controller.handle(.resume)
        XCTAssertEqual(controller.snapshot.phase, .running)
        XCTAssertTrue(apps.isEnforcing)
        XCTAssertTrue(server.isRunning)
    }

    func testTerminateClearsSession() {
        let (controller, _, apps, _, server, store) = makeController()
        controller.handle(.start)
        controller.handle(.terminate)
        XCTAssertEqual(controller.snapshot.phase, .idle)
        XCTAssertFalse(apps.isEnforcing)
        XCTAssertFalse(server.isRunning)
        XCTAssertNil(store.session)
    }

    func testExpiryLiftsEnforcement() {
        let settings = InMemorySettingsStore(settings: AppSettings(durationMinutes: 1))
        let (controller, clock, apps, _, server, _) = makeController(settingsStore: settings)
        controller.handle(.start)
        clock.advance(by: 60)
        controller.tick()
        XCTAssertEqual(controller.snapshot.phase, .idle)
        XCTAssertFalse(apps.isEnforcing)
        XCTAssertFalse(server.isRunning)
    }

    func testRestoreAfterRelaunch() {
        let clock = FakeClock()
        let sessionStore = InMemorySessionStore()
        let settingsStore = InMemorySettingsStore()
        let first = makeController(clock: clock, sessionStore: sessionStore, settingsStore: settingsStore)
        first.0.handle(.start)
        clock.advance(by: 30)

        let second = makeController(clock: clock, sessionStore: sessionStore, settingsStore: settingsStore)
        second.0.restoreIfNeeded()
        XCTAssertEqual(second.0.snapshot.phase, .running)
        XCTAssertEqual(second.0.snapshot.remainingSeconds, 25 * 60 - 30, accuracy: 0.001)
        XCTAssertTrue(second.2.isEnforcing)
    }

    func testListChangesDuringSessionApplyImmediately() {
        let (controller, _, apps, sites, _, _) = makeController()
        controller.handle(.start)
        var settings = controller.settings
        try! settings.addApp(BlockedApp(bundleIdentifier: "com.example.app", displayName: "Example", path: "/tmp/Example.app"))
        try! settings.addWebsite("example.com")
        controller.updateSettings(settings)
        XCTAssertEqual(apps.blockedBundleIDs, ["com.example.app"])
        XCTAssertEqual(sites.rules, ["example.com"])
    }
}
