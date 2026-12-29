# Code review record

Independent review of commit `c83b65c` on pull request #1. The reviewer and the fixer were separate agents. Suggested fixes were treated as non-binding; each item was checked against the code and real macOS behavior.

## Round 1 — changes requested

### Blocking

#### 1. Menu bar title stayed "Focus Block" during a session
- **Finding:** `FocusBlockApp.swift` read `appDelegate.model.snapshot.menuBarTitle`, but the App scene did not observe `AppModel`. The opened menu was correct; the status item itself did not show the live countdown or paused marker.
- **Resolution:** The status item label is now `MenuBarStatusLabel`, which observes `AppModel` with `@ObservedObject`. The title updates for running, paused, and restored sessions.

### Important

#### 2. Menu bar UI test did not check the status item title
- **Finding:** `testMenuBarStartPauseResumeTerminateWhenReachable` never asserted the status item title.
- **Resolution:** After Start, the test asserts an `mm:ss` countdown on the status item. After Pause, it asserts the paused marker `⏸`. Start still uses the menu. Once the status item title becomes a countdown, XCUITest on this Mac could no longer activate later MenuBarExtra items, so Pause, Resume, and Terminate are driven by a Debug-only UI-test notification. That notification is compiled out of Release.

#### 3. A denied browser stayed skipped until relaunch
- **Finding:** `WebsiteBlocker` added a browser to `deniedBrowsers` and never cleared it, so granting Automation later in System Settings had no effect until relaunch.
- **Resolution:** On each poll, a previously denied browser is re-checked with `AEDeterminePermissionToAutomateTarget` (`askUserIfNeeded = false`). If permission is no longer denied, the browser is removed from the skip set and blocking resumes. Covered by `testDeniedBrowserIsSkippedUntilPermissionIsGranted`.

### Minor

#### 4. Block page LAN check used a hardcoded address
- **Finding:** `BlockPageServerTests` connected to `http://10.112.0.2`, so a LAN proxy returning 403 could make the test pass falsely.
- **Resolution:** The test now finds a real non-loopback IPv4 address on the host and attempts a direct TCP connection, without `URLSession`.

#### 5. Block page connections were never removed
- **Finding:** `BlockPageServer` appended connections and never removed them.
- **Resolution:** Connections are removed when they finish, fail, or are cancelled.

#### 6. Test hooks shipped in the Release binary
- **Finding:** `--disable-enforcement`, `--ui-testing-open-settings`, and `FakeBrowserEngine` were present in Release.
- **Resolution:** UI-testing flags and `FakeBrowserEngine` are Debug-only. Integration test helpers are compiled only in Debug. Release smoke and Apple Events checks still use `--smoke-test` and `--verify-apple-events`, which those Release checks need. The smoke test also asserts the Release binary does not contain `--ui-testing-open-settings` or `FakeBrowserEngine`.

#### 7. Hotkey validation note was out of date
- **Finding:** The reviewer verified that real global hotkeys work when Focus Block is launched as an app.
- **Resolution:** Design section 18.4 now records that `⌃⌥⌘F` and `⌃⌥⌘T` work via CGEvent and System Events.

## Pull request #2 — chime feedback

This note records the current feature request. It is not an independent review and does not approve the work.

An earlier revision of this pull request used a different feedback style. The owner then asked for chime-only feedback. The current pull request plays built-in macOS chimes: Glass for start and resume, Tink for pause, and Bottle for stop. Settings keep a single on/off toggle, on by default. The saved key remains `announceSessionChanges` so v1 settings and the earlier test build of this pull request still load, including feedback turned off. A new independent review is still required.

## Pull request #2 — review of `6267616`

Independent review of the chime-only revision. Suggested fixes were treated as non-binding. This record does not approve the work.

### Important

#### 1. Stop used Basso, the macOS alert for a disallowed action
- **Finding:** Stop and timer expiry played Basso. A successful session ending then sounded like an error.
- **Resolution:** Stop now plays Bottle. Bottle is a short hollow cue, distinct from Glass and Tink, and is not the system error alert. Ping was considered and not used, because it is another bright ringing tone close to Glass.

### Minor

#### 2. Chime tests did not cover `SystemChimePlayer`
- **Finding:** Integration tests used only `RecordingChimePlayer`. `NSSound(named:)` returns a shared instance, so loading and replaying the same sound needed coverage.
- **Resolution:** Added a silent test that loads Glass, Tink, and Bottle, sets volume to 0, and replays Glass through `SystemChimePlayer` after stop.

#### 3. Saved key name
- **Finding:** `announceSessionChanges` is a leftover name.
- **Resolution:** Left unchanged for compatibility with v1 and the earlier test build of this pull request.
