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
        XCTAssertEqual(engine.stopCount, 3)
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
        XCTAssertGreaterThanOrEqual(engine.stopCount, 2)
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

private final class FakeChime: ChimePlaying {
    var playCount = 0

    func play() {
        playCount += 1
    }
}
