import AppKit
import FocusCore
import XCTest
@testable import FocusBlock

final class ChimeAnnouncerTests: XCTestCase {
    func testBuiltInSoundsExistForEachCue() {
        for name in ["Glass", "Tink", "Basso"] {
            XCTAssertNotNil(NSSound(named: NSSound.Name(name)), "Missing built-in sound \(name)")
        }
    }

    func testEachEventPlaysItsCue() {
        let player = RecordingChimePlayer()
        let announcer = ChimeAnnouncer(player: player)

        announcer.announce(.started)
        announcer.announce(.paused)
        announcer.announce(.resumed)
        announcer.announce(.stopped)

        XCTAssertEqual(player.played, ["Glass", "Tink", "Glass", "Basso"])
    }

    func testRapidAnnouncementsStopThePreviousCue() {
        let player = RecordingChimePlayer()
        let announcer = ChimeAnnouncer(player: player)

        announcer.announce(.started)
        announcer.announce(.paused)
        announcer.announce(.stopped)

        XCTAssertEqual(player.played, ["Glass", "Tink", "Basso"])
        XCTAssertEqual(player.stopCount, 3)
        XCTAssertEqual(player.current, "Basso")
    }

    func testStopEndsTheCurrentCue() {
        let player = RecordingChimePlayer()
        let announcer = ChimeAnnouncer(player: player)
        announcer.announce(.started)
        announcer.stop()
        XCTAssertNil(player.current)
        XCTAssertGreaterThanOrEqual(player.stopCount, 2)
    }

    func testMissingSoundDoesNotBlockSessionChanges() {
        let player = RecordingChimePlayer()
        player.availableSounds = []
        let announcer = ChimeAnnouncer(player: player)
        let apps = NoOpAppBlocker()
        let sites = NoOpWebsiteBlocker()
        let server = NoOpBlockPageServer()
        let controller = SessionController(
            clock: FakeClock(),
            sessionStore: InMemorySessionStore(),
            settingsStore: InMemorySettingsStore(),
            appBlocker: apps,
            websiteBlocker: sites,
            blockPageServer: server,
            announcer: announcer
        )

        controller.handle(.start)
        XCTAssertEqual(controller.snapshot.phase, .running)
        XCTAssertTrue(apps.isEnforcing)
        XCTAssertTrue(server.isRunning)
        XCTAssertEqual(player.played, [])

        controller.handle(.terminate)
        XCTAssertEqual(controller.snapshot.phase, .idle)
        XCTAssertFalse(apps.isEnforcing)
    }
}

/// Records chime requests without playing audio.
private final class RecordingChimePlayer: ChimePlaying {
    var availableSounds: Set<String> = ["Glass", "Tink", "Basso"]
    private(set) var played: [String] = []
    private(set) var stopCount = 0
    private(set) var current: String?

    func play(named name: String) {
        guard availableSounds.contains(name) else { return }
        played.append(name)
        current = name
    }

    func stop() {
        stopCount += 1
        current = nil
    }
}
