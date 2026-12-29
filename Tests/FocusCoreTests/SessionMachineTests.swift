import FocusCore
import XCTest

final class SessionMachineTests: XCTestCase {
    private func machine(duration: TimeInterval = 25 * 60) -> (SessionMachine, FakeClock) {
        let clock = FakeClock()
        let machine = SessionMachine(durationSeconds: duration, bootSessionUUID: clock.bootSessionUUID)
        return (machine, clock)
    }

    func testIdleStartGoesToRunning() {
        var (machine, clock) = machine()
        XCTAssertTrue(machine.handle(.start, clock: clock))
        XCTAssertEqual(machine.phase, .running)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 25 * 60, accuracy: 0.001)
    }

    func testRunningPauseGoesToPausedAndKeepsRemaining() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        clock.advance(by: 90)
        XCTAssertTrue(machine.handle(.pause, clock: clock))
        XCTAssertEqual(machine.phase, .paused)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 25 * 60 - 90, accuracy: 0.001)
        clock.advance(by: 30)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 25 * 60 - 90, accuracy: 0.001)
    }

    func testPausedResumeGoesToRunningWithStoredRemaining() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        clock.advance(by: 60)
        machine.handle(.pause, clock: clock)
        clock.advance(by: 120)
        XCTAssertTrue(machine.handle(.resume, clock: clock))
        XCTAssertEqual(machine.phase, .running)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 24 * 60, accuracy: 0.001)
    }

    func testRunningTerminateGoesToIdle() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        XCTAssertTrue(machine.handle(.terminate, clock: clock))
        XCTAssertEqual(machine.phase, .idle)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 0)
    }

    func testPausedTerminateGoesToIdle() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        machine.handle(.pause, clock: clock)
        XCTAssertTrue(machine.handle(.terminate, clock: clock))
        XCTAssertEqual(machine.phase, .idle)
    }

    func testCountdownReachingZeroExpiresToIdle() {
        var (machine, clock) = machine(duration: 10)
        machine.handle(.start, clock: clock)
        clock.advance(by: 10)
        XCTAssertTrue(machine.handle(.tick, clock: clock))
        XCTAssertEqual(machine.phase, .idle)
    }

    func testExpiryDuringSimulatedSleep() {
        var (machine, clock) = machine(duration: 60)
        machine.handle(.start, clock: clock)
        clock.advanceMonotonic(by: 120)
        XCTAssertTrue(machine.handle(.tick, clock: clock))
        XCTAssertEqual(machine.phase, .idle)
    }

    func testIdlePauseResumeTerminateAreIgnored() {
        var (machine, clock) = machine()
        XCTAssertFalse(machine.handle(.pause, clock: clock))
        XCTAssertFalse(machine.handle(.resume, clock: clock))
        XCTAssertFalse(machine.handle(.terminate, clock: clock))
        XCTAssertEqual(machine.phase, .idle)
    }

    func testRunningStartAndResumeAreIgnored() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        XCTAssertFalse(machine.handle(.start, clock: clock))
        XCTAssertFalse(machine.handle(.resume, clock: clock))
        XCTAssertEqual(machine.phase, .running)
    }

    func testPausedStartAndPauseAreIgnored() {
        var (machine, clock) = machine()
        machine.handle(.start, clock: clock)
        machine.handle(.pause, clock: clock)
        XCTAssertFalse(machine.handle(.start, clock: clock))
        XCTAssertFalse(machine.handle(.pause, clock: clock))
        XCTAssertEqual(machine.phase, .paused)
    }

    func testToggleMapping() {
        var (machine, clock) = machine()
        machine.handle(.toggle, clock: clock)
        XCTAssertEqual(machine.phase, .running)
        machine.handle(.toggle, clock: clock)
        XCTAssertEqual(machine.phase, .paused)
        machine.handle(.toggle, clock: clock)
        XCTAssertEqual(machine.phase, .running)
    }

    func testWallClockMovedForwardDoesNotExpireSession() {
        var (machine, clock) = machine(duration: 120)
        machine.handle(.start, clock: clock)
        clock.shiftWallClock(by: 10_000)
        machine.handle(.tick, clock: clock)
        XCTAssertEqual(machine.phase, .running)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 120, accuracy: 0.001)
    }

    func testWallClockMovedBackwardDoesNotLengthenSession() {
        var (machine, clock) = machine(duration: 120)
        machine.handle(.start, clock: clock)
        clock.advanceMonotonic(by: 30)
        clock.shiftWallClock(by: -10_000)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 90, accuracy: 0.001)
        XCTAssertEqual(machine.phase, .running)
    }

    func testRemainingTimeIsDeadlineBasedNotTickCounted() {
        var (machine, clock) = machine(duration: 100)
        machine.handle(.start, clock: clock)
        clock.advance(by: 40)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 60, accuracy: 0.001)
        clock.advance(by: 40)
        XCTAssertEqual(machine.remainingSeconds(clock: clock), 20, accuracy: 0.001)
    }
}
