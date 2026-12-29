# Focus Block

Focus Block is a native macOS menu bar app. It runs a focus timer (25 minutes by default). While the timer is running, it quits apps on your block list and redirects websites on your block list in supported browsers.

- Bundle ID: `com.pauldaviesc.focusblock`
- Minimum macOS: 14 (Sonoma)
- Architectures: Apple silicon and Intel (universal)

## Install

1. Download `FocusBlock-v<version>.dmg` from [GitHub Releases](https://github.com/PaulDaviesC/focus-block/releases). Optionally check it against `SHA256SUMS.txt`.
2. Open the DMG and drag **Focus Block** to Applications.
3. Open Focus Block. The first launch of a self-signed build needs the Gatekeeper step below.

Pull request builds upload a universal ad-hoc signed DMG as the `FocusBlock-pr-test-dmg` workflow artifact. That test build is useful before merge. Automation permission granted to an ad-hoc test build does not carry over to the first certificate-signed release, because the designated requirement changes from the binary `cdhash` to the signing certificate. Replace the test build before installing a release.

### Gatekeeper: Open Anyway

A self-signed app is not notarized. On first launch macOS says it cannot verify the developer.

1. Try to open Focus Block and dismiss the warning.
2. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. Confirm **Open**.

macOS then saves an exception for that copy. A downloaded update is a new quarantined file, so this step may be needed again after an update.

## Usage

Focus Block lives in the menu bar. There is no Dock icon.

1. Open **Settings…** from the menu bar.
2. On **Apps**, click **Add…** and choose applications to block.
3. On **Websites**, add domains such as `facebook.com`. Subdomains are included.
4. Optionally change the duration (1 to 240 minutes), the shortcuts, and spoken announcements.
5. Start a session from the menu bar or with the start shortcut.

While a session is running:

- The menu bar shows the remaining time, for example `24:13`.
- Blocked apps that are open are asked to quit. If an app does not quit (for example because it shows a save dialog), it is hidden. Focus Block never force-quits an app.
- The active tab of each window in a running supported browser is checked about once a second. A blocked site is redirected to a local block page.

**Pause** freezes the countdown and lifts blocking. **Resume** continues both. **Terminate** ends the session immediately. When the countdown reaches zero, the session ends and a notification is shown if notifications are allowed.

By default, Focus Block also speaks a short offline announcement: “Focus mode started”, “Focus mode paused”, “Focus mode resumed”, and “Focus mode stopped”. Stop covers both Terminate and timer expiry. The same phrases are used for the shortcut and the menu. A rapid second change interrupts the previous phrase so announcements do not pile up. If speech is unavailable, a short chime plays instead, and the session still runs normally. Restoring a saved session after relaunch is silent. Turn announcements off in **Settings → General**. Existing saved settings are kept when you upgrade.

The session is saved. If you quit and relaunch Focus Block while time remains, the session continues. Quitting Focus Block stops enforcement until it is running again.

### Menu bar

```
Focus · 24:13 remaining
──────────────
Pause
Terminate
──────────────
Settings…
Launch at Login
──────────────
Quit Focus Block
```

**Launch at Login** is off by default. Turn it on from the welcome window, the menu, or Settings if you want it.

## Shortcuts

| Action | Default |
| --- | --- |
| Start / Pause / Resume | ⌃⌥⌘F |
| Terminate | ⌃⌥⌘T |

Both shortcuts are global and can be changed in **Settings → Shortcuts**. Terminate does nothing when no session is running.

## Permissions

| Permission | Needed for | When |
| --- | --- | --- |
| Automation, per browser | Website blocking | The first session that has websites listed, for each running supported browser. Click **Allow**. |
| Notifications | Optional “session finished” notice | First launch or first expiry. The app works without it. |
| Speech | Spoken focus-mode announcements | Uses built-in offline macOS speech. No extra permission. |
| Accessibility | Not used | Never requested. |
| Administrator password | Not used | Never requested. |

If Automation is denied, website blocking does not work in that browser. **Settings → Websites** shows the status for each installed supported browser and can open **System Settings → Privacy & Security → Automation**. After you grant permission there, Focus Block picks it up on the next poll; you do not need to relaunch the app.

The first time a browser is not running, Settings shows **Open the browser to check**, because macOS cannot report Automation status for a browser that is not running.

## Supported browsers

Website blocking uses Apple Events (AppleScript) and works in:

- Safari
- Google Chrome
- Microsoft Edge
- Brave

Firefox is not supported in v1. Arc, Opera, and Vivaldi are not promised.

Only the active tab of each window is checked. A blocked site in a background tab is redirected when that tab becomes active. Links opened inside apps other than these browsers are not blocked.

Private-window behavior was not fully validated for every browser. Treat private windows as best-effort and check them on your Mac if you rely on them.

Focus Block never launches a browser. If a browser is closed, it is skipped.

## Limitations

- Firefox and other unsupported browsers are not blocked.
- Background tabs are redirected only when they become active.
- After a session pauses or ends, reloading a tab that is still on the block page shows a connection-refused error, because the local block page server has stopped.
- An app with unsaved changes may stay open, hidden, until you deal with its save dialog.
- Hidden apps are not unhidden automatically when a session ends.
- Quitting Focus Block stops blocking.
- A shortcut already taken by another app may not fire.
- This is a personal focus aid, not a lock. There is no strict mode.

Protected apps are never blocked, even if added: Finder, Dock, System Settings, Spotlight, SystemUIServer, loginwindow, and Focus Block itself. Terminal can be blocked.

## Building and testing

Requirements: Xcode 26 or later (Swift 6.2+) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
swift test
xcodegen generate
xcodebuild -project FocusBlock.xcodeproj -scheme "Focus Block" -destination "platform=macOS" test
./scripts/build-app.sh --sign adhoc
./scripts/make-dmg.sh "dist/Focus Block.app" dist/FocusBlock.dmg
./scripts/smoke-test.sh dist/FocusBlock.dmg
```

`swift test` runs the FocusCore unit tests. `xcodebuild test` runs integration tests (session persistence, disposable app quit/hide, loopback block page, fake browser adapter) and UI tests.

The generated Xcode project is not committed. `project.yml` is the source of truth.

Release signing, versioning, and GitHub Releases are described in [docs/release-process.md](docs/release-process.md). The approved design is in [docs/technical-design.md](docs/technical-design.md).

## Privacy

No accounts, analytics, or outbound network access. Browser URLs are read into memory, compared, and discarded. They are never logged or stored. The block page is served only on `127.0.0.1`.
