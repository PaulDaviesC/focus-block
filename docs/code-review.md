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

## Pull request #2 — spoken announcements, review of `93ec76f`

Independent review of the announcements pull request. Suggested fixes were treated as non-binding.

### Important

#### 1. Rapid announcements could queue because `isSpeaking` stays false after `speak()`
- **Finding:** `SystemSpeechEngine.stopImmediately()` stopped only when `synthesizer.isSpeaking` was true. On this Mac, `isSpeaking` was still false immediately after `speak()`, so a second announcement queued and both phrases played.
- **Resolution:** `stopImmediately()` now always calls `stopSpeaking(at: .immediate)`. On this Mac that still left a not-yet-started utterance queued, so `LiveSpeechSynthesizer` keeps only the latest phrase, stops a stale utterance when it starts, and speaks the latest one after the stale one ends. A local check with the real synthesizer confirmed that a single “Focus mode started” still finishes, a rapid “Focus mode paused” cuts the first phrase to a few milliseconds, and only the latest phrase then plays in full.

### Minor

#### 2. Unused synthesizer delegate on `SpeechAnnouncer`
- **Finding:** `SpeechAnnouncer` conformed to `AVSpeechSynthesizerDelegate` without using it.
- **Resolution:** Removed the unused conformance.

#### 3. Settings label omitted resume
- **Finding:** The General toggle said starts, pauses, or stops.
- **Resolution:** The label now includes resume. The UI-test fallback string matches.

#### 4. Interrupt coverage used only a fake engine
- **Finding:** Tests did not cover `SystemSpeechEngine` interrupt behavior.
- **Resolution:** Integration tests drive `LiveSpeechSynthesizer` with scripted playback that ignores stop until start, matching the real synthesizer. Rapid announcements cut the first phrase and then speak the latest; a single announcement still finishes. The tests do not play audio.

#### 5. Unavailable-speech test was a no-op
- **Finding:** `FailingAnnouncer` did nothing, so the session-controller test did not exercise unavailable speech.
- **Resolution:** Removed that no-op. An integration test now uses `SpeechAnnouncer` with speech that cannot start, and checks that start and terminate still change session state.

#### 6. Sendable warnings in `SpeechAnnouncer.swift`
- **Finding:** The compiler warned about a non-Sendable closure passed to `DispatchQueue.main.async`, and about `AVSpeechSynthesizer` stored on a Sendable class.
- **Resolution:** The main-queue hop takes a `@Sendable` closure. `SystemSpeechEngine` and `LiveSpeechSynthesizer` are `@unchecked Sendable`.
