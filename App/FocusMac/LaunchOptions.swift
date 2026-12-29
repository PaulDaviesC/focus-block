import Foundation

struct LaunchOptions: Equatable {
    var uiTesting: Bool
    var openSettings: Bool
    var smokeTest: Bool
    var disableEnforcement: Bool
    var skipWelcome: Bool
    var defaultsSuite: String?
    var verifyAppleEventsPath: String?
    var isTesting: Bool

    static func parse(
        arguments: [String] = CommandLine.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> LaunchOptions {
        let uiTesting = arguments.contains("--ui-testing")
        let smokeTest = arguments.contains("--smoke-test")
        let xctest = environment["XCTestConfigurationFilePath"] != nil
        let suite: String?
        if let index = arguments.firstIndex(of: "--user-defaults-suite"), arguments.indices.contains(index + 1) {
            suite = arguments[index + 1]
        } else if uiTesting || smokeTest || xctest {
            suite = "com.pauldaviesc.focusblock.testing"
        } else {
            suite = nil
        }

        var verifyPath: String?
        if let index = arguments.firstIndex(of: "--verify-apple-events"), arguments.indices.contains(index + 1) {
            verifyPath = arguments[index + 1]
        }

        let testing = uiTesting || smokeTest || xctest || verifyPath != nil
        return LaunchOptions(
            uiTesting: uiTesting,
            openSettings: arguments.contains("--ui-testing-open-settings"),
            smokeTest: smokeTest,
            disableEnforcement: arguments.contains("--disable-enforcement") || uiTesting || smokeTest,
            skipWelcome: arguments.contains("--skip-welcome") || testing,
            defaultsSuite: suite,
            verifyAppleEventsPath: verifyPath,
            isTesting: testing
        )
    }
}
