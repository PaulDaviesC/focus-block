import Foundation

public enum SessionPhase: String, Codable, Equatable, Sendable {
    case idle
    case running
    case paused
}

public enum SessionEvent: Equatable, Sendable {
    case start
    case pause
    case resume
    case toggle
    case terminate
    case tick
}

public enum ToggleAction: Equatable, Sendable {
    case start
    case pause
    case resume
}

public enum ShortcutMapping {
    /// ⌃⌥⌘F starts, pauses, or resumes depending on the current state.
    public static func toggleAction(for phase: SessionPhase) -> ToggleAction {
        switch phase {
        case .idle:
            return .start
        case .running:
            return .pause
        case .paused:
            return .resume
        }
    }

    /// ⌃⌥⌘T terminates a running or paused session and is ignored when idle.
    public static func terminateHasEffect(for phase: SessionPhase) -> Bool {
        phase != .idle
    }
}

public struct SavedSession: Codable, Equatable, Sendable {
    public var phase: SessionPhase
    public var monotonicDeadline: TimeInterval?
    public var remainingSeconds: TimeInterval?
    public var wallClockDeadline: Date?
    public var bootSessionUUID: String
    public var durationSeconds: TimeInterval

    public init(
        phase: SessionPhase,
        monotonicDeadline: TimeInterval? = nil,
        remainingSeconds: TimeInterval? = nil,
        wallClockDeadline: Date? = nil,
        bootSessionUUID: String,
        durationSeconds: TimeInterval
    ) {
        self.phase = phase
        self.monotonicDeadline = monotonicDeadline
        self.remainingSeconds = remainingSeconds
        self.wallClockDeadline = wallClockDeadline
        self.bootSessionUUID = bootSessionUUID
        self.durationSeconds = durationSeconds
    }
}

public struct SessionSnapshot: Equatable, Sendable {
    public var phase: SessionPhase
    public var remainingSeconds: TimeInterval
    public var durationSeconds: TimeInterval

    public init(phase: SessionPhase, remainingSeconds: TimeInterval, durationSeconds: TimeInterval) {
        self.phase = phase
        self.remainingSeconds = remainingSeconds
        self.durationSeconds = durationSeconds
    }

    public var isEnforcing: Bool {
        phase == .running
    }

    public var menuBarTitle: String {
        switch phase {
        case .idle:
            return "Focus Block"
        case .running:
            return TimeFormatting.countdown(remainingSeconds)
        case .paused:
            return "⏸ \(TimeFormatting.countdown(remainingSeconds))"
        }
    }

    public var statusLine: String {
        switch phase {
        case .idle:
            return "Focus Block is idle"
        case .running:
            return "Focus · \(TimeFormatting.countdown(remainingSeconds)) remaining"
        case .paused:
            return "Paused · \(TimeFormatting.countdown(remainingSeconds)) remaining"
        }
    }
}

public enum TimeFormatting {
    public static func countdown(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let minutes = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}
