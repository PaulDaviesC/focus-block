import Foundation
@testable import FocusBlock

final class FakeBrowserEngine: BrowserScripting, @unchecked Sendable {
    var running: Set<String> = []
    var scripts: [String] = []
    var responses: [String] = []
    var error: Error?

    func isBrowserRunning(bundleIdentifier: String) -> Bool {
        running.contains(bundleIdentifier)
    }

    func evaluate(_ source: String) throws -> String {
        scripts.append(source)
        if let error { throw error }
        if responses.isEmpty { return "" }
        return responses.removeFirst()
    }
}

final class FakeAutomationStatusChecker: AutomationStatusChecking, @unchecked Sendable {
    var denied: Set<String> = []

    func isDenied(bundleIdentifier: String) -> Bool {
        denied.contains(bundleIdentifier)
    }
}
