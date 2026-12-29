import FocusCore
import XCTest

final class RestoreTests: XCTestCase {
    func testRestoreRunningNotExpiredUsesMonotonicDeadlineOnSameBoot() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 100, bootSessionUUID: clock.bootSessionUUID)
        machine.handle(.start, clock: clock)
        clock.advance(by: 25)
        let saved = machine.savedSession()

        var restored = SessionMachine(durationSeconds: 25 * 60, bootSessionUUID: clock.bootSessionUUID)
        restored.restore(saved, clock: clock)
        XCTAssertEqual(restored.phase, .running)
        XCTAssertEqual(restored.remainingSeconds(clock: clock), 75, accuracy: 0.001)
    }

    func testRestoreRunningExpiredIsDiscarded() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 10, bootSessionUUID: clock.bootSessionUUID)
        machine.handle(.start, clock: clock)
        let saved = machine.savedSession()
        clock.advance(by: 11)

        var restored = SessionMachine(durationSeconds: 10, bootSessionUUID: clock.bootSessionUUID)
        restored.restore(saved, clock: clock)
        XCTAssertEqual(restored.phase, .idle)
    }

    func testRestorePausedStaysPaused() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 100, bootSessionUUID: clock.bootSessionUUID)
        machine.handle(.start, clock: clock)
        clock.advance(by: 20)
        machine.handle(.pause, clock: clock)
        let saved = machine.savedSession()
        clock.advance(by: 500)

        var restored = SessionMachine(durationSeconds: 100, bootSessionUUID: clock.bootSessionUUID)
        restored.restore(saved, clock: clock)
        XCTAssertEqual(restored.phase, .paused)
        XCTAssertEqual(restored.remainingSeconds(clock: clock), 80, accuracy: 0.001)
    }

    func testDifferentBootSessionUsesWallClockDeadline() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 100, bootSessionUUID: clock.bootSessionUUID)
        machine.handle(.start, clock: clock)
        let saved = machine.savedSession()

        clock.bootSessionUUID = "boot-b"
        clock.monotonicSeconds = 5
        clock.shiftWallClock(by: 40)

        var restored = SessionMachine(durationSeconds: 100, bootSessionUUID: clock.bootSessionUUID)
        restored.restore(saved, clock: clock)
        XCTAssertEqual(restored.phase, .running)
        XCTAssertEqual(restored.remainingSeconds(clock: clock), 60, accuracy: 0.001)
    }

    func testDifferentBootAndExpiredWallClockDiscardsSession() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 30, bootSessionUUID: clock.bootSessionUUID)
        machine.handle(.start, clock: clock)
        let saved = machine.savedSession()

        clock.bootSessionUUID = "boot-b"
        clock.monotonicSeconds = 1
        clock.shiftWallClock(by: 31)

        var restored = SessionMachine(durationSeconds: 30, bootSessionUUID: clock.bootSessionUUID)
        restored.restore(saved, clock: clock)
        XCTAssertEqual(restored.phase, .idle)
    }

    func testRestoreNilSessionStaysIdle() {
        let clock = FakeClock()
        var machine = SessionMachine(durationSeconds: 30, bootSessionUUID: clock.bootSessionUUID)
        machine.restore(nil, clock: clock)
        XCTAssertEqual(machine.phase, .idle)
    }
}
