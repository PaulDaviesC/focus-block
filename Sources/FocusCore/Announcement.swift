import Foundation

/// Spoken phrases for real session changes. Restore and no-op events produce none.
public enum SessionAnnouncement: String, Equatable, Sendable {
    case started
    case paused
    case resumed
    case stopped

    public var spokenText: String {
        switch self {
        case .started:
            return "Focus mode started"
        case .paused:
            return "Focus mode paused"
        case .resumed:
            return "Focus mode resumed"
        case .stopped:
            return "Focus mode stopped"
        }
    }

    /// Returns the announcement for a phase change, or `nil` when the phase did not change.
    public static func forTransition(from previous: SessionPhase, to next: SessionPhase) -> SessionAnnouncement? {
        switch (previous, next) {
        case (.idle, .running):
            return .started
        case (.running, .paused):
            return .paused
        case (.paused, .running):
            return .resumed
        case (.running, .idle), (.paused, .idle):
            return .stopped
        default:
            return nil
        }
    }
}

public protocol SessionAnnouncing: AnyObject {
    func announce(_ announcement: SessionAnnouncement)
    func stop()
}

public final class NoOpAnnouncer: SessionAnnouncing, @unchecked Sendable {
    public init() {}

    public func announce(_ announcement: SessionAnnouncement) {}

    public func stop() {}
}

/// Records announcements for tests. Does not speak.
public final class RecordingAnnouncer: SessionAnnouncing, @unchecked Sendable {
    public private(set) var announcements: [SessionAnnouncement] = []
    public private(set) var stopCount = 0

    public init() {}

    public func announce(_ announcement: SessionAnnouncement) {
        announcements.append(announcement)
    }

    public func stop() {
        stopCount += 1
    }
}
