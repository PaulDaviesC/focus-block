import AppKit
import FocusCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let options: LaunchOptions
    let model: AppModel

    override init() {
        let options = LaunchOptions.parse()
        self.options = options
        self.model = AppModel(options: options)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let path = options.verifyAppleEventsPath {
            AppleEventsCheck.run(outputPath: path)
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        model.start()
        HotkeyCenter.register(model: model)

        if options.openSettings {
            WindowManager.shared.showSettings(model: model)
        } else if !options.skipWelcome && !model.settings.hasCompletedWelcome {
            WindowManager.shared.showWelcome(model: model)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowManager.shared.showSettings(model: model)
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
