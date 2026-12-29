# Technical design: Focus Block for macOS

Status: **Approved by independent review** (round 2, 29 December 2026). See [design-review.md](design-review.md).
Author: Newton, for Paul Davies C. Date: 29 December 2026.
App name: **Focus Block**. Bundle ID: `com.pauldaviesc.focusblock`. Repository: `PaulDaviesC/focus-block` (private, default branch `main`).

## 1. Summary

Focus Block is a small native macOS menu bar app. It runs a simple focus timer (25 minutes by default). While the timer is running, it quits a user-chosen list of apps and redirects a user-chosen list of websites in the browser. Two global shortcuts control it: one starts, pauses, and resumes, and one terminates. Every merge to `main` produces a versioned DMG on GitHub Releases, following the same release pattern as the existing Android release workflows.

Approach:

- **Stack:** Swift and SwiftUI. One build system builds the app: XcodeGen generates an Xcode project from a committed `project.yml`, and `xcodebuild` builds `Focus Block.app`, the integration tests, and the UI tests. The core logic lives in `FocusCore`, a local Swift package that the app depends on, so its unit tests run quickly with `swift test` (section 5). Minimum macOS 14 (Sonoma). Every build, including the pre-merge test DMG, is a universal binary (Apple silicon and Intel).
- **App blocking:** identify apps by bundle ID. Send a normal quit request to blocked apps. If an app is still running a few seconds later (for example because it shows a save dialog), hide it instead. No force quit, and no repeated quit requests to the same process.
- **Website blocking:** Apple Events (AppleScript) to read and redirect the active tab, the same mechanism Focusmo documents. It needs the per-browser **Automation** permission and no paid Apple Developer account. Supported in v1: Safari, Google Chrome, Microsoft Edge, and Brave. Firefox has no usable AppleScript support and is out of scope for v1.
- **Block page:** served by a tiny HTTP server inside the app on `127.0.0.1`, so no hosted service is needed and no `file://` or `data:` navigation restrictions apply (section 8).
- **Shortcuts:** Carbon `RegisterEventHotKey` through the KeyboardShortcuts library. No Accessibility permission is needed. Defaults: ⌃⌥⌘F (start / pause / resume) and ⌃⌥⌘T (terminate).
- **Signing:** a stable self-signed code-signing certificate, already created, stored in GitHub secrets, so Automation grants survive updates. Developer ID signing plus notarization (99 USD per year) is an optional later upgrade.

## 2. Reference: what Focusmo does

