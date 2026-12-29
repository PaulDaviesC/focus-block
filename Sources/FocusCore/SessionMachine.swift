import Foundation

/// Pure session state machine. Remaining time is always derived from a deadline
/// or a stored pause remainder, never by decrementing a counter.
public struct SessionMachine: Equatable, Sendable {
    public private(set) var phase: SessionPhase
    public private(set) var durationSeconds: TimeInterval
    public private(set) var monotonicDeadline: TimeInterval?
    public private(set) var remainingWhenPaused: TimeInterval?
    public private(set) var wallClockDeadline: Date?
    public private(set) var bootSessionUUID: String

    public init(
        durationSeconds: TimeInterval,
        bootSessionUUID: String,
        phase: SessionPhase = .idle,
        monotonicDeadline: TimeInterval? = nil,
        remainingWhenPaused: TimeInterval? = nil,
        wallClockDeadline: Date? = nil
    ) {
        self.durationSeconds = durationSeconds
        self.bootSessionUUID = bootSessionUUID
        self.phase = phase
        self.monotonicDeadline = monotonicDeadline
        self.remainingWhenPaused = remainingWhenPaused
        self.wallClockDeadline = wallClockDeadline
    }

    public func remainingSeconds(clock: Clock) -> TimeInterval {
        switch phase {
        case .idle:
            return 0
        case .running:
            guard let deadline = monotonicDeadline else { return 0 }
            return max(0, deadline - clock.monotonicSeconds)
        case .paused:
            return max(0, remainingWhenPaused ?? 0)
        }
    }

    public func snapshot(clock: Clock) -> SessionSnapshot {
        SessionSnapshot(
            phase: phase,
            remainingSeconds: remainingSeconds(clock: clock),
            durationSeconds: durationSeconds
        )
    }

    public func savedSession() -> SavedSession? {
        guard phase != .idle else { return nil }
        return SavedSession(
            phase: phase,
            monotonicDeadline: monotonicDeadline,
            remainingSeconds: remainingWhenPaused,
            wallClockDeadline: wallClockDeadline,
            bootSessionUUID: bootSessionUUID,
            durationSeconds: durationSeconds
        )
    }

    @discardableResult
    public mutating func handle(_ event: SessionEvent, clock: Clock, durationSeconds: TimeInterval? = nil) -> Bool {
        if let durationSeconds {
            self.durationSeconds = durationSeconds
        }

        switch event {
        case .toggle:
            switch ShortcutMapping.toggleAction(for: phase) {
            case .start:
                return handle(.start, clock: clock)
            case .pause:
                return handle(.pause, clock: clock)
            case .resume:
                return handle(.resume, clock: clock)
            }
        case .start:
            guard phase == .idle else { return false }
            beginRunning(remaining: self.durationSeconds, clock: clock)
            return true
        case .pause:
            guard phase == .running else { return false }
            expireIfNeeded(clock: clock)
            guard phase == .running else { return false }
            remainingWhenPaused = remainingSeconds(clock: clock)
            monotonicDeadline = nil
            wallClockDeadline = nil
            phase = .paused
            return true
        case .resume:
            guard phase == .paused else { return false }
            let remaining = remainingWhenPaused ?? 0
            if remaining <= 0 {
                clear()
                return true
            }
            beginRunning(remaining: remaining, clock: clock)
            return true
        case .terminate:
            guard phase != .idle else { return false }
            clear()
            return true
        case .tick:
            let before = phase
            expireIfNeeded(clock: clock)
            return phase != before
        }
    }

    public mutating func restore(_ saved: SavedSession?, clock: Clock) {
        guard let saved, saved.phase != .idle else {
            clear()
            bootSessionUUID = clock.bootSessionUUID
            return
        }

        durationSeconds = saved.durationSeconds
        bootSessionUUID = clock.bootSessionUUID

        switch saved.phase {
        case .idle:
            clear()
        case .paused:
            let remaining = saved.remainingSeconds ?? 0
            if remaining <= 0 {
                clear()
            } else {
                phase = .paused
                remainingWhenPaused = remaining
                monotonicDeadline = nil
                wallClockDeadline = nil
            }
        case .running:
            let remaining = restoredRemaining(saved, clock: clock)
            if remaining <= 0 {
                clear()
            } else {
                beginRunning(remaining: remaining, clock: clock)
            }
        }
    }

    private func restoredRemaining(_ saved: SavedSession, clock: Clock) -> TimeInterval {
        if saved.bootSessionUUID == clock.bootSessionUUID, let deadline = saved.monotonicDeadline {
            return deadline - clock.monotonicSeconds
        }
        if let wall = saved.wallClockDeadline {
            return wall.timeIntervalSince(clock.wallNow)
        }
        return 0
    }

    private mutating func beginRunning(remaining: TimeInterval, clock: Clock) {
        phase = .running
        remainingWhenPaused = nil
        monotonicDeadline = clock.monotonicSeconds + remaining
        wallClockDeadline = clock.wallNow.addingTimeInterval(remaining)
        bootSessionUUID = clock.bootSessionUUID
    }

    private mutating func expireIfNeeded(clock: Clock) {
        guard phase == .running else { return }
        if remainingSeconds(clock: clock) <= 0 {
            clear()
        }
    }

    private mutating func clear() {
        phase = .idle
        monotonicDeadline = nil
        remainingWhenPaused = nil
        wallClockDeadline = nil
    }
}
