import AppKit
import FocusCore
import XCTest
@testable import FocusBlock

final class ChimeAnnouncerTests: XCTestCase {
    func testBuiltInSoundsExistForEachCue() {
        for name in ["Glass", "Tink", "Bottle"] {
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

        XCTAssertEqual(player.played, ["Glass", "Tink", "Glass", "Bottle"])
    }

    func testRapidAnnouncementsStopThePreviousCue() {
        let player = RecordingChimePlayer()
        let announcer = ChimeAnnouncer(player: player)

        announcer.announce(.started)
        announcer.announce(.paused)
        announcer.announce(.stopped)

        XCTAssertEqual(player.played, ["Glass", "Tink", "Bottle"])
        XCTAssertEqual(player.stopCount, 3)
        XCTAssertEqual(player.current, "Bottle")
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

    func testSystemChimePlayerLoadsAndReplaysSharedSoundSilently() {
        let names = ["Glass", "Tink", "Bottle"]
        var originalVolumes: [String: Float] = [:]
        for name in names {
            let sound = NSSound(named: NSSound.Name(name))
            XCTAssertNotNil(sound, "Missing built-in sound \(name)")
            originalVolumes[name] = sound?.volume ?? 1
            sound?.volume = 0
        }
        defer {
            for name in names {
                let sound = NSSound(named: NSSound.Name(name))
                sound?.stop()
                sound?.volume = originalVolumes[name] ?? 1
            }
        }

        let player = SystemChimePlayer()
        player.play(named: "Glass")
        let first = NSSound(named: NSSound.Name("Glass"))
        XCTAssertNotNil(first)
        player.stop()
        XCTAssertFalse(first?.isPlaying ?? true)

        player.play(named: "Glass")
        let second = NSSound(named: NSSound.Name("Glass"))
        XCTAssertTrue(first === second, "NSSound(named:) returns a shared instance")
        player.stop()
        XCTAssertFalse(second?.isPlaying ?? true)
    }
}

/// Records chime requests without playing audio.
private final class RecordingChimePlayer: ChimePlaying {
    var availableSounds: Set<String> = ["Glass", "Tink", "Bottle"]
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
