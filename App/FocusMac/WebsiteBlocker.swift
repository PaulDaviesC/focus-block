import AppKit
import FocusCore
import Foundation

final class WebsiteBlocker: WebsiteBlocking, @unchecked Sendable {
    private let engine: BrowserScripting
    private let workQueue = DispatchQueue(label: "com.pauldaviesc.focusblock.websiteblocker")
    private var timer: DispatchSourceTimer?
    private var rules: [String] = []
    private var blockPageURL: URL?
    private var enforcing = false
    private var deniedBrowsers: Set<String> = []

    init(engine: BrowserScripting = AppleScriptEngine()) {
        self.engine = engine
    }

    func startEnforcing(rules: [String], blockPageURL: URL?) {
        workQueue.async {
            self.rules = rules
            self.blockPageURL = blockPageURL
            if self.enforcing {
                self.poll()
                return
            }
            self.enforcing = true
            self.startTimer()
            self.poll()
        }
    }

    func updateRules(_ rules: [String], blockPageURL: URL?) {
        workQueue.async {
            self.rules = rules
            self.blockPageURL = blockPageURL
            if self.enforcing {
                self.poll()
            }
        }
    }

    func stopEnforcing() {
        workQueue.async {
            self.enforcing = false
            self.timer?.cancel()
            self.timer = nil
            self.rules = []
            self.blockPageURL = nil
        }
    }

    /// Exposed for integration tests that drive a fake scripting layer.
    func pollOnceForTests() {
        workQueue.sync {
            poll()
        }
    }

    func waitUntilIdleForTests() {
        workQueue.sync {}
    }

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: workQueue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            self?.poll()
        }
        timer.resume()
        self.timer = timer
    }

    private func poll() {
        guard enforcing else { return }
        let redirectTarget = blockPageURL?.absoluteString ?? "about:blank"
        for browser in SupportedBrowser.allCases {
            if deniedBrowsers.contains(browser.bundleIdentifier) { continue }
            guard engine.isBrowserRunning(bundleIdentifier: browser.bundleIdentifier) else { continue }

            let readScript = BrowserScripts.readActiveTabs(browser: browser)
            do {
                let output = try engine.evaluate(readScript)
                let tabs = parseTabs(output)
                for tab in tabs {
                    if DomainMatching.isBlockPageURL(tab.url, blockPageURL: blockPageURL) {
                        continue
                    }
                    if DomainMatching.matches(urlString: tab.url, rules: rules) {
                        let redirect = BrowserScripts.redirectTab(browser: browser, windowIndex: tab.windowIndex, to: redirectTarget)
                        _ = try engine.evaluate(redirect)
                        NSLog("Focus Block redirected a tab in \(browser.displayName)")
                    }
                }
            } catch BrowserScriptError.executionFailed(let code) where code == Int(errAEEventNotPermitted) {
                deniedBrowsers.insert(browser.bundleIdentifier)
            } catch {
                continue
            }
        }
    }

    private func parseTabs(_ output: String) -> [(windowIndex: Int, url: String)] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2, let index = Int(parts[0]), !parts[1].isEmpty else { return nil }
            return (index, parts[1])
        }
    }
}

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
