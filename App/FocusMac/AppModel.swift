import AppKit
import Combine
import FocusCore
import Foundation
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshot: SessionSnapshot
    @Published var settings: AppSettings
    @Published var launchAtLogin: Bool
    @Published var websiteError: String?
    @Published var durationError: String?
    @Published var automationStatuses: [String: AutomationStatus] = [:]

    let options: LaunchOptions
    let controller: SessionController
    private let settingsStore: SettingsStore
    private let defaults: UserDefaults
    private var uiTimer: Timer?
    private var expiryTimer: Timer?
    private var activity: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?

    init(options: LaunchOptions) {
        self.options = options
        let defaults: UserDefaults
        if let suite = options.defaultsSuite, let isolated = UserDefaults(suiteName: suite) {
            defaults = isolated
        } else {
            defaults = .standard
        }
        self.defaults = defaults

        let settingsStore = UserDefaultsSettingsStore(defaults: defaults)
        let sessionStore = UserDefaultsSessionStore(defaults: defaults)
        self.settingsStore = settingsStore

        let appBlocker: AppBlocking
        let websiteBlocker: WebsiteBlocking
        let blockPageServer: BlockPageServing
        if options.disableEnforcement {
            appBlocker = NoOpAppBlocker()
            websiteBlocker = NoOpWebsiteBlocker()
            blockPageServer = NoOpBlockPageServer()
        } else {
            appBlocker = AppBlocker()
            websiteBlocker = WebsiteBlocker()
            blockPageServer = BlockPageServer()
        }

        let announcer: SessionAnnouncing = options.isTesting ? NoOpAnnouncer() : SpeechAnnouncer()
        let controller = SessionController(
            clock: SystemClock(),
            sessionStore: sessionStore,
            settingsStore: settingsStore,
            appBlocker: appBlocker,
            websiteBlocker: websiteBlocker,
            blockPageServer: blockPageServer,
            announcer: announcer
        )
        self.controller = controller
        self.settings = controller.settings
        self.snapshot = controller.snapshot
        self.launchAtLogin = LaunchAtLogin.isEnabled
        controller.observer = SessionObserverBridge.shared
        SessionObserverBridge.shared.model = self
    }

    func start() {
        controller.restoreIfNeeded()
        snapshot = controller.snapshot
        startTimers()
        observeUITestCommands()
        observeLifecycle()
        refreshActivity()
        requestNotificationPermissionIfNeeded()
        refreshAutomationStatuses()
    }

    func toggle() {
        controller.handle(.toggle)
        syncFromController()
    }

    func terminateSession() {
        controller.handle(.terminate)
        syncFromController()
    }

    func startPauseResumeTitle() -> String {
        switch snapshot.phase {
        case .idle:
            return "Start Focus (\(settings.durationMinutes) min)"
        case .running:
            return "Pause"
        case .paused:
            return "Resume"
        }
    }

    func setDurationMinutes(_ minutes: Int) {
        var next = settings
        do {
            try next.setDurationMinutes(minutes)
            durationError = nil
            persist(next)
        } catch {
            durationError = "Duration must be between 1 and 240 minutes."
        }
    }

    func setNotifyWhenSessionEnds(_ value: Bool) {
        var next = settings
        next.notifyWhenSessionEnds = value
        persist(next)
    }

    func setAnnounceSessionChanges(_ value: Bool) {
        var next = settings
        next.announceSessionChanges = value
        persist(next)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        LaunchAtLogin.setEnabled(enabled, allowChanges: !options.isTesting)
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    func addApps(from urls: [URL]) {
        var next = settings
        for url in urls {
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            try? next.addApp(BlockedApp(bundleIdentifier: bundleID, displayName: name, path: url.path))
        }
        persist(next)
    }

    func removeApps(_ ids: Set<String>) {
        var next = settings
        next.removeApps(bundleIdentifiers: ids)
        persist(next)
    }

    func addWebsite(_ raw: String) {
        var next = settings
        do {
            try next.addWebsite(raw)
            websiteError = nil
            persist(next)
        } catch SettingsError.duplicateWebsite {
            websiteError = "That website is already on the list."
        } catch {
            websiteError = "Enter a domain such as example.com."
        }
    }

    func removeWebsites(_ hosts: Set<String>) {
        var next = settings
        next.removeWebsites(hosts)
        persist(next)
    }

    func completeWelcome(launchAtLogin: Bool) {
        var next = settings
        next.hasCompletedWelcome = true
        persist(next)
        setLaunchAtLogin(launchAtLogin)
    }

    func refreshAutomationStatuses() {
        DispatchQueue.global(qos: .utility).async {
            var statuses: [String: AutomationStatus] = [:]
            for browser in SupportedBrowser.allCases {
                statuses[browser.bundleIdentifier] = AutomationPermission.status(for: browser)
            }
            DispatchQueue.main.async {
                self.automationStatuses = statuses
            }
        }
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    fileprivate func sessionDidChange(_ snapshot: SessionSnapshot, expired: Bool) {
        self.snapshot = snapshot
        refreshActivity()
        scheduleExpiryTimer()
        if expired, settings.notifyWhenSessionEnds, !options.isTesting {
            notifySessionFinished()
        }
    }

    private func persist(_ settings: AppSettings) {
        self.settings = settings
        controller.updateSettings(settings)
        syncFromController()
    }

    private func syncFromController() {
        snapshot = controller.snapshot
        settings = controller.settings
        refreshActivity()
        scheduleExpiryTimer()
    }

    private func observeUITestCommands() {
        #if DEBUG
        guard options.uiTesting else { return }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.pauldaviesc.focusblock.uitest"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let command = notification.object as? String
            Task { @MainActor in
                switch command {
                case "toggle":
                    self?.toggle()
                case "terminate":
                    self?.terminateSession()
                default:
                    break
                }
            }
        }
        #endif
    }

    private func startTimers() {
        uiTimer?.invalidate()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.controller.tick()
                self?.snapshot = self?.controller.snapshot ?? SessionSnapshot(phase: .idle, remainingSeconds: 0, durationSeconds: 0)
            }
        }
        scheduleExpiryTimer()
    }

    private func scheduleExpiryTimer() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard snapshot.phase == .running else { return }
        let remaining = max(0.1, snapshot.remainingSeconds)
        expiryTimer = Timer.scheduledTimer(withTimeInterval: remaining, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.controller.tick()
                self?.syncFromController()
            }
        }
    }

    private func observeLifecycle() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.controller.tick()
                self?.syncFromController()
            }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.controller.tick()
                self?.syncFromController()
            }
        }
    }

    private func refreshActivity() {
        if snapshot.phase == .idle {
            if let activity {
                ProcessInfo.processInfo.endActivity(activity)
                self.activity = nil
            }
        } else if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "Focus Block session in progress"
            )
        }
    }

    private func requestNotificationPermissionIfNeeded() {
        guard !options.isTesting else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notifySessionFinished() {
        let content = UNMutableNotificationContent()
        content.title = "Focus Block"
        content.body = "Your focus session is finished."
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

final class SessionObserverBridge: SessionObserving, @unchecked Sendable {
    static let shared = SessionObserverBridge()
    weak var model: AppModel?

    func sessionDidChange(_ snapshot: SessionSnapshot, expired: Bool) {
        Task { @MainActor in
            self.model?.sessionDidChange(snapshot, expired: expired)
        }
    }
}
