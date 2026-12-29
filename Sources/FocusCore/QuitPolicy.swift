import Foundation

public struct RunningProcess: Equatable, Sendable {
    public var pid: Int32
    public var bundleIdentifier: String
    public var isTerminated: Bool
    public var isHidden: Bool

    public init(pid: Int32, bundleIdentifier: String, isTerminated: Bool = false, isHidden: Bool = false) {
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.isTerminated = isTerminated
        self.isHidden = isHidden
    }
}

public enum QuitAction: Equatable, Sendable {
    case requestQuit(pid: Int32)
    case hide(pid: Int32)
}

/// One quit request per process ID. Hide immediately if quit is refused;
/// otherwise hide after the grace period if the process is still running.
public struct QuitPolicy: Equatable, Sendable {
    public var gracePeriod: TimeInterval
    public private(set) var askedPIDs: Set<Int32>
    public private(set) var hideDeadlines: [Int32: TimeInterval]

    public init(gracePeriod: TimeInterval = 3) {
        self.gracePeriod = gracePeriod
        self.askedPIDs = []
        self.hideDeadlines = [:]
    }

    public mutating func reset() {
        askedPIDs.removeAll()
        hideDeadlines.removeAll()
    }

    /// Decide quit requests for newly seen processes and hides whose grace period elapsed.
    public mutating func scan(
        processes: [RunningProcess],
        blockedBundleIDs: Set<String>,
        now: TimeInterval
    ) -> [QuitAction] {
        var actions: [QuitAction] = []
        let live = processes.filter { !$0.isTerminated }

        for process in live {
            guard blockedBundleIDs.contains(process.bundleIdentifier) else { continue }
            guard !ProtectedApps.isProtected(process.bundleIdentifier) else { continue }

            if !askedPIDs.contains(process.pid) {
                askedPIDs.insert(process.pid)
                hideDeadlines[process.pid] = now + gracePeriod
                actions.append(.requestQuit(pid: process.pid))
                continue
            }

            if let deadline = hideDeadlines[process.pid], now >= deadline, !process.isHidden {
                actions.append(.hide(pid: process.pid))
            }
        }

        prune(live: live)
        return actions
    }

    /// After `terminate()` returns, hide immediately when the request was refused
    /// and the process is still running.
    public mutating func recordQuitResult(
        pid: Int32,
        accepted: Bool,
        stillRunning: Bool,
        isHidden: Bool,
        now: TimeInterval
    ) -> QuitAction? {
        guard askedPIDs.contains(pid) else { return nil }
        if !stillRunning {
            askedPIDs.remove(pid)
            hideDeadlines.removeValue(forKey: pid)
            return nil
        }
        if !accepted {
            hideDeadlines[pid] = now
            return isHidden ? nil : .hide(pid: pid)
        }
        return nil
    }

    /// If the user later activates a still-running blocked app, hide it again
    /// without sending another quit request.
    public func hideOnActivate(process: RunningProcess, blockedBundleIDs: Set<String>) -> QuitAction? {
        guard !process.isTerminated else { return nil }
        guard blockedBundleIDs.contains(process.bundleIdentifier) else { return nil }
        guard !ProtectedApps.isProtected(process.bundleIdentifier) else { return nil }
        guard askedPIDs.contains(process.pid) else { return nil }
        guard !process.isHidden else { return nil }
        return .hide(pid: process.pid)
    }

    private mutating func prune(live: [RunningProcess]) {
        let livePIDs = Set(live.map(\.pid))
        askedPIDs = askedPIDs.intersection(livePIDs)
        hideDeadlines = hideDeadlines.filter { livePIDs.contains($0.key) }
    }
}
