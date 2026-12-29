import AppKit
import SwiftUI

@MainActor
final class WindowManager {
    static let shared = WindowManager()

    private var settingsWindow: NSWindow?
    private var welcomeWindow: NSWindow?

    func showSettings(model: AppModel) {
        if settingsWindow == nil {
            let view = SettingsView().environmentObject(model)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Focus Block Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 620, height: 460))
            window.isReleasedWhenClosed = false
            window.identifier = NSUserInterfaceItemIdentifier("settings-window")
            window.setAccessibilityIdentifier("settings-window")
            settingsWindow = window
        }
        bringToFront(settingsWindow)
    }

    func showWelcome(model: AppModel) {
        if welcomeWindow == nil {
            let view = WelcomeView().environmentObject(model)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Welcome to Focus Block"
            window.styleMask = [.titled, .closable]
            window.setContentSize(NSSize(width: 460, height: 280))
            window.isReleasedWhenClosed = false
            window.identifier = NSUserInterfaceItemIdentifier("welcome-window")
            welcomeWindow = window
        }
        bringToFront(welcomeWindow)
    }

    func closeWelcome() {
        welcomeWindow?.close()
    }

    private func bringToFront(_ window: NSWindow?) {
        guard let window else { return }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
