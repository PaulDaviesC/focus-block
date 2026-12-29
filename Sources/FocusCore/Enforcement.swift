import Foundation

public protocol AppBlocking: AnyObject {
    func startEnforcing(blockedBundleIDs: Set<String>)
    func updateBlockedBundleIDs(_ blockedBundleIDs: Set<String>)
    func stopEnforcing()
}

public protocol WebsiteBlocking: AnyObject {
    func startEnforcing(rules: [String], blockPageURL: URL?)
    func updateRules(_ rules: [String], blockPageURL: URL?)
    func stopEnforcing()
}

public protocol BlockPageServing: AnyObject {
    var blockPageURL: URL? { get }
    @discardableResult
    func start() -> URL?
    func stop()
}

public protocol SessionObserving: AnyObject {
    func sessionDidChange(_ snapshot: SessionSnapshot, expired: Bool)
}

public final class NoOpAppBlocker: AppBlocking {
    public private(set) var isEnforcing = false
    public private(set) var blockedBundleIDs: Set<String> = []

    public init() {}

    public func startEnforcing(blockedBundleIDs: Set<String>) {
        isEnforcing = true
        self.blockedBundleIDs = blockedBundleIDs
    }

    public func updateBlockedBundleIDs(_ blockedBundleIDs: Set<String>) {
        self.blockedBundleIDs = blockedBundleIDs
    }

    public func stopEnforcing() {
        isEnforcing = false
    }
}

public final class NoOpWebsiteBlocker: WebsiteBlocking {
    public private(set) var isEnforcing = false
    public private(set) var rules: [String] = []
    public private(set) var blockPageURL: URL?

    public init() {}

    public func startEnforcing(rules: [String], blockPageURL: URL?) {
        isEnforcing = true
        self.rules = rules
        self.blockPageURL = blockPageURL
    }

    public func updateRules(_ rules: [String], blockPageURL: URL?) {
        self.rules = rules
        self.blockPageURL = blockPageURL
    }

    public func stopEnforcing() {
        isEnforcing = false
    }
}

public final class NoOpBlockPageServer: BlockPageServing {
    public private(set) var isRunning = false
    public var blockPageURL: URL? {
        isRunning ? URL(string: "http://127.0.0.1:9/blocked") : nil
    }

    public init() {}

    @discardableResult
    public func start() -> URL? {
        isRunning = true
        return blockPageURL
    }

    public func stop() {
        isRunning = false
    }
}
