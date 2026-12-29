import AppKit
import FocusCore
import Foundation

final class AppBlocker: AppBlocking {
    private let workspace: NSWorkspace
    private var policy = QuitPolicy(gracePeriod: 3)
    private var blockedBundleIDs: Set<String> = []
    private var enforcing = false
    private var scanTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private let clock: Clock

    init(workspace: NSWorkspace = .shared, clock: Clock = SystemClock()) {
        self.workspace = workspace
        self.clock = clock
    }

    func startEnforcing(blockedBundleIDs: Set<String>) {
        self.blockedBundleIDs = blockedBundleIDs.subtracting(ProtectedApps.bundleIdentifiers)
        if enforcing {
            scan()
            return
        }
        enforcing = true
        policy.reset()
        observeWorkspace()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.scan()
        }
        scan()
    }

    func updateBlockedBundleIDs(_ blockedBundleIDs: Set<String>) {
        self.blockedBundleIDs = blockedBundleIDs.subtracting(ProtectedApps.bundleIdentifiers)
        if enforcing {
            scan()
        }
    }

    func stopEnforcing() {
        enforcing = false
        scanTimer?.invalidate()
        scanTimer = nil
        observers.forEach { workspace.notificationCenter.removeObserver($0) }
        observers.removeAll()
        policy.reset()
        blockedBundleIDs = []
    }

    private func observeWorkspace() {
        let center = workspace.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scan()
        })
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] notification in
            self?.handleActivation(notification)
        })
    }

    private func handleActivation(_ notification: Notification) {
        guard enforcing else { return }
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let process = snapshot(app)
        if let action = policy.hideOnActivate(process: process, blockedBundleIDs: blockedBundleIDs) {
            apply(action)
        }
    }

    func scan() {
        guard enforcing else { return }
        let processes = workspace.runningApplications.compactMap { app -> RunningProcess? in
            guard app.bundleIdentifier != nil else { return nil }
            return snapshot(app)
        }
        let actions = policy.scan(processes: processes, blockedBundleIDs: blockedBundleIDs, now: clock.monotonicSeconds)
        for action in actions {
            apply(action)
        }
    }

    private func apply(_ action: QuitAction) {
        switch action {
        case .requestQuit(let pid):
            guard let app = workspace.runningApplications.first(where: { $0.processIdentifier == pid }) else { return }
            if ProtectedApps.isProtected(app.bundleIdentifier ?? "") { return }
            let accepted = app.terminate()
            let stillRunning = !app.isTerminated
            if let followUp = policy.recordQuitResult(
                pid: pid,
                accepted: accepted,
                stillRunning: stillRunning,
                isHidden: app.isHidden,
                now: clock.monotonicSeconds
            ) {
                apply(followUp)
            }
        case .hide(let pid):
            guard let app = workspace.runningApplications.first(where: { $0.processIdentifier == pid }) else { return }
            if !app.isTerminated {
                app.hide()
            }
        }
    }

    private func snapshot(_ app: NSRunningApplication) -> RunningProcess {
        RunningProcess(
            pid: app.processIdentifier,
            bundleIdentifier: app.bundleIdentifier ?? "",
            isTerminated: app.isTerminated,
            isHidden: app.isHidden
        )
    }
}
