import AppKit
import Foundation

enum AppleEventsCheck {
    /// Writes a JSON result used by CI to confirm the signed app can send Apple Events.
    static func run(outputPath: String) {
        var payload: [String: Any] = [
            "nsAppleScriptWorks": false,
            "appleEventsSendable": false,
            "errorNumber": 0,
            "hardenedRuntimeLikely": false
        ]

        var compileError: NSDictionary?
        if let script = NSAppleScript(source: "return \"ok\"") {
            let result = script.executeAndReturnError(&compileError)
            payload["nsAppleScriptWorks"] = (compileError == nil && result.stringValue == "ok")
        }

        // Asking whether Safari is running does not launch it. A permission error
        // still proves Apple Events left this process.
        let probe = """
        if application id "com.apple.Safari" is running then
            return "running"
        else
            return "not-running"
        end if
        """
        var error: NSDictionary?
        if let script = NSAppleScript(source: probe) {
            _ = script.executeAndReturnError(&error)
            if let error {
                let code = error[NSAppleScript.errorNumber] as? Int ?? 0
                payload["errorNumber"] = code
                // -1743 not permitted, -1744 would require consent, -600 not running.
                let permissionRelated = [-1743, -1744, -600, 0]
                payload["appleEventsSendable"] = permissionRelated.contains(code)
            } else {
                payload["appleEventsSendable"] = true
            }
        }

        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]) {
            try? data.write(to: URL(fileURLWithPath: outputPath))
        }
    }
}
