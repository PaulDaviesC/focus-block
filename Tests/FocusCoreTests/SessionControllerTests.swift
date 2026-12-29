import FocusCore
import XCTest

final class SessionControllerTests: XCTestCase {
    private func makeController(
        clock: FakeClock = FakeClock(),
        sessionStore: InMemorySessionStore = InMemorySessionStore(),
        settingsStore: InMemorySettingsStore = InMemorySettingsStore(),
        announcer: SessionAnnouncing = NoOpAnnouncer()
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
            blockPageServer: server,
            announcer: announcer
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

    func testAnnouncesStartPauseResumeTerminateAndExpiry() {
        let announcer = RecordingAnnouncer()
        let settings = InMemorySettingsStore(settings: AppSettings(durationMinutes: 1))
        let (controller, clock, _, _, _, _) = makeController(settingsStore: settings, announcer: announcer)

        controller.handle(.toggle)
        controller.handle(.toggle)
        controller.handle(.toggle)
        controller.handle(.terminate)
        XCTAssertEqual(announcer.announcements, [.started, .paused, .resumed, .stopped])

        controller.handle(.start)
        clock.advance(by: 60)
        controller.tick()
        XCTAssertEqual(announcer.announcements, [.started, .paused, .resumed, .stopped, .started, .stopped])
    }

    func testNoAnnouncementForNoOpActionsOrRestore() {
        let announcer = RecordingAnnouncer()
        let clock = FakeClock()
        let sessionStore = InMemorySessionStore()
        let (controller, _, _, _, _, _) = makeController(
            clock: clock,
            sessionStore: sessionStore,
            announcer: announcer
        )

        controller.handle(.pause)
        controller.handle(.resume)
        controller.handle(.terminate)
        controller.tick()
        XCTAssertEqual(announcer.announcements, [])

        controller.handle(.start)
        XCTAssertEqual(announcer.announcements, [.started])

        let restoredAnnouncer = RecordingAnnouncer()
        let restored = makeController(
            clock: clock,
            sessionStore: sessionStore,
            announcer: restoredAnnouncer
        )
        restored.0.restoreIfNeeded()
        XCTAssertEqual(restored.0.snapshot.phase, .running)
        XCTAssertEqual(restoredAnnouncer.announcements, [])
    }

    func testAnnouncementsCanBeTurnedOff() {
        let announcer = RecordingAnnouncer()
        var settings = AppSettings()
        settings.announceSessionChanges = false
        let store = InMemorySettingsStore(settings: settings)
        let (controller, _, _, _, _, _) = makeController(settingsStore: store, announcer: announcer)

        controller.handle(.start)
        controller.handle(.pause)
        controller.handle(.resume)
        controller.handle(.terminate)
        XCTAssertEqual(announcer.announcements, [])
        XCTAssertEqual(controller.snapshot.phase, .idle)
    }

    func testTurningAnnouncementsOffStopsCurrentSpeech() {
        let announcer = RecordingAnnouncer()
        let (controller, _, _, _, _, _) = makeController(announcer: announcer)
        controller.handle(.start)
        var settings = controller.settings
        settings.announceSessionChanges = false
        controller.updateSettings(settings)
        XCTAssertEqual(announcer.stopCount, 1)
        controller.handle(.pause)
        XCTAssertEqual(announcer.announcements, [.started])
    }

    func testUnavailableAnnouncerDoesNotBlockSessionChanges() {
        let (controller, _, apps, _, server, _) = makeController(announcer: FailingAnnouncer())
        controller.handle(.start)
        XCTAssertEqual(controller.snapshot.phase, .running)
        XCTAssertTrue(apps.isEnforcing)
        XCTAssertTrue(server.isRunning)
        controller.handle(.terminate)
        XCTAssertEqual(controller.snapshot.phase, .idle)
        XCTAssertFalse(apps.isEnforcing)
    }
}

/// Simulates speech being unavailable. The session must still change state.
private final class FailingAnnouncer: SessionAnnouncing {
    func announce(_ announcement: SessionAnnouncement) {}
    func stop() {}
}
