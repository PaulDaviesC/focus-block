import AVFoundation
import FocusCore
import XCTest
@testable import FocusBlock

final class SpeechAnnouncerTests: XCTestCase {
    func testRapidAnnouncementsReplaceCurrentSpeech() {
        let engine = FakeSpeechEngine()
        let chime = FakeChime()
        let announcer = SpeechAnnouncer(engine: engine, chime: chime)

        announcer.announce(.started)
        announcer.announce(.paused)
        announcer.announce(.resumed)

        XCTAssertEqual(engine.spoken, ["Focus mode started", "Focus mode paused", "Focus mode resumed"])
        XCTAssertEqual(chime.playCount, 0)
        XCTAssertTrue(engine.isSpeaking)
    }

    func testUnavailableSpeechFallsBackToChime() {
        let engine = FakeSpeechEngine()
        engine.speakSucceeds = false
        let chime = FakeChime()
        let announcer = SpeechAnnouncer(engine: engine, chime: chime)

        announcer.announce(.stopped)

        XCTAssertEqual(engine.spoken, [])
        XCTAssertEqual(chime.playCount, 1)
    }

    func testStopInterruptsSpeech() {
        let engine = FakeSpeechEngine()
        let announcer = SpeechAnnouncer(engine: engine, chime: FakeChime())
        announcer.announce(.started)
        announcer.stop()
        XCTAssertFalse(engine.isSpeaking)
        XCTAssertGreaterThanOrEqual(engine.stopCount, 1)
    }

    func testLiveSpeechSynthesizerKeepsLatestWhenStopBeforeStartIsIgnored() {
        let playback = ScriptedSpeechPlayback()
        playback.ignoreStopUntilStarted = true
        let synthesizer = LiveSpeechSynthesizer(playback: playback)
        let engine = SystemSpeechEngine(synthesizer: synthesizer)
        let announcer = SpeechAnnouncer(engine: engine, chime: FakeChime())

        announcer.announce(.started)
        XCTAssertEqual(playback.spoken, ["Focus mode started"])
        XCTAssertFalse(playback.isSpeaking)

        announcer.announce(.paused)
        playback.startCurrent()
        XCTAssertEqual(playback.stoppedAfterStart, ["Focus mode started"])

        playback.finishCurrent()
        XCTAssertEqual(playback.spoken, ["Focus mode started", "Focus mode paused"])

        playback.startCurrent()
        playback.finishCurrent()
        XCTAssertEqual(playback.finished, ["Focus mode started", "Focus mode paused"])
        XCTAssertEqual(synthesizer.isSpeaking, false)
    }

    func testLiveSpeechSynthesizerSingleAnnouncementIsNotSwallowed() {
        let playback = ScriptedSpeechPlayback()
        let synthesizer = LiveSpeechSynthesizer(playback: playback)
        let engine = SystemSpeechEngine(synthesizer: synthesizer)
        let announcer = SpeechAnnouncer(engine: engine, chime: FakeChime())

        announcer.announce(.started)
        playback.startCurrent()
        playback.finishCurrent()

        XCTAssertEqual(playback.spoken, ["Focus mode started"])
        XCTAssertEqual(playback.finished, ["Focus mode started"])
        XCTAssertTrue(playback.stoppedAfterStart.isEmpty)
    }

    func testUnavailableSpeechDoesNotBlockSessionChanges() {
        let engine = FakeSpeechEngine()
        engine.speakSucceeds = false
        let announcer = SpeechAnnouncer(engine: engine, chime: FakeChime())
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

        controller.handle(.terminate)
        XCTAssertEqual(controller.snapshot.phase, .idle)
        XCTAssertFalse(apps.isEnforcing)
        XCTAssertFalse(server.isRunning)
    }
}

private final class FakeSpeechEngine: UtteranceSpeaking {
    var isSpeaking = false
    var spoken: [String] = []
    var stopCount = 0
    var speakSucceeds = true

    func stopImmediately() {
        stopCount += 1
        isSpeaking = false
    }

    func speak(_ text: String) -> Bool {
        guard speakSucceeds else { return false }
        spoken.append(text)
        isSpeaking = true
        return true
    }
}

/// Mimics AVSpeechSynthesizer without playing audio. When `ignoreStopUntilStarted`
/// is true, stop() before start leaves the queued utterance in place, matching
/// the real synthesizer on this Mac.
private final class ScriptedSpeechPlayback: SpeechPlayback {
    weak var listener: SpeechPlaybackListener?
    var isSpeaking = false
    var ignoreStopUntilStarted = false
    var spoken: [String] = []
    var finished: [String] = []
    var stoppedAfterStart: [String] = []
    private var current: AVSpeechUtterance?
    private var started = false

    func stopImmediately() {
        guard let current else { return }
        if started || !ignoreStopUntilStarted {
            if started {
                stoppedAfterStart.append(current.speechString)
            }
            finishCurrent()
        }
    }

    func speak(_ utterance: AVSpeechUtterance) {
        current = utterance
        started = false
        spoken.append(utterance.speechString)
        isSpeaking = false
    }

    func startCurrent() {
        guard let current else { return }
        started = true
        isSpeaking = true
        listener?.speechDidStart(current)
    }

    func finishCurrent() {
        guard let current else { return }
        let ended = current
        self.current = nil
        started = false
        isSpeaking = false
        finished.append(ended.speechString)
        listener?.speechDidEnd(ended)
    }
}

private final class FakeChime: ChimePlaying {
    var playCount = 0

    func play() {
        playCount += 1
    }
}
