import AppKit
import CoreServices
import Foundation

enum SupportedBrowser: String, CaseIterable, Identifiable {
    case safari
    case chrome
    case edge
    case brave

    var id: String { bundleIdentifier }

    var bundleIdentifier: String {
        switch self {
        case .safari: return "com.apple.Safari"
        case .chrome: return "com.google.Chrome"
        case .edge: return "com.microsoft.edgemac"
        case .brave: return "com.brave.Browser"
        }
    }

    var displayName: String {
        switch self {
        case .safari: return "Safari"
        case .chrome: return "Google Chrome"
        case .edge: return "Microsoft Edge"
        case .brave: return "Brave"
        }
    }

    var usesSafariDictionary: Bool {
        self == .safari
    }

    var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
    }

    var isRunning: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).contains { !$0.isTerminated && $0.isFinishedLaunching }
    }
}

enum AutomationStatus: String, Equatable {
    case allowed
    case denied
    case notDecided
    case openBrowserToCheck
    case notInstalled

    var label: String {
        switch self {
        case .allowed: return "Allowed"
        case .denied: return "Denied"
        case .notDecided: return "Not decided yet"
        case .openBrowserToCheck: return "Open the browser to check"
        case .notInstalled: return "Not installed"
        }
    }
}

enum AutomationPermission {
    /// Must be called off the main thread. `askUserIfNeeded` is false so Settings never prompts.
    static func status(for browser: SupportedBrowser) -> AutomationStatus {
        guard browser.isInstalled else { return .notInstalled }
        let bundleID = browser.bundleIdentifier
        var address = AEAddressDesc()
        let created = bundleID.withCString { pointer -> OSErr in
            AECreateDesc(DescType(typeApplicationBundleID), pointer, bundleID.utf8.count, &address)
        }
        guard created == noErr else { return .notDecided }
        defer { AEDisposeDesc(&address) }

        let status = AEDeterminePermissionToAutomateTarget(&address, AEEventClass(typeWildCard), AEEventID(typeWildCard), false)
        switch status {
        case noErr:
            return .allowed
        case OSStatus(errAEEventNotPermitted):
            return .denied
        case OSStatus(errAEEventWouldRequireUserConsent):
            return .notDecided
        case OSStatus(procNotFound):
            return .openBrowserToCheck
        default:
            return browser.isRunning ? .notDecided : .openBrowserToCheck
        }
    }
}

protocol BrowserScripting: AnyObject {
    func isBrowserRunning(bundleIdentifier: String) -> Bool
    func evaluate(_ source: String) throws -> String
}

protocol AutomationStatusChecking: AnyObject {
    /// Called off the main thread. Returns true only when Automation is currently denied.
    func isDenied(bundleIdentifier: String) -> Bool
}

final class LiveAutomationStatusChecker: AutomationStatusChecking {
    func isDenied(bundleIdentifier: String) -> Bool {
        guard let browser = SupportedBrowser.allCases.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return false
        }
        return AutomationPermission.status(for: browser) == .denied
    }
}


enum BrowserScriptError: Error {
    case compilationFailed
    case executionFailed(Int)
}

/// NSAppleScript instances stay on this serial queue and are never shared.
final class AppleScriptEngine: BrowserScripting, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.pauldaviesc.focusblock.applescript")

    func isBrowserRunning(bundleIdentifier: String) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).contains {
            !$0.isTerminated && $0.isFinishedLaunching
        }
    }

    func evaluate(_ source: String) throws -> String {
        try queue.sync {
            var error: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw BrowserScriptError.compilationFailed
            }
            let result = script.executeAndReturnError(&error)
            if let error {
                let code = error[NSAppleScript.errorNumber] as? Int ?? -1
                throw BrowserScriptError.executionFailed(code)
            }
            return result.stringValue ?? ""
        }
    }

    func evaluateAsync(_ source: String, completion: @escaping (Result<String, Error>) -> Void) {
        queue.async {
            do {
                var error: NSDictionary?
                guard let script = NSAppleScript(source: source) else {
                    throw BrowserScriptError.compilationFailed
                }
                let result = script.executeAndReturnError(&error)
                if let error {
                    let code = error[NSAppleScript.errorNumber] as? Int ?? -1
                    throw BrowserScriptError.executionFailed(code)
                }
                completion(.success(result.stringValue ?? ""))
            } catch {
                completion(.failure(error))
            }
        }
    }
}

enum BrowserScripts {
    static func readActiveTabs(browser: SupportedBrowser) -> String {
        let tabWord = browser.usesSafariDictionary ? "current tab" : "active tab"
        // Use ASCII character 9, not the AppleScript constant `tab`. Inside a
        // `tell application` block, `tab` is the browser's tab class, so the
        // output would contain the letters "tab" and Swift could not parse it.
        return """
        with timeout of 2 seconds
            if application id "\(browser.bundleIdentifier)" is running then
                tell application id "\(browser.bundleIdentifier)"
                    set output to ""
                    set windowCount to count of windows
                    repeat with i from 1 to windowCount
                        try
                            set w to window i
                            if (count of tabs of w) > 0 then
                                set tabURL to URL of \(tabWord) of w
                                if tabURL is not missing value then
                                    set output to output & i & (ASCII character 9) & tabURL & linefeed
                                end if
                            end if
                        end try
                    end repeat
                    return output
                end tell
            else
                return ""
            end if
        end timeout
        """
    }

    static func redirectTab(browser: SupportedBrowser, windowIndex: Int, to url: String) -> String {
        let tabWord = browser.usesSafariDictionary ? "current tab" : "active tab"
        let escaped = url.replacingOccurrences(of: "\"", with: "\\\"")
        return """
        with timeout of 2 seconds
            if application id "\(browser.bundleIdentifier)" is running then
                tell application id "\(browser.bundleIdentifier)"
                    try
                        if (count of windows) >= \(windowIndex) then
                            set w to window \(windowIndex)
                            if (count of tabs of w) > 0 then
                                set URL of \(tabWord) of w to "\(escaped)"
                            end if
                        end if
                    end try
                end tell
            end if
        end timeout
        """
    }

    static func containsRunningGuard(_ source: String, bundleIdentifier: String) -> Bool {
        source.contains("if application id \"\(bundleIdentifier)\" is running then")
    }
}
