import FocusCore
import XCTest

final class SessionPersistenceTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "focusblock.integration.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private func makeController(
        clock: FakeClock,
        announcer: SessionAnnouncing = NoOpAnnouncer()
    ) -> (SessionController, NoOpAppBlocker, NoOpWebsiteBlocker, NoOpBlockPageServer) {
        let apps = NoOpAppBlocker()
        let sites = NoOpWebsiteBlocker()
        let server = NoOpBlockPageServer()
        let controller = SessionController(
            clock: clock,
            sessionStore: UserDefaultsSessionStore(defaults: defaults),
            settingsStore: UserDefaultsSettingsStore(defaults: defaults),
            appBlocker: apps,
            websiteBlocker: sites,
            blockPageServer: server,
            announcer: announcer
        )
        return (controller, apps, sites, server)
    }

    func testStartPauseResumeTerminateAndRestore() {
        let clock = FakeClock()
        let first = makeController(clock: clock)
        first.0.handle(.start)
        XCTAssertEqual(first.0.snapshot.phase, .running)
        XCTAssertTrue(first.1.isEnforcing)
        XCTAssertTrue(first.3.isRunning)

        clock.advance(by: 15)
        first.0.handle(.pause)
        XCTAssertEqual(first.0.snapshot.phase, .paused)
        XCTAssertFalse(first.1.isEnforcing)
        XCTAssertFalse(first.3.isRunning)

        first.0.handle(.resume)
        XCTAssertEqual(first.0.snapshot.phase, .running)
        XCTAssertTrue(first.2.isEnforcing)

        let restored = makeController(clock: clock)
        restored.0.restoreIfNeeded()
        XCTAssertEqual(restored.0.snapshot.phase, .running)
        XCTAssertEqual(restored.0.snapshot.remainingSeconds, 25 * 60 - 15, accuracy: 0.5)
        XCTAssertTrue(restored.1.isEnforcing)

        restored.0.handle(.terminate)
        XCTAssertEqual(restored.0.snapshot.phase, .idle)
        XCTAssertFalse(restored.1.isEnforcing)
        XCTAssertFalse(restored.3.isRunning)

        let afterTerminate = makeController(clock: clock)
        afterTerminate.0.restoreIfNeeded()
        XCTAssertEqual(afterTerminate.0.snapshot.phase, .idle)
    }

    func testExpiryPersistsIdle() {
        let clock = FakeClock()
        let settingsStore = UserDefaultsSettingsStore(defaults: defaults)
        var settings = AppSettings(durationMinutes: 1)
        settingsStore.save(settings)
        let first = makeController(clock: clock)
        first.0.reloadSettings()
        first.0.handle(.start)
        clock.advance(by: 60)
        first.0.tick()
        XCTAssertEqual(first.0.snapshot.phase, .idle)

        let restored = makeController(clock: clock)
        restored.0.restoreIfNeeded()
        XCTAssertEqual(restored.0.snapshot.phase, .idle)
        _ = settings
    }

    func testAnnouncementsPersistSettingAndStaySilentOnRestore() {
        let clock = FakeClock()
        let announcer = RecordingAnnouncer()
        let first = makeController(clock: clock, announcer: announcer)
        first.0.handle(.start)
        first.0.handle(.pause)
        XCTAssertEqual(announcer.announcements, [.started, .paused])

        let restoredAnnouncer = RecordingAnnouncer()
        let restored = makeController(clock: clock, announcer: restoredAnnouncer)
        restored.0.restoreIfNeeded()
        XCTAssertEqual(restored.0.snapshot.phase, .paused)
        XCTAssertEqual(restoredAnnouncer.announcements, [])

        restored.0.handle(.resume)
        restored.0.handle(.terminate)
        XCTAssertEqual(restoredAnnouncer.announcements, [.resumed, .stopped])
    }

    func testLegacySavedSettingsSurviveUpgrade() throws {
        let json = """
        {"durationMinutes":40,"blockedApps":[],"blockedWebsites":["news.example"],"notifyWhenSessionEnds":false,"hasCompletedWelcome":true}
        """.data(using: .utf8)!
        defaults.set(json, forKey: UserDefaultsSettingsStore.settingsKey)

        let loaded = UserDefaultsSettingsStore(defaults: defaults).load()
        XCTAssertEqual(loaded.durationMinutes, 40)
        XCTAssertEqual(loaded.blockedWebsites, ["news.example"])
        XCTAssertFalse(loaded.notifyWhenSessionEnds)
        XCTAssertTrue(loaded.hasCompletedWelcome)
        XCTAssertTrue(loaded.announceSessionChanges)

        var updated = loaded
        updated.announceSessionChanges = false
        UserDefaultsSettingsStore(defaults: defaults).save(updated)
        let reloaded = UserDefaultsSettingsStore(defaults: defaults).load()
        XCTAssertEqual(reloaded.durationMinutes, 40)
        XCTAssertEqual(reloaded.blockedWebsites, ["news.example"])
        XCTAssertFalse(reloaded.announceSessionChanges)
    }
}
