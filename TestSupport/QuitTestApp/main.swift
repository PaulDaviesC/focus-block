import AppKit

final class QuitTestDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 200, width: 320, height: 120),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Quit Test App"
        window.contentView = NSTextField(labelWithString: "Disposable app for Focus Block tests")
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if CommandLine.arguments.contains("--ignore-quit") {
            return .terminateCancel
        }
        return .terminateNow
    }
}

let app = NSApplication.shared
let delegate = QuitTestDelegate()
app.delegate = delegate
app.run()
