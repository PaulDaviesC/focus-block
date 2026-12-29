import Foundation

/// The only component that changes session state. Shortcuts, the menu bar, and
/// tests all send events here.
public final class SessionController: @unchecked Sendable {
    public private(set) var machine: SessionMachine
    public private(set) var settings: AppSettings

    private let clock: Clock
    private let sessionStore: SessionStore
    private let settingsStore: SettingsStore
    private let appBlocker: AppBlocking
    private let websiteBlocker: WebsiteBlocking
    private let blockPageServer: BlockPageServing
    private let announcer: SessionAnnouncing
    public weak var observer: SessionObserving?
    private var enforcementActive = false

    public init(
        clock: Clock,
        sessionStore: SessionStore,
        settingsStore: SettingsStore,
        appBlocker: AppBlocking,
        websiteBlocker: WebsiteBlocking,
        blockPageServer: BlockPageServing,
        announcer: SessionAnnouncing = NoOpAnnouncer()
    ) {
        self.clock = clock
        self.sessionStore = sessionStore
        self.settingsStore = settingsStore
        self.appBlocker = appBlocker
        self.websiteBlocker = websiteBlocker
        self.blockPageServer = blockPageServer
        self.announcer = announcer
        self.settings = settingsStore.load()
        self.machine = SessionMachine(
            durationSeconds: settings.durationSeconds,
            bootSessionUUID: clock.bootSessionUUID
        )
    }

    public var snapshot: SessionSnapshot {
        machine.snapshot(clock: clock)
    }

    public func restoreIfNeeded() {
        machine.restore(sessionStore.load(), clock: clock)
        persistAndSync(expired: false)
    }

    @discardableResult
    public func handle(_ event: SessionEvent) -> SessionSnapshot {
        let previousPhase = machine.phase
        let wasRunning = previousPhase == .running
        machine.handle(event, clock: clock, durationSeconds: settings.durationSeconds)
        let expired = wasRunning && machine.phase == .idle && event == .tick
        persistAndSync(expired: expired)
        announceIfNeeded(from: previousPhase, to: machine.phase)
        return snapshot
    }

    public func tick() {
        _ = handle(.tick)
    }

    public func reloadSettings() {
        settings = settingsStore.load()
        if snapshot.isEnforcing {
            applyEnforcement()
        }
    }

    public func updateSettings(_ settings: AppSettings) {
        self.settings = settings
        settingsStore.save(settings)
        if !settings.announceSessionChanges {
            announcer.stop()
        }
        if snapshot.isEnforcing {
            applyEnforcement()
        }
    }

    private func announceIfNeeded(from previous: SessionPhase, to next: SessionPhase) {
        guard settings.announceSessionChanges else { return }
        guard let announcement = SessionAnnouncement.forTransition(from: previous, to: next) else { return }
        announcer.announce(announcement)
    }

    private func persistAndSync(expired: Bool) {
        sessionStore.save(machine.savedSession())
        if snapshot.isEnforcing {
            if enforcementActive {
                refreshEnforcement()
            } else {
                applyEnforcement()
            }
        } else if enforcementActive {
            liftEnforcement()
        }
        observer?.sessionDidChange(snapshot, expired: expired)
    }

    private func applyEnforcement() {
        enforcementActive = true
        refreshEnforcement(starting: true)
    }

    private func refreshEnforcement(starting: Bool = false) {
        let blockedIDs = Set(settings.blockedApps.map(\.bundleIdentifier)).subtracting(ProtectedApps.bundleIdentifiers)
        let pageURL = blockPageServer.blockPageURL ?? blockPageServer.start()
        if starting {
            appBlocker.startEnforcing(blockedBundleIDs: blockedIDs)
            websiteBlocker.startEnforcing(rules: settings.blockedWebsites, blockPageURL: pageURL)
        } else {
            appBlocker.updateBlockedBundleIDs(blockedIDs)
            websiteBlocker.updateRules(settings.blockedWebsites, blockPageURL: pageURL)
        }
    }

    private func liftEnforcement() {
        enforcementActive = false
        appBlocker.stopEnforcing()
        websiteBlocker.stopEnforcing()
        blockPageServer.stop()
    }
}