Focusmo was used only as a reference. Sources: [Focusmo docs](https://focusmo.app/docs), [App Blocking](https://focusmo.app/docs/projects/app-blocking), [Website Blocking](https://focusmo.app/docs/projects/website-blocking), [macOS Permissions](https://focusmo.app/docs/getting-started/permissions), [Focus Sessions](https://focusmo.app/docs/focus-sessions), [Installation](https://focusmo.app/docs/getting-started/installation).

| Topic | Focusmo | Focus Block |
| --- | --- | --- |
| App blocking | Blocked apps are "quit automatically (or hidden, if it can't be quit)". Already-running blocked apps are closed at session start. The frontmost app is checked every couple of seconds. Finder, Dock, Spotlight, System Settings, and Terminal are never blocked. No special permission is needed. | Same: quit, with hide as the fallback. Same handling of already-running apps and periodic check. Protected apps as in section 7; unlike Focusmo, Terminal is not protected and can be blocked. |
| Website blocking | The active tab is redirected to a block page. It reads and redirects the active tab "via Apple Events", which needs the **Automation** permission for each browser. | Same mechanism, with a block page served locally. |
| Browsers | "Safari, Chrome, Firefox, Edge, Brave, Opera, Vivaldi, and Arc. (Firefox uses a best-effort title-based detection.)" | Safari, Chrome, Edge, and Brave in v1. Firefox is not supported; Arc, Opera, and Vivaldi are not promised (section 8). |
| Site rules | Domains such as `facebook.com`, wildcards `*.example.com`, and category quick-add. Blocklist or whitelist mode. | Domains, with subdomains included by default. No categories or whitelist in v1. |
| Paused sessions | Blocking is active "only while the session timer is actually working", never while paused. | Same. |
| Shortcuts | Global, customizable. The Focus Sessions docs list ⌥⌘F as start / pause (global); the shortcuts feature page lists ⌘⇧T for timer controls. | ⌃⌥⌘F starts, pauses, or resumes. ⌃⌥⌘T terminates. Both configurable. |
| Platform | macOS 14 or later, Apple silicon or Intel, notarized DMG. | macOS 14 or later, universal, self-signed. |

## 3. Scope

### In scope

1. A list of applications to block, chosen from the apps installed on the Mac and stored by bundle ID.
2. A list of websites to block, entered as domains.
3. A countdown timer with a configurable duration (default 25 minutes).
4. Start, pause, resume, and terminate, from global shortcuts and from the menu bar.
5. A menu bar countdown and a Settings window.
6. Spoken announcements when focus mode starts, pauses, resumes, or stops, with a Settings toggle (on by default).
7. The GitHub repository `PaulDaviesC/focus-block` with CI, and a DMG on GitHub Releases for every merge to `main`.
8. Documentation: README, this design, and `docs/release-process.md`.

### Non-goals (out of scope for v1)

These are Focusmo features or common extras that were not requested:

- Tasks and task-manager integrations, calendar and planning.
- Insights, activity tracking, streaks, goals, and statistics.
- Schedules and automatic start times, Pomodoro break cycles, and multiple blocking profiles or workspaces.
- Whitelist ("allow only") modes, category presets, and temporary "allow for 5 minutes" exceptions.
- Do Not Disturb integration, launching or arranging apps, floating timer windows, and reflection notes.
- Strict or lock modes that prevent terminating a session.
- In-app auto-update (Sparkle), Mac App Store distribution, and iCloud sync.
- Blocking inside Firefox, and blocking in apps other than browsers.

## 4. User flow and UI

### First run

1. Paul downloads the DMG from GitHub Releases, drags Focus Block to Applications, and opens it (first launch needs the Gatekeeper step in section 12).
2. Focus Block appears only in the menu bar (no Dock icon). A short welcome window explains the two lists, offers to open Settings, and offers **Launch at Login**, which is off by default.
3. In Settings, Paul adds apps and websites, sets the duration, and optionally changes the shortcuts.
4. The first time a session runs with websites listed, macOS asks "Focus Block wants to control Safari" (and the same for each other browser). Paul clicks Allow.

### Daily use

- **Start:** press ⌃⌥⌘F or choose **Start Focus (25 min)** in the menu bar. The menu bar shows the remaining time, for example `24:13`. Blocked apps that are open are asked to quit. Blocked sites in open browser tabs are redirected. If announcements are on, Focus Block says “Focus mode started”.
- **Pause:** press ⌃⌥⌘F again. The countdown freezes and blocking stops. The menu bar shows a paused marker, for example `⏸ 12:40`. If announcements are on, Focus Block says “Focus mode paused”.
- **Resume:** press ⌃⌥⌘F again. The countdown and blocking continue. If announcements are on, Focus Block says “Focus mode resumed”.
- **Terminate:** press ⌃⌥⌘T or choose **Terminate**. The session ends immediately and blocking stops. If announcements are on, Focus Block says “Focus mode stopped”.
- **Expiry:** when the countdown reaches zero, the session ends, blocking stops, and a notification says the session is finished (if notifications are allowed). If announcements are on, Focus Block says “Focus mode stopped”.

### Menu bar menu

```
Focus · 24:13 remaining          (status line, disabled)
──────────────
Pause                           (Start / Pause / Resume depending on state)
Terminate
──────────────
Settings…
Launch at Login
──────────────
Quit Focus Block
```

The menu bar uses `MenuBarExtra` with the `.menu` style, so clicking it opens this menu.

### Settings window

| Tab | Contents |
| --- | --- |
| General | Session duration in minutes (1 to 240, default 25). Launch at login (off by default). Show notification when a session ends. Announce when focus mode starts, pauses, resumes, or stops (on by default). |
| Apps | List of blocked apps with icon and name. **Add…** opens the Applications folder picker (multiple selection). Remove selected. A note explains that blocked apps are asked to quit during a session. |
| Websites | List of blocked domains. Text field to add a domain or URL (normalized to a host). Remove selected. Status of the Automation permission per installed supported browser, with a button to open System Settings. |
| Shortcuts | Two recorders: **Start / Pause / Resume** and **Terminate**. Reset to defaults. |

**Bringing Settings to the front.** Focus Block is an `LSUIElement` (accessory) app, and accessory apps do not automatically become active when a window opens, so the Settings window can appear behind other windows. When Settings is opened (from the menu, or from the welcome window), the app calls `NSApp.activate()` (macOS 14+) and then `makeKeyAndOrderFront` on the window. The implementation manages Settings with an `NSWindow` hosting the SwiftUI view, which proved more reliable than the SwiftUI `Settings` scene for this accessory app. Activation is cooperative on macOS 14, so the UI test in section 13 checks that the window ends up in front.

Every interactive control in Settings and the menu gets an accessibility identifier, so UI tests can find it.

## 5. Stack and project layout

### Stack choice

| Option | Assessment |
| --- | --- |
| **Native Swift + SwiftUI/AppKit (chosen)** | Direct access to `NSWorkspace`, `NSRunningApplication`, Apple Events, and Carbon hotkeys. Small app, no runtime to bundle. Menu bar UI via `MenuBarExtra` (macOS 13+). |
| Electron or Tauri | Larger downloads. Still needs native helpers or AppleScript for quitting apps and controlling browsers. No benefit for this scope. |
| Script-only (Hammerspoon, Shortcuts) | Quick to prototype, but not a normal installable app with a DMG and settings UI. |

### Project layout

**One build system for the app.** `Focus Block.app` is built only by `xcodebuild` from an Xcode project that XcodeGen generates from a committed `project.yml`; no generated project is committed. XCUITest also needs an app target in an Xcode project ([Stack Overflow discussion](https://stackoverflow.com/questions/66892946/ui-testing-in-swift-package)), so the same project serves UI tests. The core logic is a local Swift package, `FocusCore`, which the app target depends on; its unit tests run with `swift test` without building the app. There is no second, hand-assembled `.app`, so sources, resources, and flags are described once, the app is compiled once per workflow run, and the UI tests run against the same kind of bundle that ships in the DMG.

```
focus-block/
├── Package.swift               # local package: FocusCore library and FocusCoreTests
├── project.yml                 # XcodeGen spec: app target (depends on FocusCore and KeyboardShortcuts),
│                               #   integration test target, UI test target, QuitTestApp target
├── Sources/
│   └── FocusCore/              # pure logic, no AppKit: state machine, timer math, domain matching, settings model
├── App/
│   ├── FocusMac/               # AppKit/SwiftUI adapters: menu bar, settings UI, app blocker, browser blocker, block page server, hotkeys
│   └── FocusBlockApp/          # @main entry point
├── Resources/
│   ├── Info.plist              # LSUIElement = true, bundle ID, versions, NSAppleEventsUsageDescription
│   └── blocked.html            # block page served on 127.0.0.1
├── Tests/
│   ├── FocusCoreTests/         # unit tests (swift test)
│   ├── FocusIntegrationTests/  # controller + persistence, quit enforcement against a disposable test app, browser adapter against a fake
│   └── FocusBlockUITests/      # XCUITest
├── TestSupport/
│   └── QuitTestApp/            # tiny disposable AppKit app used by the quit integration test
├── scripts/
│   ├── build-app.sh            # xcodegen, xcodebuild -scheme "Focus Block" (universal Release), stamp version, sign inside-out
│   ├── make-dmg.sh             # hdiutil create DMG with Applications symlink
│   ├── import-signing-cert.sh  # create temporary keychain and import a .p12 (CI only)
│   └── smoke-test.sh           # mount DMG, copy app elsewhere, verify architecture, signature, and launch
├── .github/workflows/
│   ├── ci.yml
│   └── release.yml
├── README.md
└── docs/
    ├── technical-design.md
    └── release-process.md
```

**Info.plist.** The app target sets `INFOPLIST_FILE = Resources/Info.plist`, so Xcode copies it to `Focus Block.app/Contents/Info.plist`. The plist is not embedded in the executable (embedding it in the Mach-O `__TEXT,__info_plist` section is for standalone command-line tools). After the build and before signing, `build-app.sh` stamps `CFBundleShortVersionString` and `CFBundleVersion` in `Contents/Info.plist` with `PlistBuddy` when a version is given (release builds).

**Resource bundles.** KeyboardShortcuts ships localizations (`Sources/KeyboardShortcuts/Localization/*.lproj`), so it builds a resource bundle, `KeyboardShortcuts_KeyboardShortcuts.bundle` ([Package.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Package.swift)). SwiftPM's generated `Bundle.module` accessor looks for the bundle next to the executable and, on some toolchains, at an absolute path inside the build directory, which can crash an app on another Mac if the bundle is missing ([Bundle.module crashes your Mac app on every machine but yours](https://arazioformac.com/notes/bundle-module-crashes-outside-your-mac)). Xcode places Swift package resource bundles in `Contents/Resources`, where `Bundle.module` finds them. The smoke test (section 13) checks that the bundle is there, copies the app outside the build tree, and launches it.

**Signing order.** `build-app.sh` signs inside-out: any nested code or bundles in `Contents/` (for example frameworks or resource bundles that contain code) are signed first, then `Focus Block.app` is signed without `--deep`. The result is verified with `codesign --verify --deep --strict --verbose=2`. The same script signs ad-hoc for the pre-merge test DMG and with the certificate for releases; only the identity differs.

### Platform targets

- **Minimum macOS 14 (Sonoma).** `MenuBarExtra` needs macOS 13 ([Apple docs](https://developer.apple.com/documentation/swiftui/menubarextra)), and Focusmo also requires macOS 14. macOS 14 stopped receiving updates on 14 September 2026, while macOS 15, 26, and 27 are still serviced ([endoflife.date](https://endoflife.date/macos)).
- **Architectures:** universal (`arm64` and `x86_64`) in every build, including the pre-merge test DMG, because Paul's Mac architecture is not known. `build-app.sh` passes `-destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO` to `xcodebuild`, and `smoke-test.sh` always checks both architectures.
- **Toolchain:** Xcode 26 or later with Swift 6.2 or later, because KeyboardShortcuts 3.1.0 declares `// swift-tools-version:6.2` ([Package.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Package.swift)). The `macos-26` runner provides this. XcodeGen is installed on the runner with Homebrew if it is not already present.
- **Where builds run:** development happens without a local Mac, so builds and automated tests run on GitHub Actions macOS runners. The core logic lives in `FocusCore` with injected clock and blocker protocols, so it is unit-testable without UI, browsers, or permissions. Behavior that needs a real desktop and user permissions (browser redirection, Gatekeeper) is validated on a macOS runner where possible and checked by Paul on his Mac with a short checklist.

## 6. Session state machine

### States

| State | Timer | Blocking |
| --- | --- | --- |
| `idle` | Not running | Off |
| `running` | Counting down | On |
| `paused` | Frozen, remaining time kept | Off |

### Transitions

| From | Event | To | Effect |
| --- | --- | --- | --- |
| idle | Start (shortcut or menu) | running | Deadline = now + duration. Enforce blocking. Announce “Focus mode started”. |
| running | Pause (shortcut or menu) | paused | Store remaining time. Lift blocking. Announce “Focus mode paused”. |
| paused | Resume (shortcut or menu) | running | Deadline = now + stored remaining. Enforce blocking again. Announce “Focus mode resumed”. |
| running or paused | Terminate (shortcut or menu) | idle | Clear session. Lift blocking. Announce “Focus mode stopped”. |
| running | Countdown reaches zero | idle | Clear session. Lift blocking. Notify. Announce “Focus mode stopped”. |
| idle | Pause, Resume, or Terminate | idle | Ignored. No announcement. |

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Running: Start (⌃⌥⌘F / menu)
    Running --> Paused: Pause (⌃⌥⌘F / menu)
    Paused --> Running: Resume (⌃⌥⌘F / menu)
    Running --> Idle: Terminate (⌃⌥⌘T / menu)
    Paused --> Idle: Terminate (⌃⌥⌘T / menu)
    Running --> Idle: Timer expires
```

### Shortcut mapping

| Shortcut (default) | Idle | Running | Paused |
| --- | --- | --- | --- |
| ⌃⌥⌘F | Start | Pause | Resume |
| ⌃⌥⌘T | No effect | Terminate | Terminate |

Both are configurable in Settings.

**Why these defaults.** The earlier candidates ⌥⌘F and ⌥⌘⇧F conflict with Focusmo's ⌥⌘F (start / pause) and with in-app Find commands: ⌘F is Find, and some apps use ⌥⌘F for Find or Find and Replace. Adding Control gives combinations that are rarely assigned. Apple's list of default macOS shortcuts ([Mac keyboard shortcuts](https://support.apple.com/en-us/102650)) contains only these Control-Option-Command shortcuts: Control-Option-Command-8 (invert colors), Control-Option-Command-Comma and -Period (contrast), and Control-Option-Command-Power (quit all apps and shut down). None uses F or T. Focusmo's documented defaults (⌥⌘F, ⌘⇧Space, ⌘⇧T, ⌘⇧A, ⌘⇧B) do not use Control-Option-Command either. Third-party apps can still assign these combinations, so both shortcuts stay configurable, and the recorder warns about shortcuts already used by the system. "No known conflicts" means none found in these sources, not a guarantee for every installed app.

### Timer implementation

- While running, the session keeps a **deadline** on the monotonic clock `mach_continuous_time` (converted to seconds with `mach_timebase_info`), which keeps counting during sleep and is not affected by changes to the system clock. While paused, it keeps **remaining seconds**. Remaining time is always computed as `deadline - now`, never by decrementing a counter, so missed ticks, sleep, and UI stalls cannot cause drift.
- A 1-second UI timer only refreshes the menu bar label. Expiry is also driven by a one-shot timer scheduled for the deadline, and is re-checked on `NSWorkspace.didWakeNotification` and when the app becomes active.
- **App Nap:** a menu bar app with no visible windows can be put into App Nap, which delays timers. While a session is running or paused, Focus Block holds a `ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason:)` token, and ends it when the session ends. This option prevents App Nap but still lets the Mac sleep when idle ([Prevent App Nap Programmatically](https://lapcatsoftware.com/articles/prevent-app-nap.html), [ActivityOptions](https://developer.apple.com/documentation/foundation/processinfo/activityoptions)). Because remaining time is deadline-based, a delayed tick can only delay the display or the end action, never lengthen the session's counted time; the browser and app checks also run on activation events, not only on timers.
- **Sleep:** `mach_continuous_time` keeps counting while the Mac sleeps, so a session whose deadline passed during sleep ends on wake. This matches "25 minutes" as real time.
- **Clock changes:** changing the system clock (manually or by network time sync) does not affect a running session, because the monotonic deadline is the only source of truth while Focus Block is running.
- **Restore after relaunch:** the saved session also stores the boot session identifier from the `kern.bootsessionuuid` sysctl, which is a new UUID on every boot, and a wall-clock deadline as a fallback. On relaunch, if the saved identifier equals the current one (same boot), the monotonic deadline is still valid and is used. If it differs (the Mac was restarted), the monotonic clock has restarted, so the wall-clock deadline is used instead. Comparing monotonic values alone cannot detect a restart, because the new boot's counter can already be past a saved value. Across a restart, a clock change can therefore still shift the restored session; this is accepted as rare.
- **Quit or crash:** the session is saved (state, monotonic deadline or remaining time, wall-clock deadline, boot session identifier) whenever it changes. On relaunch, a running session whose deadline has not passed resumes with blocking on; an expired one is discarded; a paused one stays paused. Restore does not announce. Quitting Focus Block stops enforcement while it is not running, because nothing else enforces the rules. This is a personal focus aid, not a lock.

### Spoken announcements

- Announcements are a separate feature from the timer and blocking. `SessionController` is still the only state changer, so the shortcut and the menu produce the same phrases.
- Phrases: “Focus mode started”, “Focus mode paused”, “Focus mode resumed”, “Focus mode stopped”. Terminate and timer expiry both use “Focus mode stopped”.
- Speech uses the built-in offline `AVSpeechSynthesizer`. No network and no extra permission. If speech cannot start, a short system chime plays. If both fail, the session still changes state.
- A new announcement keeps only the latest phrase. Speech is stopped even if `AVSpeechSynthesizer.isSpeaking` is still false just after `speak()`. If a stale utterance still starts, it is stopped immediately and the latest phrase is spoken, so rapid toggles do not queue a backlog.
- Restore after relaunch, ticks that do not change phase, and no-op actions are silent.
- **Settings → General** has **Announce when focus mode starts, pauses, resumes, or stops**, on by default. Turning it off stops any current speech.
- Settings JSON that predates this field still loads: missing `announceSessionChanges` defaults to on, and the rest of the saved settings are kept.
- Automated tests, UI tests, and the smoke test do not speak.

### Global shortcuts without Accessibility permission

- Carbon's `RegisterEventHotKey` registers system-wide hotkeys without Accessibility or Input Monitoring permission. The KeyboardShortcuts library is "a low-level wrapper around Carbon's hotkey registration" (`HotKey.swift` imports `Carbon.HIToolbox`), requires macOS 10.15+, is at version 3.1.0, and describes itself as fully sandboxed and Mac App Store compatible ([KeyboardShortcuts readme](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/readme.md), [HotKey.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/HotKey.swift)). It provides the SwiftUI `Recorder` for user-configurable shortcuts.
- `NSEvent.addGlobalMonitorForEvents` is **not** used, because global key monitoring requires Accessibility or Input Monitoring permission.
- Known limitation: Carbon allows one registration per key combination, and a shortcut already taken by another app may not fire.

## 7. App blocking

### Picking and identifying apps

- **Add…** opens an `NSOpenPanel` starting in `/Applications`, limited to `.app` bundles, with multiple selection. Apps in `/Applications`, `/System/Applications`, and `~/Applications` can be chosen.
- Each entry stores the **bundle identifier** (for example `com.tinyspeck.slackmacgap`) plus the display name and path for showing it. Matching uses the bundle ID, so moving or updating the app does not break the rule.
- Safari "Add to Dock" web apps have their own bundle IDs, so they can be blocked like apps (Focusmo lists them too).

### Enforcement: quit, with hide as fallback

Blocked apps are **quit**. The sequence for each blocked running app, identified by process ID:

1. Send one normal quit request with `NSRunningApplication.terminate()`, which behaves like ⌘Q ([Apple docs](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate())). The app can save state or show a save dialog.
2. Record that this process ID has been asked to quit. The same process is never sent a second quit request, so an app waiting on a save dialog is not hammered.
3. If `terminate()` returns `false` and the process is still running, the quit request was refused, so the app is hidden immediately. Otherwise, after a grace period of about 3 seconds, if the process is still running, hide it with `NSRunningApplication.hide()` ([Apple docs](https://developer.apple.com/documentation/appkit/nsrunningapplication/hide())). If the user later activates that still-running app, it is hidden again, but not asked to quit again.
4. If the user quits the app and opens it again, the new process has a new process ID and is asked to quit once.

`forceTerminate()` is never used. There is no hide/quit setting.

Trade-off: quitting is stronger than hiding, but an app with unsaved changes may show a save dialog instead of quitting; in that case it stays open, hidden, until the user deals with the dialog. This matches Focusmo, which quits and falls back to hiding.

### Enforcement triggers

- When a session starts or resumes, scan `NSWorkspace.shared.runningApplications` and act on blocked ones.
- While running, react to `NSWorkspace.didLaunchApplicationNotification` and `NSWorkspace.didActivateApplicationNotification`, and re-check every 2 seconds as a safety net.
- When paused, terminated, or expired, stop enforcing and clear the record of processes asked to quit. Hidden apps are not unhidden automatically.
- **List changes during a session:** adding an app to the list while a session is running applies immediately (the next scan, within about 2 seconds, acts on it). Removing an app stops enforcement for it; it is not reopened or unhidden.

### Protected apps

Never blocked, even if added: Finder (`com.apple.finder`), Dock (`com.apple.dock`), System Settings (`com.apple.systempreferences`), Spotlight (`com.apple.Spotlight`), SystemUIServer (`com.apple.systemuiserver`), loginwindow (`com.apple.loginwindow`), and Focus Block itself (`com.pauldaviesc.focusblock`). Terminal (`com.apple.Terminal`) is **not** protected: unlike Focusmo, Focus Block lets Paul block it, because it is an ordinary user app and quitting it is a normal quit request. The Settings UI rejects these when adding, and the blocker ignores them as a second guard. Browsers can be added to the app list, but usually websites are blocked instead so other sites stay usable.

## 8. Website blocking

### Options compared

| Approach | How it works | Browsers | Permissions / account | Assessment |
| --- | --- | --- | --- | --- |
| **Apple Events (AppleScript) per browser** | Poll the active tab URL of each window of each running supported browser about once per second; if it matches, set the tab's URL to the block page. | Safari, Chrome, Edge, Brave. Not Firefox. | Automation permission per browser. No paid account. The app is not sandboxed. | **Chosen.** Same approach Focusmo documents. Simple, no system changes. |
| Accessibility reading of the address bar | Read the address bar text through the Accessibility API and redirect with simulated input or Apple Events. | Can reach Firefox and others. | Accessibility permission. Fragile: depends on each browser's UI layout and language. | Fallback only, not for v1. |
| `/etc/hosts` with a privileged helper | Map blocked domains to 127.0.0.1. | All browsers and apps. | Administrator password to install a helper. DNS-over-HTTPS and cached DNS can bypass it; system-wide side effects. | Rejected for v1: more privilege and more risk than needed. |
| Network Extension content filter | System extension filters connections. | All apps. | Needs the Network Extension entitlement with a Developer ID provisioning profile for apps distributed outside the App Store ([Apple docs](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension)), so a paid Apple Developer account. | Rejected: requires paid account and is complex. |
| Browser extensions | Each browser runs an extension that blocks sites. | Each browser needs its own extension and store listing. | Separate distribution per browser. | Rejected: several codebases and installs. |

### Supported browsers

- **Supported in v1:** Safari (`com.apple.Safari`), Google Chrome (`com.google.Chrome`), Microsoft Edge (`com.microsoft.edgemac`), Brave (`com.brave.Browser`). Edge and Brave use the Chromium scripting model. Safari and Chrome were validated on macOS during the v1 build. Edge and Brave were not installed in that environment, so their dictionaries were not exercised live.
- **Not supported in v1:** Firefox. Firefox is "essentially not AppleScript scriptable" beyond basic commands; reading its URL needs GUI scripting through the Accessibility API ([Ask Different](https://apple.stackexchange.com/questions/404841/get-url-of-opened-firefox-tabs-from-terminal)). Focusmo itself calls Firefox support "best-effort title-based detection".
- **Not promised:** Arc has an AppleScript dictionary ([joschua.io](https://joschua.io/posts/2023/05/24/automating-arc-applescript)), but reading and setting the active tab URL is unverified. Opera and Vivaldi are Chromium-based and may work with the Chrome-style dictionary, but this is unverified. They are not listed as supported unless validation shows they work.

### Browser scripting rules

- **Never launch a browser.** A `tell application` statement launches the target if it is not running. Before any event is sent, check `NSRunningApplication.runningApplications(withBundleIdentifier:)`, and skip browsers that are not running. Also check that the browser has finished launching. Because the browser could quit between that check and the event (a race), every script is also wrapped in `if application id "<bundle id>" is running then … end if`, which checks without launching, so a closed browser is never started.
- **Never address a window with no tabs.** Only iterate windows the browser reports, skip windows whose tab count is 0, and read the active tab only when it exists. Errors from a window closing mid-check are caught and ignored for that cycle.
- **Do not block the UI.** Apple Events are sent from a dedicated serial background queue, never the main thread. Each event uses a short timeout (about 2 seconds, `with timeout` or the equivalent send timeout) so a hung browser cannot stall enforcement. Results are applied back on the main actor only for status display.
- **In-process events.** Use `NSAppleScript` in process, not a spawned `osascript`, so the Automation permission belongs to Focus Block. `NSAppleScript` instances are not safe to use from different threads, so each script object is created, compiled, and executed only on the dedicated serial queue, and is never shared with another thread.
- **Dictionary differences.** Safari reads the active tab as `current tab of window` (and its URL as `URL of current tab of window`). Chromium browsers (Chrome, Edge, Brave) use `active tab of window` (and `URL of active tab of window`). Each browser adapter uses its own wording; the exact terms for Edge and Brave are confirmed during validation.
- **AppleScript field separator.** Scripts that return window index and URL must not use the AppleScript constant `tab` inside a `tell application` block. In that context `tab` is the browser's tab class, so the returned text contains the letters `tab` and cannot be parsed. The implementation uses `ASCII character 9` instead. This was found during validation on macOS.
- **Permission checks without prompting.** `AEDeterminePermissionToAutomateTarget` (macOS 10.14+) can check or request Automation permission for a target ([Apple docs](https://developer.apple.com/documentation/coreservices/3025784-aedeterminepermissiontoautomatet)). Settings uses it with `askUserIfNeeded = false` to show each browser's status. The call is synchronous IPC to the permission daemon and can block, so it runs off the main thread. It returns `procNotFound` (`-600`) when the target browser is not running, even when the target is addressed by bundle ID; that result is shown as a separate status, "Open the browser to check", not as "Denied". Statuses are therefore: Allowed, Denied, Not decided yet, and Open the browser to check. If permission is denied (`errAEEventNotPermitted`), that browser is skipped so the user is not repeatedly prompted. On later polls the app re-checks Automation status without prompting; once permission is no longer denied, blocking resumes without relaunching Focus Block.
- **Which tabs:** the active tab of every window of each running supported browser, so a blocked site in a second window is also caught. Only the active tab of each window is checked; background tabs are checked when they become active.

### Block page

Options for the page a blocked tab is redirected to:

| Option | Problem |
| --- | --- |
| `file://` URL to `blocked.html` inside the app bundle | Behavior when set through AppleScript is unverified, the path contains spaces and may change if the app moves, and local-file access rules differ between browsers and private windows. |
| `data:` URL | Browsers block top-level navigation to `data:` URLs: Chrome since version 60 and Safari since version 14 ([caniuse](https://caniuse.com/mdn-http_data-url_top_level_navigation_blocked)). |
| Hosted web page | Needs a hosted dependency and network access. |
| **Local HTTP server on `127.0.0.1` (chosen)** | Plain `http://` navigation, which every browser supports, including private windows. No hosted dependency. |

Design:

- Focus Block runs a minimal HTTP server (Network framework `NWListener`) bound only to the loopback address `127.0.0.1`. An `NWListener` created with `NWListener(using: .tcp, on: port)` listens on all interfaces, so the listener is configured explicitly: `NWParameters.tcp` with `requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)` and `acceptLocalOnly = true`, then `NWListener(using: parameters)` without `on:`. The port is assigned by the system; once the listener is `.ready`, the app reads `listener.port` and builds the block page URL from it. No fixed port or fallback list is needed, because the app itself creates the redirect URL.
- It serves `blocked.html` for any path, with "Blocked during focus" and no external resources. It ignores request contents beyond reading the request line, and logs nothing about requests.
- The redirect target is `http://127.0.0.1:<port>/blocked`, using the port the listener was given. The blocker never treats its own block page as a blocked site, so there is no redirect loop.
- The listener runs only while a session is running and stops when the session pauses or ends. A blocked tab left on the block page keeps showing it; if the user reloads that tab after the session pauses or ends, the browser shows a connection-refused error page, because the server has stopped. This is accepted for v1.
- Binding to loopback only means other devices cannot reach it. macOS may show a local network prompt only for non-loopback listeners; loopback-only behavior is confirmed during validation.
- Fallback if the listener cannot start: redirect to `about:blank`, which always works but shows no message.

### Other rules

- **Polling:** about once per second while running, and only for browsers that are running. Redirect latency is therefore up to about one second.
- **List changes during a session:** adding or removing a website while a session is running applies from the next poll (within about one second).
- **Domain matching:** input is normalized (lowercase, strip scheme, path, port, leading `www.`). A rule `example.com` matches `example.com` and any subdomain (`m.example.com`). A rule does not match lookalikes such as `notexample.com` or `example.com.evil.net`. Optional `*.example.com` syntax is accepted and treated the same way. Path-specific rules are out of scope. Internationalized domains are compared in punycode form.
- **Private windows:** Chrome exposes incognito windows to AppleScript, with a window `mode` of `"incognito"` ([example](https://exchangetuts.com/how-to-check-is-chrome-is-running-in-incognito-mode-using-applescript-1764092106102485)). Whether the active tab URL of incognito windows can be read and changed, and how Safari private windows behave, is **unverified** and is checked during validation on macOS. The result is documented in the README.
- **Permissions:** macOS shows the Automation prompt the first time Focus Block talks to each browser. If denied, website blocking does not work in that browser; Settings shows the status and links to System Settings → Privacy & Security → Automation.
- **Limitations:** only browser tabs are covered, not links opened inside other apps; background tabs are redirected when they become active; unsupported browsers are not blocked; quitting Focus Block stops blocking.
- **Privacy:** URLs are read into memory, compared, and discarded. They are never logged, stored, or sent anywhere. Logs record only events such as "redirected a tab in Safari", never the site.

## 9. Architecture

```mermaid
flowchart LR
    HK[Global shortcuts<br/>KeyboardShortcuts / Carbon] --> SC[SessionController]
    MB[Menu bar<br/>MenuBarExtra] --> SC
    SC --> SM[Session state machine<br/>FocusCore]
    SC --> AN[Announcer<br/>AVSpeechSynthesizer]
    SM --> TM[Deadline timer<br/>injected clock]
    SM --> ST[(Saved session<br/>UserDefaults)]
    SM -- running? --> AB[App blocker<br/>NSWorkspace, quit then hide]
    SM -- running? --> WB[Website blocker<br/>Apple Events, background queue]
    SM -- running? --> BP[Block page server<br/>127.0.0.1]
    SET[Settings window] --> CFG[(Settings<br/>lists, duration, shortcuts)]
    CFG --> AB
    CFG --> WB
    CFG --> HK
    AB --> APPS[Blocked apps<br/>quit request, hide if refused]
    WB --> BR[Safari / Chromium tabs<br/>redirect to block page]
    BR --> BP
```

- `SessionController` is the only component that changes state. It receives events from shortcuts and the menu, drives the state machine, persists the session, turns enforcement, the block page server, and the App Nap activity on or off, and announces real phase changes when that setting is on.
- Blockers sit behind protocols (`AppBlocking`, `WebsiteBlocking`), so `FocusCore` tests use fakes.
- The clock is injected (`Clock` protocol) so tests can simulate sleep, expiry, and clock changes.
- Persistence sits behind a `SessionStore` / `SettingsStore` protocol backed by a `UserDefaults` suite, so tests use an isolated suite.

## 10. Persistence, permissions, privacy

### Persistence

- Settings (duration, app list, website list, notification preference, announcement preference) in `UserDefaults`. Launch at login is not stored in `UserDefaults`; its state is read from `SMAppService.mainApp.status`. Older saved settings without `announceSessionChanges` load with announcements on.
- Shortcuts stored by KeyboardShortcuts in `UserDefaults`.
- Active session (state, monotonic deadline or remaining time, wall-clock deadline, boot session identifier) in `UserDefaults`, written on every transition.
- No database is needed.

### Permissions onboarding

| Permission | Needed for | When |
| --- | --- | --- |
| Automation, per browser | Website blocking | First session with websites listed, for each running supported browser. |
| Notifications (optional) | "Session finished" notice | First launch or first expiry. The app works without it. |
| Speech | Spoken focus-mode announcements | Built-in offline `AVSpeechSynthesizer`. No extra permission. |
| Accessibility | Not needed | Never requested. |
| Administrator password | Not needed | Never requested. |

Launch at login uses `SMAppService.mainApp` (macOS 13+) and is optional, **off by default**. The app never registers itself on launch; it registers only when Paul turns the option on in the welcome window, the menu, or Settings. It is never registered when the app is launched with test arguments, so smoke tests and UI tests do not add Login Items. The toggle shows `SMAppService.mainApp.status == .enabled`, so it stays correct if the item is changed in System Settings → General → Login Items.

### Privacy

- No outbound network access, no analytics, no accounts. The block page server accepts only loopback connections.
- Browsing URLs are never logged or stored.
- All data stays on the Mac.

## 11. Build and release

### Existing template

The Android release process in [Blank Screen's docs/release-process.md](https://github.com/PaulDaviesC/blank-screen/blob/main/docs/release-process.md) is the template:

- `release.yml` runs on push to `main` with `paths-ignore: ['docs/**', '**/*.md']`, and on `workflow_dispatch` with an optional `version_name`.
- It fails if signing secrets are missing, runs tests, builds signed artifacts, verifies signatures, writes `SHA256SUMS.txt`, and publishes a GitHub Release tagged `v<version>`.
- Automatic version `1.0.<run number>`.

### Lean CI for a private repository

`PaulDaviesC/focus-block` is private, and macOS runner minutes are billed for private repositories (see below). The workflows avoid duplicate work:

- **Pull requests:** `ci.yml` runs on `pull_request` only. It does not run on pushes to `main`, because the release workflow runs the same tests there.
- **Superseded runs:** PR runs use a concurrency group per pull request with `cancel-in-progress: true`, so a new push cancels the older run.
- **Docs-only changes:** both workflows use `paths-ignore: ['docs/**', '**/*.md']`.
- **Release:** `release.yml` runs on push to `main` and on manual dispatch, runs all automated tests, and publishes only if they pass. Its concurrency group does not cancel running releases.

| Workflow | Trigger | Runner | Steps |
| --- | --- | --- | --- |
| `ci.yml` | Pull requests, except docs-only | `macos-26` | Unit tests (`swift test` for `FocusCore`); build a universal, ad-hoc signed `Focus Block.app` with `build-app.sh`; integration and UI tests (`xcodebuild test`); create the DMG; packaging and launch smoke test; check the certificate signing path with a throwaway self-signed certificate generated on the runner. Read-only permissions, no signing secrets. |
| `release.yml` | Push to `main` ignoring docs; manual `workflow_dispatch` with optional `version_name`, only on `main` | `macos-26` | Check signing secrets exist; unit tests; compute version; import the signing certificate into a temporary keychain; build universal `Focus Block.app` with `build-app.sh`, stamp the version, and sign it with the certificate; verify signature and designated requirement; integration and UI tests; create the DMG; smoke test; write `SHA256SUMS.txt`; publish GitHub Release `v<version>`; delete the temporary keychain. |

The pull request CI run uploads a universal, ad-hoc signed DMG as a workflow artifact, so the app can be installed and tested on any Mac before merge. CI has no signing secrets. To still test the signing path before merge, `ci.yml` generates a throwaway self-signed code-signing certificate on the runner, imports it with `import-signing-cert.sh`, signs a copy of the app with it, and checks that verification passes and the designated requirement uses `certificate leaf`. The throwaway certificate is discarded and is not used for the uploaded DMG. The certificate-signed DMG is published by the release workflow after merge to `main`.

Release assets: `FocusBlock-v<version>.dmg` and `SHA256SUMS.txt`.

### Runners and cost

- Current labels: `macos-26` (arm64, also `macos-latest`), `macos-26-intel` (x64), `macos-15`, `macos-15-intel` ([actions/runner-images](https://github.com/actions/runner-images), [GitHub changelog, 26 Feb 2026](https://github.blog/changelog/2026-02-26-macos-26-is-now-generally-available-for-github-hosted-runners/)). Pin `macos-26` rather than `macos-latest` to avoid surprise image migrations.
- Standard GitHub-hosted runners are free in public repositories. In private repositories, standard macOS runners cost 0.062 USD per minute, deducted from the plan's included usage ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), [runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)).
- Cost control: one job per workflow run where practical, so fixed setup time is paid once; cancel superseded PR runs; skip docs-only changes; keep UI tests small (section 13).

### Versioning

Same as the template: automatic `1.0.<run number>`, optional manual `version_name` that must be newer than existing versions. `CFBundleShortVersionString` gets the version name and `CFBundleVersion` gets an increasing build number.

## 12. Signing and installation

### Why signing matters

macOS ties privacy permissions (including Automation) to the app's **designated requirement**. An ad-hoc signature (`codesign --sign -`) pins it to the binary's cdhash, which changes on every build, so permissions are lost after each update. Signing with a certificate, even a self-signed one, pins it to the certificate instead, so grants survive updates ([Nick Liu, "TCC pins your Accessibility grant to a cdhash"](https://www.nick-liu.com/posts/tcc-cdhash-trap/)).

### Options

| Option | Cost | First launch | Updates | Notes |
| --- | --- | --- | --- | --- |
| Ad-hoc signed | Free | Gatekeeper override | Automation permission likely needs re-granting after each update | Used only for PR test builds. |
| **Stable self-signed certificate (chosen)** | Free | Gatekeeper override (see below) | Same certificate keeps the designated requirement stable, so Automation grants persist | Certificate already created. |
| Developer ID + notarization | Apple Developer Program, 99 USD per membership year ([Apple](https://developer.apple.com/programs/enroll/)) | Normal "downloaded from the internet" confirmation, no override | Smooth | Optional later upgrade; permissions may need re-granting once when the signing identity changes. |

### Self-signed certificate handling

- A self-signed code-signing certificate (CN "Focus Block Self-Signed", valid until December 2036) has been created and exported as a password-protected `.p12` in the legacy PKCS#12 format, which macOS `security import` can read.
- It is stored in GitHub Actions secrets `MACOS_SIGNING_CERT_P12_BASE64` and `MACOS_SIGNING_CERT_PASSWORD`. It is never committed.
- A backup of the certificate and its password is kept outside the repository by the owner. GitHub secrets are write-only and are not a backup. If the certificate is lost and replaced, the designated requirement changes and Automation permission must be granted again.

### Signing on the CI keychain

`import-signing-cert.sh` does the following, and fails the job on any error:

1. Decode the `.p12` into a temporary file readable only by the job user.
2. Create a temporary keychain with a random password, unlock it, and add it to the user keychain search list.
3. `security import <p12> -k <keychain> -P "$MACOS_SIGNING_CERT_PASSWORD" -T /usr/bin/codesign`.
4. `security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k <keychain password> <keychain>`, so `codesign` can use the private key without a prompt. Without this, CI signing can fail with `errSecInternalComponent`.
5. Find the identity with `security find-identity -p codesigning <keychain>` **without** `-v`, because a self-signed certificate is not trusted and `-v` hides it.
6. Sign inside-out: sign any nested code or bundles first, then `codesign --force --sign "Focus Block Self-Signed" --keychain <keychain> --identifier com.pauldaviesc.focusblock "Focus Block.app"` without `--deep`, and without `--timestamp` (a trusted timestamp is not needed for a self-signed certificate). Hardened runtime is not enabled, so no Apple Events entitlement is needed.
7. Verify: `codesign --verify --deep --strict --verbose=2`, and `codesign -d -r-` must show a designated requirement containing `identifier "com.pauldaviesc.focusblock"` and `certificate leaf`, not `cdhash`.
8. Always delete the temporary keychain and decoded `.p12`, even if the job fails.

### First launch (Gatekeeper)

A self-signed app is not notarized. Apple's steps ([Safely open apps on your Mac](https://support.apple.com/102445)):

1. Try to open Focus Block; macOS says it cannot verify the developer.
2. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. Confirm **Open** in the prompt that reappears.

The app is then saved as an exception. Because each downloaded update is a new quarantined file, this step may be needed again after each update; whether macOS asks again for an app signed with the same self-signed certificate is **unverified** and will be checked with the first two releases. Developer ID plus notarization avoids this.

### Installing and updating

1. Download `FocusBlock-v<version>.dmg` from GitHub Releases (optionally check it against `SHA256SUMS.txt`).
2. Open the DMG and drag Focus Block to Applications, replacing the old version.
3. Launch it. Settings and lists are kept.

## 13. Test plan

Unit tests are required. Integration and UI tests are added where they give real coverage, while keeping CI time reasonable.

### Unit tests (`FocusCoreTests`, `swift test`)

- State machine: every transition in the table in section 6, including ignored events.
- Timer: remaining time from the monotonic deadline; pause keeps remaining; resume sets a new deadline; expiry; expiry during simulated sleep; system clock moved forward and backward while running does not change the session.
- Restore after relaunch: running not expired, running expired, paused; same boot session identifier uses the monotonic deadline; different identifier (restart) uses the wall-clock deadline.
- Domain matching: exact host, subdomains, `www.`, uppercase, URLs with scheme and path, lookalikes (`notexample.com`, `example.com.evil.net`), internationalized domains, invalid input.
- Domain input normalization for the Settings field.
- Settings model: duplicates, protected apps rejected.
- Shortcut mapping: toggle behavior per state.
- Quit policy: one quit request per process ID, hide after the grace period, hide immediately when the quit request is refused, new process gets a new request (with a fake process table and clock).
- Announcements: phrases for start, pause, resume, terminate, and expiry; no announcement for no-op actions or restore; setting off suppresses announcements; turning the setting off stops current speech; legacy settings JSON without `announceSessionChanges` keeps saved values and defaults announcements to on.

### Integration tests (`FocusIntegrationTests`, `xcodebuild test`)

- **Session controller with persistence:** run start, pause, resume, terminate, and expiry through `SessionController` with an isolated `UserDefaults` suite (unique name per test, removed afterwards), then create a new controller from the same suite to check restore after relaunch. Also check that blockers and the block page server are turned on only while running. Restore stays silent; later resume and terminate still announce. Legacy settings JSON loads without resetting saved values.
- **Speech announcer:** a fake speech engine records phrases without speaking. Rapid announcements replace the current utterance. If speech cannot start, a chime plays and the session still changes state. `LiveSpeechSynthesizer` is tested with scripted playback that ignores stop until start. Rapid announcements cut the first phrase and then speak the latest. A single announcement is not swallowed.
- **Real app quit:** build and launch a tiny disposable AppKit app (`TestSupport/QuitTestApp`) that has its own bundle ID. One variant quits on request; another ignores quit requests (like an app showing a save dialog). The test checks that the first variant exits after one quit request, and that the second stays running, receives only one quit request, and is hidden after the grace period (or immediately if it refuses the request). The test app is terminated by the test at the end. Protected apps are never touched.
- **Block page server:** start the loopback server (system-assigned port), request `/blocked` with `URLSession`, check status 200 and the page content, check it is not reachable on a non-loopback address, and check it stops when the session pauses.
- **Browser adapter against a fake:** the browser blocker is tested with a fake scripting layer that records commands, to check that non-running browsers are skipped, every script contains the `is running` guard, Safari and Chromium adapters use their own tab wording, windows with no tabs are skipped, blocked URLs produce a redirect to the block page, allowed URLs do not, and the block page itself is not redirected. Real browsers are covered by validation on macOS and the manual checklist, because CI runners have no granted Automation permission.

### Packaging, DMG, and launch smoke tests (`scripts/smoke-test.sh`)

- The `.app` exists, `Contents/Info.plist` has `LSUIElement = true`, the bundle ID `com.pauldaviesc.focusblock`, and the expected versions; the binary contains both `arm64` and `x86_64` (`lipo -archs`).
- Resource bundles (KeyboardShortcuts) are inside `Contents/Resources`.
- `codesign --verify --deep --strict --verbose=2` passes; release builds show the certificate-based designated requirement.
- Mount the DMG, check it contains the app and an Applications symlink, copy the app to a temporary directory, unmount.
- Launch the copied app with test arguments (so it does not register a login item and does not speak), wait a few seconds, check the process is still running, then quit it. This catches missing resource bundles and launch crashes.

### UI tests (`FocusBlockUITests`, XCUITest)

The UI tests run with `xcodebuild test` against the app built by the same Xcode project that produces the shipped app.

UI tests launch the app with launch arguments that use an isolated `UserDefaults` suite, disable real enforcement, prevent login-item registration, and mute speech, so tests do not quit apps, control browsers, add Login Items, or speak on the runner. Global shortcuts are not sent by UI tests, because synthesizing global hotkeys is unreliable on CI; shortcut behavior is covered by unit tests and the manual checklist.

Driving a `MenuBarExtra` menu of an `LSUIElement` app from XCUITest can be flaky on a headless runner. Settings tests therefore do not depend on it: the launch argument `--ui-testing-open-settings` opens the Settings window at launch. A separate menu bar test checks the status item and its menu, and if the runner cannot reach status items, it is skipped with a clear message in the log rather than failing the run; the menu is then covered by the manual checklist.

- Menu bar item exists; its menu shows Start when idle.
- Start from the menu changes the status to running and shows a countdown; the status item title itself shows an `mm:ss` countdown. Pause shows the paused marker on the status item. Resume and Terminate change the status as expected. If XCUITest cannot activate later menu items after the status item title changes, the Debug UI-test build accepts a local test notification for those actions.
- Settings (opened by the launch argument, and from the menu when the menu bar test can drive it) appears in front (the window is hittable).
- Add and remove a website; invalid input is rejected; the list persists after relaunch.
- Change the duration and check it is kept after relaunch.
- The announcements toggle is on by default and stays off after relaunch when turned off.
- Shortcuts tab shows the two default shortcuts.

### Validation on macOS during the build

Before the pull request is finished, the builder validates website blocking on a macOS runner (or another macOS environment) as early as possible: Automation prompts, redirect in Safari and Chrome, Edge and Brave if installable, private windows, the loopback block page, and that no browser is launched. Results are reported, including anything that could not be checked.

### Manual checks on Paul's Mac

- Install from DMG, Gatekeeper step, menu bar appears.
- Shortcuts start, pause, resume, terminate from other apps.
- Blocked app is asked to quit when opened; an app with unsaved changes shows its dialog and is hidden; already-running blocked app is quit at start; protected apps unaffected.
- Each supported browser: Automation prompt appears; blocked site redirects to the block page; subdomain redirects; allowed site unaffected; private window behavior recorded.
- Pause lifts blocking; resume restores it; expiry and terminate lift it.
- Sleep past the deadline ends the session on wake.
- Quit and relaunch during a session restores it.
- Settings opens in front of other windows.
- Start, pause, resume, terminate, and expiry speak the matching phrase when announcements are on. Restore after relaunch is silent. Turning the Settings toggle off stops announcements.
- Update to the next release: Automation permission still granted? Gatekeeper asks again?
- Moving from the ad-hoc signed pull request test DMG to the first certificate-signed release changes the designated requirement (from the binary's cdhash to the certificate), so Automation permission must be granted once more on the first release. Uninstall or replace the test build first.

## 14. Delivery plan

1. The approved design is committed to `main`.
2. All of v1 is built in one pull request: core logic, UI, shortcuts, app blocking, website blocking, block page server, tests, packaging, CI and release workflows, README, and `docs/release-process.md`. Website blocking is validated first on macOS, because it is the riskiest part. The pull request is not merged until it is approved.
3. An independent reviewer reviews the pull request, and fixes are made by a separate fixer, repeating until the reviewer approves.
4. CI is green and a testable DMG (universal, ad-hoc signed workflow artifact) is available from the pull request before merge.
5. Paul downloads the test DMG from the pull request, installs it, and tries it on his Mac before the pull request is merged. Feedback is fixed in the same pull request and reviewed again.
6. After Paul approves and the pull request is merged, the release workflow publishes the certificate-signed DMG, and Paul performs the manual checks on his Mac, including granting Automation again once.

## 15. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Apple Events behavior differs by browser or macOS version | Website blocking fails in a browser | Validate website blocking early on macOS during the build. |
| Private windows not scriptable | Blocked sites reachable in private windows | Document as limitation. |
| Firefox used | Firefox not blocked | Document as unsupported in v1. |
| Block page fails to load | Blocked tab shows an error instead of the message | Loopback HTTP page; `about:blank` fallback. |
| App refuses to quit because of unsaved changes | App stays open | Hide after grace period; no force quit. |
| Missing SwiftPM resource bundle | Crash on launch on another Mac | Xcode places package bundles in `Contents/Resources`; smoke test checks the bundle and launches outside the build tree. |
| App Nap delays checks | Late redirects or end of session | Activity token while a session exists; deadline-based timing. |
| Self-signed Gatekeeper step on updates | Friction | Document; Developer ID later. |
| Lost signing certificate | Permissions reset after next release | Owner keeps a backup outside the repository. |
| Shortcut conflicts | Shortcut does nothing | Control-Option-Command defaults; configurable shortcuts. |
| Private repo CI cost | Billed macOS minutes | Lean CI: PR-only CI, cancel superseded runs, skip docs-only. |
| Polling browsers every second | Small CPU use, delays if a browser hangs | Poll only running browsers; timeouts; background queue. |
| UI tests cannot drive the menu bar on a headless runner | UI test suite blocks CI | Settings tests open Settings through a launch argument; the menu bar test skips with a clear message if status items are unreachable. |

## 16. Decisions made

| # | Decision | Choice |
| --- | --- | --- |
| 1 | App name and bundle ID | Focus Block, `com.pauldaviesc.focusblock` |
| 2 | Repository | `PaulDaviesC/focus-block`, private, default branch `main` |
| 3 | Release asset | `FocusBlock-v<version>.dmg` plus `SHA256SUMS.txt` |
| 4 | Browsers | Safari, Chrome, Edge, Brave in v1; Firefox not supported |
| 5 | Blocked apps | Quit with a normal quit request; hide immediately if the quit request is refused, otherwise hide if still running after the grace period; no force kill; protected apps kept; Terminal is blockable |
| 6 | Block page | Local HTTP server on `127.0.0.1` |
| 7 | Signing | Stable self-signed certificate stored in GitHub secrets; Developer ID optional later |
| 8 | Shortcuts | ⌃⌥⌘F start/pause/resume, ⌃⌥⌘T terminate, both configurable |
| 9 | Session survives quit or crash | Yes, restored on relaunch if time remains |
| 10 | Minimum macOS | macOS 14, universal binary |
| 11 | Launch at login | Off by default; enabled only by Paul |
| 12 | Testing | Unit, integration, packaging smoke, and UI tests |
| 13 | Delivery | All of v1 in one pull request, independent review and fixes, Paul tests the pull request DMG before merge, manual checks on Paul's Mac after release |
| 14 | Build system | XcodeGen + `xcodebuild` builds the app, integration tests, and UI tests; `FocusCore` is a local Swift package tested with `swift test` |
| 15 | Architectures | Universal (`arm64` and `x86_64`) for every build, including the pre-merge test DMG |
| 16 | Timer clock | Monotonic `mach_continuous_time`; after relaunch, same boot detected with `kern.bootsessionuuid`, otherwise wall-clock fallback |
| 17 | Spoken announcements | Offline `AVSpeechSynthesizer`; on by default; Settings toggle; silent restore; interrupt current speech on rapid changes; chime if speech cannot start |

## 17. Sources

- Focusmo: https://focusmo.app/docs, https://focusmo.app/docs/projects/app-blocking, https://focusmo.app/docs/projects/website-blocking, https://focusmo.app/docs/getting-started/permissions, https://focusmo.app/docs/focus-sessions, https://focusmo.app/docs/getting-started/installation, https://focusmo.app/features/keyboard-shortcuts, https://focusmo.app/features/workspaces
- KeyboardShortcuts: https://github.com/sindresorhus/KeyboardShortcuts/blob/main/readme.md, https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Package.swift
- macOS default shortcuts: https://support.apple.com/en-us/102650
- TCC and self-signed signing: https://www.nick-liu.com/posts/tcc-cdhash-trap/
- SwiftPM resource bundles: https://arazioformac.com/notes/bundle-module-crashes-outside-your-mac
- data: URL top-level navigation blocked: https://caniuse.com/mdn-http_data-url_top_level_navigation_blocked
- Chrome incognito windows in AppleScript: https://exchangetuts.com/how-to-check-is-chrome-is-running-in-incognito-mode-using-applescript-1764092106102485
- Automation permission check: https://developer.apple.com/documentation/coreservices/3025784-aedeterminepermissiontoautomatet
- App Nap: https://lapcatsoftware.com/articles/prevent-app-nap.html, https://developer.apple.com/documentation/foundation/processinfo/activityoptions
- Firefox AppleScript: https://apple.stackexchange.com/questions/404841/get-url-of-opened-firefox-tabs-from-terminal
- Arc AppleScript: https://joschua.io/posts/2023/05/24/automating-arc-applescript
- Network Extension entitlement: https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension
- NSRunningApplication hide/terminate: https://developer.apple.com/documentation/appkit/nsrunningapplication/hide(), https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate()
- MenuBarExtra: https://developer.apple.com/documentation/swiftui/menubarextra
- UI tests and Swift packages: https://stackoverflow.com/questions/66892946/ui-testing-in-swift-package
- Gatekeeper: https://support.apple.com/102445
- Apple Developer Program fee: https://developer.apple.com/programs/enroll/
- Notarization: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- GitHub runners: https://github.com/actions/runner-images, https://github.blog/changelog/2026-02-26-macos-26-is-now-generally-available-for-github-hosted-runners/
- GitHub Actions billing: https://docs.github.com/en/billing/concepts/product-billing/github-actions, https://docs.github.com/en/billing/reference/actions-runner-pricing
- macOS versions: https://endoflife.date/macos
- Release template: https://github.com/PaulDaviesC/blank-screen/blob/main/docs/release-process.md

## 18. Implementation notes from the v1 build

These notes record details that real macOS behavior clarified while building v1. The approved behavior is unchanged.

1. **Settings window.** Settings is an `NSWindow` hosting the SwiftUI settings view, not the SwiftUI `Settings` scene. That was the more reliable way to bring Settings in front for this `LSUIElement` app.
2. **AppleScript separator.** Returning tab fields with the AppleScript constant `tab` inside `tell application` produced the letters `tab` instead of a tab character. Scripts now use `ASCII character 9`.
3. **Validation performed.** On macOS 26.6.2 with Safari and Chrome: Automation prompts appeared for Focus Block; after Allow, `example.com` redirected to the loopback block page in both browsers; pause left Safari on `example.com`; resume redirected again; a disposable test app was quit at session start; Settings opened in front; the menu started, paused, resumed, and terminated a session. The block page server bound to `127.0.0.1` only.
4. **Hotkeys and remaining checks.** The independent reviewer verified that real global hotkeys work when Focus Block is launched as an app: `⌃⌥⌘F` starts, pauses, and resumes, and `⌃⌥⌘T` terminates, using both CGEvent and System Events. Edge and Brave were not installed during the build. Private windows were not checked. Gatekeeper Open Anyway, sleep/wake, and update-to-next-release checks remain on Paul's Mac.
5. **Spoken announcements.** Added after v1 as a separate feature. Session changes speak “Focus mode started”, “Focus mode paused”, “Focus mode resumed”, or “Focus mode stopped” with offline `AVSpeechSynthesizer`. Restore is silent. Tests mute speech.
