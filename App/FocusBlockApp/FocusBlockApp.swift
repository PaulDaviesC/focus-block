import FocusCore
import SwiftUI

@main
struct FocusBlockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(appDelegate.model)
        } label: {
            MenuBarStatusLabel(model: appDelegate.model)
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuBarStatusLabel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Text(model.snapshot.menuBarTitle)
            .accessibilityIdentifier("menu-bar-label")
    }
}

private struct MenuContent: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Text(model.snapshot.statusLine)
            .accessibilityIdentifier("menu-status")
        Divider()
        Button(model.startPauseResumeTitle()) {
            model.toggle()
        }
        .accessibilityIdentifier("menu-toggle")
        Button("Terminate") {
            model.terminateSession()
        }
        .disabled(model.snapshot.phase == .idle)
        .accessibilityIdentifier("menu-terminate")
        Divider()
        Button("Settings…") {
            WindowManager.shared.showSettings(model: model)
        }
        .accessibilityIdentifier("menu-settings")
        Toggle("Launch at Login", isOn: Binding(
            get: { model.launchAtLogin },
            set: { model.setLaunchAtLogin($0) }
        ))
        .accessibilityIdentifier("menu-launch-at-login")
        Divider()
        Button("Quit Focus Block") {
            NSApp.terminate(nil)
        }
        .accessibilityIdentifier("menu-quit")
    }
}
