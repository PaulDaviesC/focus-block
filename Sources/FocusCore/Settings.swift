import Foundation

public struct BlockedApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleIdentifier: String
    public var displayName: String
    public var path: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, displayName: String, path: String) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.path = path
    }
}

public enum ProtectedApps {
    public static let bundleIdentifiers: Set<String> = [
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.systempreferences",
        "com.apple.systemsettings",
        "com.apple.Spotlight",
        "com.apple.systemuiserver",
        "com.apple.loginwindow",
        "com.pauldaviesc.focusblock"
    ]

    public static func isProtected(_ bundleIdentifier: String) -> Bool {
        bundleIdentifiers.contains(bundleIdentifier)
    }
}

public enum SettingsError: Error, Equatable, Sendable {
    case protectedApp(String)
    case duplicateApp(String)
    case invalidWebsite
    case duplicateWebsite(String)
    case durationOutOfRange
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let defaultDurationMinutes = 25
    public static let minimumDurationMinutes = 1
    public static let maximumDurationMinutes = 240

    public var durationMinutes: Int
    public var blockedApps: [BlockedApp]
    public var blockedWebsites: [String]
    public var notifyWhenSessionEnds: Bool
    public var hasCompletedWelcome: Bool
    public var announceSessionChanges: Bool

    public init(
        durationMinutes: Int = defaultDurationMinutes,
        blockedApps: [BlockedApp] = [],
        blockedWebsites: [String] = [],
        notifyWhenSessionEnds: Bool = true,
        hasCompletedWelcome: Bool = false,
        announceSessionChanges: Bool = true
    ) {
        self.durationMinutes = durationMinutes
        self.blockedApps = blockedApps
        self.blockedWebsites = blockedWebsites
        self.notifyWhenSessionEnds = notifyWhenSessionEnds
        self.hasCompletedWelcome = hasCompletedWelcome
        self.announceSessionChanges = announceSessionChanges
    }

    public var durationSeconds: TimeInterval {
        TimeInterval(durationMinutes * 60)
    }

    public mutating func setDurationMinutes(_ minutes: Int) throws {
        guard (Self.minimumDurationMinutes...Self.maximumDurationMinutes).contains(minutes) else {
            throw SettingsError.durationOutOfRange
        }
        durationMinutes = minutes
    }

    public mutating func addApp(_ app: BlockedApp) throws {
        if ProtectedApps.isProtected(app.bundleIdentifier) {
            throw SettingsError.protectedApp(app.bundleIdentifier)
        }
        if blockedApps.contains(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            throw SettingsError.duplicateApp(app.bundleIdentifier)
        }
        blockedApps.append(app)
    }

    public mutating func removeApps(bundleIdentifiers: Set<String>) {
        blockedApps.removeAll { bundleIdentifiers.contains($0.bundleIdentifier) }
    }

    @discardableResult
    public mutating func addWebsite(_ raw: String) throws -> String {
        guard let normalized = DomainMatching.normalizeRule(raw) else {
            throw SettingsError.invalidWebsite
        }
        if blockedWebsites.contains(normalized) {
            throw SettingsError.duplicateWebsite(normalized)
        }
        blockedWebsites.append(normalized)
        return normalized
    }

    public mutating func removeWebsites(_ hosts: Set<String>) {
        blockedWebsites.removeAll { hosts.contains($0) }
    }
}

extension AppSettings {
    enum CodingKeys: String, CodingKey {
        case durationMinutes
        case blockedApps
        case blockedWebsites
        case notifyWhenSessionEnds
        case hasCompletedWelcome
        case announceSessionChanges
    }

    /// Missing keys keep v1 defaults so saved settings survive the upgrade.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        durationMinutes = try container.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? Self.defaultDurationMinutes
        blockedApps = try container.decodeIfPresent([BlockedApp].self, forKey: .blockedApps) ?? []
        blockedWebsites = try container.decodeIfPresent([String].self, forKey: .blockedWebsites) ?? []
        notifyWhenSessionEnds = try container.decodeIfPresent(Bool.self, forKey: .notifyWhenSessionEnds) ?? true
        hasCompletedWelcome = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedWelcome) ?? false
        announceSessionChanges = try container.decodeIfPresent(Bool.self, forKey: .announceSessionChanges) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(durationMinutes, forKey: .durationMinutes)
        try container.encode(blockedApps, forKey: .blockedApps)
        try container.encode(blockedWebsites, forKey: .blockedWebsites)
        try container.encode(notifyWhenSessionEnds, forKey: .notifyWhenSessionEnds)
        try container.encode(hasCompletedWelcome, forKey: .hasCompletedWelcome)
        try container.encode(announceSessionChanges, forKey: .announceSessionChanges)
    }
}

public protocol SettingsStore: AnyObject {
    func load() -> AppSettings
    func save(_ settings: AppSettings)
}

public protocol SessionStore: AnyObject {
    func load() -> SavedSession?
    func save(_ session: SavedSession?)
}

public final class UserDefaultsSettingsStore: SettingsStore, @unchecked Sendable {
    public static let settingsKey = "focusblock.settings"

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults, key: String = UserDefaultsSettingsStore.settingsKey) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: key) else {
            return AppSettings()
        }
        return (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    public func save(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}

public final class UserDefaultsSessionStore: SessionStore, @unchecked Sendable {
    public static let sessionKey = "focusblock.session"

    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults, key: String = UserDefaultsSessionStore.sessionKey) {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> SavedSession? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedSession.self, from: data)
    }

    public func save(_ session: SavedSession?) {
        if let session, let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

public final class InMemorySettingsStore: SettingsStore, @unchecked Sendable {
    public var settings: AppSettings

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    public func load() -> AppSettings { settings }

    public func save(_ settings: AppSettings) {
        self.settings = settings
    }
}

public final class InMemorySessionStore: SessionStore, @unchecked Sendable {
    public var session: SavedSession?

    public init(session: SavedSession? = nil) {
        self.session = session
    }

    public func load() -> SavedSession? { session }

    public func save(_ session: SavedSession?) {
        self.session = session
    }
}
