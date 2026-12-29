import FocusCore
import XCTest

final class AnnouncementTests: XCTestCase {
    func testSpokenPhrases() {
        XCTAssertEqual(SessionAnnouncement.started.spokenText, "Focus mode started")
        XCTAssertEqual(SessionAnnouncement.paused.spokenText, "Focus mode paused")
        XCTAssertEqual(SessionAnnouncement.resumed.spokenText, "Focus mode resumed")
        XCTAssertEqual(SessionAnnouncement.stopped.spokenText, "Focus mode stopped")
    }

    func testAnnouncementsForRealTransitions() {
        XCTAssertEqual(SessionAnnouncement.forTransition(from: .idle, to: .running), .started)
        XCTAssertEqual(SessionAnnouncement.forTransition(from: .running, to: .paused), .paused)
        XCTAssertEqual(SessionAnnouncement.forTransition(from: .paused, to: .running), .resumed)
        XCTAssertEqual(SessionAnnouncement.forTransition(from: .running, to: .idle), .stopped)
        XCTAssertEqual(SessionAnnouncement.forTransition(from: .paused, to: .idle), .stopped)
    }

    func testNoAnnouncementWhenPhaseDoesNotChange() {
        XCTAssertNil(SessionAnnouncement.forTransition(from: .idle, to: .idle))
        XCTAssertNil(SessionAnnouncement.forTransition(from: .running, to: .running))
        XCTAssertNil(SessionAnnouncement.forTransition(from: .paused, to: .paused))
        XCTAssertNil(SessionAnnouncement.forTransition(from: .idle, to: .paused))
    }

    func testLegacySettingsJSONKeepsSavedValuesAndTurnsAnnouncementsOn() throws {
        let json = """
        {
          "durationMinutes": 40,
          "blockedApps": [
            {"bundleIdentifier": "com.example.app", "displayName": "Example", "path": "/Applications/Example.app"}
          ],
          "blockedWebsites": ["facebook.com"],
          "notifyWhenSessionEnds": false,
          "hasCompletedWelcome": true
        }
        """.data(using: .utf8)!

        let settings = try JSONDecoder().decode(AppSettings.self, from: json)
        XCTAssertEqual(settings.durationMinutes, 40)
        XCTAssertEqual(settings.blockedApps.map(\.bundleIdentifier), ["com.example.app"])
        XCTAssertEqual(settings.blockedWebsites, ["facebook.com"])
        XCTAssertFalse(settings.notifyWhenSessionEnds)
        XCTAssertTrue(settings.hasCompletedWelcome)
        XCTAssertTrue(settings.announceSessionChanges)
    }

    func testAnnounceSessionChangesRoundTrip() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.announceSessionChanges)
        settings.announceSessionChanges = false
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertFalse(decoded.announceSessionChanges)
    }

    func testUserDefaultsStoreLoadsLegacySettingsWithoutResetting() throws {
        let suite = "focusblock.announce.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let json = """
        {"durationMinutes":15,"blockedApps":[],"blockedWebsites":["example.com"],"notifyWhenSessionEnds":true,"hasCompletedWelcome":true}
        """.data(using: .utf8)!
        defaults.set(json, forKey: UserDefaultsSettingsStore.settingsKey)

        let loaded = UserDefaultsSettingsStore(defaults: defaults).load()
        XCTAssertEqual(loaded.durationMinutes, 15)
        XCTAssertEqual(loaded.blockedWebsites, ["example.com"])
        XCTAssertTrue(loaded.hasCompletedWelcome)
        XCTAssertTrue(loaded.announceSessionChanges)
    }
}
