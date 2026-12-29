import AppKit
import FocusCore
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

extension KeyboardShortcuts.Name {
    static let toggleFocus = Self(
        "toggleFocus",
        initial: .init(.f, modifiers: [.control, .option, .command])
    )
    static let terminateFocus = Self(
        "terminateFocus",
        initial: .init(.t, modifiers: [.control, .option, .command])
    )
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab = "general"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                tabButton("General", id: "general")
                tabButton("Apps", id: "apps")
                tabButton("Websites", id: "websites")
                tabButton("Shortcuts", id: "shortcuts")
            }

            Group {
                switch tab {
                case "apps":
                    AppsSettingsTab()
                case "websites":
                    WebsitesSettingsTab()
                case "shortcuts":
                    ShortcutsSettingsTab()
                default:
                    GeneralSettingsTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .frame(minWidth: 600, minHeight: 420)
        .environmentObject(model)
    }

    private func tabButton(_ title: String, id: String) -> some View {
        Button(title) { tab = id }
            .accessibilityIdentifier("tab-\(id)")
            .buttonStyle(.bordered)
            .tint(tab == id ? .accentColor : .secondary)
    }
}

struct GeneralSettingsTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var durationText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Session duration (minutes)")
                TextField("25", text: $durationText)
                    .frame(width: 80)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("duration-field")
                    .onSubmit(commitDuration)
                Button("Save") { commitDuration() }
                    .accessibilityIdentifier("duration-save")
            }
            if let durationError = model.durationError {
                Text(durationError)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("duration-error")
            }
            Toggle("Launch at Login", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            .accessibilityIdentifier("launch-at-login-toggle")
            Toggle("Show notification when a session ends", isOn: Binding(
                get: { model.settings.notifyWhenSessionEnds },
                set: { model.setNotifyWhenSessionEnds($0) }
            ))
            .accessibilityIdentifier("notify-toggle")
            Toggle("Play a chime when focus mode starts, pauses, resumes, or stops", isOn: Binding(
                get: { model.settings.announceSessionChanges },
                set: { model.setAnnounceSessionChanges($0) }
            ))
            .accessibilityIdentifier("chime-toggle")
        }
        .onAppear {
            durationText = String(model.settings.durationMinutes)
        }
    }

    private func commitDuration() {
        if let value = Int(durationText) {
            model.setDurationMinutes(value)
        } else {
            model.setDurationMinutes(-1)
        }
        durationText = String(model.settings.durationMinutes)
    }
}

struct AppsSettingsTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Blocked apps are asked to quit during a session. If an app does not quit, it is hidden.")
                .foregroundStyle(.secondary)
            List(selection: $selection) {
                ForEach(model.settings.blockedApps) { app in
                    HStack {
                        Image(nsImage: icon(for: app))
                            .resizable()
                            .frame(width: 16, height: 16)
                        Text(app.displayName)
                        Spacer()
                        Text(app.bundleIdentifier)
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                    .tag(app.bundleIdentifier)
                    .accessibilityIdentifier("app-row-\(app.bundleIdentifier)")
                }
            }
            .accessibilityIdentifier("apps-list")
            HStack {
                Button("Add…") { pickApps() }
                    .accessibilityIdentifier("apps-add")
                Button("Remove") { model.removeApps(selection); selection.removeAll() }
                    .disabled(selection.isEmpty)
                    .accessibilityIdentifier("apps-remove")
            }
        }
    }

    private func icon(for app: BlockedApp) -> NSImage {
        NSWorkspace.shared.icon(forFile: app.path)
    }

    private func pickApps() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            model.addApps(from: panel.urls)
        }
    }
}

struct WebsitesSettingsTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var draft = ""
    @State private var selection: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("example.com", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("website-field")
                    .onSubmit(add)
                Button("Add") { add() }
                    .accessibilityIdentifier("website-add")
            }
            if let websiteError = model.websiteError {
                Text(websiteError)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("website-error")
            }
            List(selection: $selection) {
                ForEach(model.settings.blockedWebsites, id: \.self) { host in
                    Text(host)
                        .tag(host)
                        .accessibilityIdentifier("website-row-\(host)")
                }
            }
            .accessibilityIdentifier("websites-list")
            Button("Remove") {
                model.removeWebsites(selection)
                selection.removeAll()
            }
            .disabled(selection.isEmpty)
            .accessibilityIdentifier("website-remove")

            Divider()
            Text("Automation permission")
                .font(.headline)
            ForEach(SupportedBrowser.allCases) { browser in
                HStack {
                    Text(browser.displayName)
                    Spacer()
                    Text(model.automationStatuses[browser.bundleIdentifier]?.label ?? "Checking…")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("automation-status-\(browser.rawValue)")
                }
            }
            Button("Open System Settings") {
                model.openAutomationSettings()
            }
            .accessibilityIdentifier("automation-open-settings")
        }
        .onAppear { model.refreshAutomationStatuses() }
    }

    private func add() {
        model.addWebsite(draft)
        if model.websiteError == nil {
            draft = ""
        }
    }
}

struct ShortcutsSettingsTab: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            KeyboardShortcuts.Recorder("Start / Pause / Resume", name: .toggleFocus)
                .accessibilityIdentifier("shortcut-toggle")
            KeyboardShortcuts.Recorder("Terminate", name: .terminateFocus)
                .accessibilityIdentifier("shortcut-terminate")
            Button("Reset to defaults") {
                KeyboardShortcuts.reset(.toggleFocus, .terminateFocus)
            }
            .accessibilityIdentifier("shortcut-reset")
            Text("Defaults: ⌃⌥⌘F starts, pauses, or resumes. ⌃⌥⌘T terminates.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("shortcut-defaults-label")
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var launchAtLogin = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Welcome to Focus Block")
                .font(.title2)
            Text("Add the apps and websites you want blocked, then start a 25-minute session from the menu bar or with ⌃⌥⌘F.")
            Toggle("Launch at Login", isOn: $launchAtLogin)
                .accessibilityIdentifier("welcome-launch-at-login")
            HStack {
                Spacer()
                Button("Open Settings") {
                    model.completeWelcome(launchAtLogin: launchAtLogin)
                    WindowManager.shared.closeWelcome()
                    WindowManager.shared.showSettings(model: model)
                }
                .accessibilityIdentifier("welcome-open-settings")
                Button("Done") {
                    model.completeWelcome(launchAtLogin: launchAtLogin)
                    WindowManager.shared.closeWelcome()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("welcome-done")
            }
        }
        .padding(24)
        .frame(width: 440, height: 240)
    }
}
