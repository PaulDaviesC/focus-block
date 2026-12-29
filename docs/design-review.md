# Design review record

The technical design went through an independent maker-checker review on 29 December 2026. The reviewer and the author were separate agents. Round 1 requested changes (4 blocking, 5 important, 3 minor). Round 2 approved the revised design.

## Independent Technical Design Review — Focus Block (Round 1)

- **Document reviewed:** `technical-design.md`
- **Reviewer:** Independent checker (senior macOS engineer perspective)
- **Date:** 29 December 2026
- **Verdict:** **CHANGES REQUESTED**

### Summary

The design is well-structured, stays tightly scoped to v1 requirements, and already avoids several classic macOS traps (ad-hoc TCC `cdhash` invalidation, `data:` URL navigation blocks, App Nap throttling, and `NSEvent` Accessibility prompts). However, there are **4 blocking** and **5 important** issues that would cause build/CI failures, runtime bugs, or unnecessary rework if implemented as written. Once these are resolved, the design will be ready to commit and build.

---

### Blocking Findings

#### B1. `-sectcreate __TEXT __info_plist` is wrong for a `.app` bundle
- **Section:** 5 (Project layout, line 150) and 17 (Sources, line 580)
- **Why it matters:** Embedding `Info.plist` into the Mach-O `__TEXT,__info_plist` section is for standalone single-file CLI executables, not `.app` bundles. A `.app` bundle uses `Contents/Info.plist`. Because `release.yml` dynamically stamps `CFBundleShortVersionString` (`1.0.<run>`) and `CFBundleVersion`, baking `Resources/Info.plist` into the binary at compile time creates two conflicting plists (stale embedded version vs. stamped bundle plist), can confuse LaunchServices/TCC, and is rejected by Apple's notarization/App Store tooling if Paul upgrades later. The cited reference URL also returns HTTP 404.
- **Suggested fix:** Remove `-sectcreate __TEXT __info_plist` and the 404 source link. Copy `Resources/Info.plist` into `Focus Block.app/Contents/Info.plist` in `build-app.sh` and stamp the version keys there (or let XcodeGen/xcodebuild generate it from `Resources/Info.plist`).

#### B2. Contradiction between `ci.yml` single-arch build and `smoke-test.sh` universal binary check
- **Section:** 11 (Lean CI, line 389) and 13 (Packaging, DMG, and launch smoke tests, line 479)
- **Why it matters:** `ci.yml` specifies `swift build` (which produces only `arm64` on `macos-26`), then runs `scripts/smoke-test.sh`. Section 13 specifies that `smoke-test.sh` verifies the binary contains both `arm64` and `x86_64` via `lipo -archs`. As written, `ci.yml` will fail its own smoke test. Furthermore, if the pre-merge test DMG uploaded by `ci.yml` is `arm64`-only and Paul's Mac is Intel (`x86_64`), the test DMG will not run on his machine.
- **Suggested fix:** Make the architecture policy explicit and consistent across `build-app.sh`, `ci.yml`, and `smoke-test.sh`. Prefer building universal (`arm64` + `x86_64`) for the pre-merge test DMG so it is guaranteed to run on any Mac, OR if PR builds are intentionally single-arch to save CI minutes, pass explicit flags to `smoke-test.sh` (e.g. `--expect-universal`, `--expect-cert-signed`) and confirm Paul's Mac architecture before building a single-arch test DMG.

#### B3. Apple Events pitfalls: browser-launch TOCTOU race, `AEDeterminePermissionToAutomateTarget` `procNotFound`, and `NSAppleScript` thread safety / browser dictionary differences
- **Section:** 8 (Browser scripting rules, lines 278–285)
- **Why it matters:**
  1. **TOCTOU launch race:** Checking `NSRunningApplication.runningApplications(withBundleIdentifier:)` and then running `tell application ...` in AppleScript still launches the browser if it quits between the check and script execution.
  2. **`procNotFound` (`-600`) when a browser is not running:** `AEDeterminePermissionToAutomateTarget` with `askUserIfNeeded = false` returns `procNotFound` (`-600`) whenever the target browser is not currently running (even when addressed by `typeApplicationBundleID`). It is also synchronous IPC to `tccd` and can block if a prompt is already open. Calling it on the main thread or treating `-600` as "Denied" will break the Settings status view.
  3. **`NSAppleScript` thread safety and browser dictionaries:** `NSAppleScript` instances are not thread-safe across threads; they must be created, compiled, and executed strictly on the same dedicated serial queue/thread (never shared). Also, Safari's AppleScript dictionary uses `current tab of window`, whereas Chromium browsers (Chrome, Edge, Brave) use `active tab of window` — this difference is not mentioned.
- **Suggested fix:**
  - Target the running browser by PID (`NSAppleEventDescriptor(processIdentifier:)` / `SBApplication(processIdentifier:)`) or guard the AppleScript inside `if application id "<bundleID>" is running then ... end if` so a closed browser can never be launched.
  - Run `AEDeterminePermissionToAutomateTarget` off the main thread and map `procNotFound` (`-600`) to a distinct UI state (e.g. "Open browser to check") rather than "Denied".
  - State explicitly that `NSAppleScript` objects are created and run solely on the dedicated serial queue (or use `AESendMessage` directly), and document the Safari (`current tab`) vs. Chromium (`active tab`) dictionary difference.

#### B4. `NWListener` binds to all network interfaces by default unless explicitly pinned to loopback
- **Section:** 8 (Block page, lines 300–305)
- **Why it matters:** Calling `NWListener(using: .tcp, on: port)` binds to `0.0.0.0` / `::` (all interfaces), not `127.0.0.1`, which exposes the server on the local network and triggers macOS firewall / Local Network prompts. Additionally, maintaining a hardcoded port (`47625`) plus a fallback list is unnecessary complexity when the app itself generates the redirect URL.
- **Suggested fix:** Specify binding strictly to loopback with an ephemeral OS-assigned port: configure `NWParameters.tcp` with `parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)` and `parameters.acceptLocalOnly = true`, create `NWListener(using: parameters)` (without passing `on:`), and read `listener.port` once the listener enters `.ready`.

---

### Important Findings

#### I1. Two parallel build systems (`Package.swift` + `project.yml` XcodeGen) double CI compile time and risk drift
- **Section:** 5 (Project layout, lines 117–122, 152–162), 11 (lines 389–390), 13 (UI tests, line 487)
- **Why it matters:** Maintaining both a hand-assembled SwiftPM `.app` (`build-app.sh`) and a separate XcodeGen app target (`project.yml`) means: (1) every CI and release run compiles the app and `KeyboardShortcuts` **twice** on billed private-repo macOS runners; (2) XCUITests run against the Xcode-built `.app`, not the SwiftPM-assembled `.app` shipped in the DMG; and (3) every added source file, resource, or flag must be kept in sync in two places.
- **Suggested fix:** Use one build system for the `.app`. Either keep `FocusCore` as a local Swift package (so `swift test` stays fast) and let XcodeGen + `xcodebuild` be the single builder for `Focus Block.app` (which also handles `KeyboardShortcuts` resource bundles and `Info.plist` natively, eliminating the `Bundle.module` crash class), or explicitly justify paying double compile minutes per run.

#### I2. Clock-change mitigation ("expire if either clock says so") worsens forward clock jumps
- **Section:** 6 (Timer implementation, line 220)
- **Why it matters:** Treating a session as expired if *either* wall-clock `Date` or monotonic `mach_continuous_time` reaches the deadline means a forward NTP or manual clock jump immediately terminates an active session even when only seconds of real time have elapsed.
- **Suggested fix:** Use `mach_continuous_time` (which is monotonic and continues during sleep) as the **only** source of truth while the app is running and across relaunches within the same boot (detectable when `mach_continuous_time() >= savedStartMonotonic`). Fall back to wall-clock `Date` only when restoring a persisted session after a reboot.

#### I3. `Launch at Login` default-on (`SMAppService.mainApp`) can pollute Login Items during tests and DMG runs
- **Section:** 4 (Menu bar / Settings), 10 (Permissions onboarding, line 360), 13 (lines 483, 489)
- **Why it matters:** If the app auto-registers `SMAppService.mainApp` on first launch because the default is on, then `smoke-test.sh`, XCUITest, or launching from a mounted DMG before dragging to `/Applications` will register a temporary path in macOS Login Items and trigger a system "Background Items Added" notification. Also, storing the toggle only in `UserDefaults` drifts if the user disables it in System Settings → General → Login Items.
- **Suggested fix:** Default Launch at Login to **off** (offer it explicitly in the Welcome window and Settings), never auto-register on launch or under test launch arguments, and read the UI toggle's state from `SMAppService.mainApp.status == .enabled`.

#### I4. Pre-merge test DMG workflow, signing script verification, and permission transition are incomplete
- **Section:** 11 (lines 392–394), 12 (lines 416, 428–437), 14 (Delivery plan, lines 516–520)
- **Why it matters:**
  1. Section 14 jumps from "a testable DMG is available from the pull request before merge" directly to "After merge, the release workflow publishes the signed DMG, and Paul performs the manual checks," omitting the required pre-merge step where Paul installs and tests the PR DMG before approving merge.
  2. Because `ci.yml` only ad-hoc signs, `import-signing-cert.sh` and certificate-based `codesign` + designated-requirement verification are never tested until after merge to `main`.
  3. Switching from the ad-hoc signed PR test DMG to the certificate-signed release DMG changes the designated requirement (`cdhash` → `certificate leaf`), so Automation permissions granted during PR testing will need to be re-granted once on the first release.
- **Suggested fix:** Add the pre-merge user test step to Section 14; in `ci.yml`, exercise `import-signing-cert.sh` and designated-requirement verification against a throwaway self-signed cert generated on the runner (without touching repo secrets); and document the one-time permission reset between the ad-hoc PR build and the first signed release in the manual checklist.

#### I5. XCUITest interaction with `MenuBarExtra` in an `LSUIElement` app on headless `macos-26` runners is fragile, and nested bundle signing is ambiguous
- **Section:** 5 (line 159), 12 (line 435), 13 (UI tests, lines 489–496)
- **Why it matters:**
  1. Driving a `MenuBarExtra` (`.menu` style) of an `LSUIElement` app via XCUITest on a headless GitHub Actions macOS runner often fails or flakes (SwiftUI `.accessibilityIdentifier` does not reliably propagate to `MenuBarExtra` `NSMenuItem`s on macOS 14, and headless runners can struggle with accessory-app menu bar activation). Without a testability hook, the entire UI test suite could block CI.
  2. Line 159 says *"Sign nested bundles before signing the app (inside-out), or sign the app and verify"*, while line 435 only signs the outer app. Ambiguous signing order can fail `codesign --verify --deep --strict`.
- **Suggested fix:**
  - Add a test launch argument (e.g. `--ui-testing-open-settings`) so Settings UI tests (website add/remove, validation, duration persistence, shortcuts tab) run deterministically even if `MenuBarExtra` clicking is flaky on headless CI, while keeping a dedicated menu bar test that reports clearly if the runner cannot drive status items.
  - Specify explicit inside-out signing (sign any nested code/bundles first, then sign `Focus Block.app` without `--deep`) and verify with `codesign --verify --deep --strict --verbose=2`.

---

### Minor Findings

#### M1. Unspecified app-blocking edge cases and protected-app inconsistency
- **Section:** 2 (line 26), 7 (lines 239–258), 8 (line 303)
- **Why it matters:**
  - Section 2 notes Focusmo protects Terminal, while Section 7's protected list omits `com.apple.Terminal` — clarify whether Terminal should be protected or intentionally blockable.
  - Clarify whether editing the app or website blocklist in Settings while a session is already `running` takes effect immediately.
  - Note what happens if `NSRunningApplication.terminate()` returns `false` while the app is still running (hide immediately rather than waiting 3 seconds), and note that reloading a previously blocked tab after the session pauses/ends will show a connection-refused page since the loopback server stops.
- **Suggested fix:** Add a sentence for each in Sections 7 and 8.

#### M2. Swift 6.2 toolchain requirement from `KeyboardShortcuts`
- **Section:** 5 (line 167), 6 (line 225)
- **Why it matters:** `sindresorhus/KeyboardShortcuts` `Package.swift` declares `// swift-tools-version:6.2` with Swift 6.2 default `MainActor` isolation. While its deployment target is macOS 10.15+, building requires Swift 6.2 / Xcode 26+.
- **Suggested fix:** Note Swift 6.2 / Xcode 26+ as the build toolchain requirement (satisfied by `macos-26`).

#### M3. Duplicate transition row in Session state machine table
- **Section:** 6 (Transitions, line 189)
- **Why it matters:** Row `paused | Terminate | idle | Clear session.` duplicates row 187 (`running or paused | Terminate | idle | Clear session. Lift blocking.`).
- **Suggested fix:** Remove the duplicate row on line 189.

## Fixer response: Focus Block technical design, review round 1

- **Document:** `technical-design.md`
- **Review:** `design-round-1.md`
- **Fixer:** separate from the reviewer
- **Date:** 29 December 2026

All 12 findings are addressed. Where a suggested fix was doubtful, I checked it and used a better option, as noted below.

### Blocking

#### B1. `-sectcreate __TEXT __info_plist`: resolved
Removed the `-sectcreate` paragraph and the source link, which I confirmed returns HTTP 404. With the single Xcode build (I1), the app target uses `INFOPLIST_FILE = Resources/Info.plist`, so Xcode writes `Focus Block.app/Contents/Info.plist`. `build-app.sh` stamps `CFBundleShortVersionString` and `CFBundleVersion` there with `PlistBuddy` before signing (section 5). The smoke test now checks `Contents/Info.plist`.

#### B2. Single-arch CI vs. universal smoke test: resolved
Every build is universal (`arm64` + `x86_64`), including the pre-merge test DMG, because Paul's Mac architecture is not known. `build-app.sh` passes `ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO` with the generic macOS destination, and `smoke-test.sh` always checks both architectures, with no flags. Sections 1, 5, 11, 13, 14, and decision 15 now say the same thing.

#### B3. Apple Events pitfalls: resolved
Section 8 now says:
- Every script is wrapped in `if application id "<bundle id>" is running then … end if`, which closes the race between the running check and sending the event, so a closed browser is never launched.
- `AEDeterminePermissionToAutomateTarget` runs off the main thread. `procNotFound` (`-600`) is shown as its own status, "Open the browser to check", not as "Denied".
- `NSAppleScript` objects are created, compiled, and run only on the dedicated serial queue. I dropped the "or Scripting Bridge" alternative so there is one scripting approach.
- Safari uses `current tab of window`; Chromium browsers (Chrome, Edge, Brave) use `active tab of window`.

The fake-adapter integration test checks the `is running` guard and the per-browser wording.

#### B4. `NWListener` loopback binding: resolved
Section 8 now specifies `NWParameters.tcp` with `requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)` and `acceptLocalOnly = true`, `NWListener(using: parameters)` without `on:`, and reading `listener.port` once the listener is `.ready`. The fixed port 47625 and the fallback list are removed. The integration test description now says "system-assigned port".

### Important

#### I1. Two build systems: resolved
Adopted the preferred option. XcodeGen + `xcodebuild` is the only builder of `Focus Block.app`, and it also builds the integration and UI tests. `FocusCore` stays a local Swift package whose unit tests run with `swift test`. The hand-assembled SwiftPM `.app` is gone. The layout, CI table, test sections, risks, and decision 14 are updated. Xcode puts package resource bundles in `Contents/Resources`, which removes the manual bundle-copy step.

#### I2. Clock-change mitigation: resolved, with a different boot check
The "expire if either clock says so" rule is removed. While the app runs, the monotonic `mach_continuous_time` deadline is the only source of truth, so clock changes have no effect. I did **not** use the suggested `mach_continuous_time() >= savedStartMonotonic` check to detect the same boot: after a restart the new boot's counter can already be past the saved value, so it can wrongly report the same boot. Instead, the saved session stores the `kern.bootsessionuuid` sysctl value, which is a new UUID on every boot (confirmed in the XNU source, `kern_sysctl.c`). If it matches on relaunch, the monotonic deadline is used; if not, the saved wall-clock deadline is used. The design notes that a clock change across a restart can still shift a restored session, and accepts this as rare. Persistence (section 10), tests (section 13), and decision 16 are updated to match.

#### I3. Launch at Login default: resolved
Launch at Login is now off by default. The app never registers itself on launch or when started with test arguments. It registers only when Paul turns it on in the welcome window, menu, or Settings. The toggle reads `SMAppService.mainApp.status == .enabled` and is not stored in `UserDefaults`. The menu mock-up checkmark, the Settings table, the welcome flow, the smoke and UI test launch notes, and decision 11 are updated.

#### I4. Pre-merge test DMG workflow: resolved
- Section 14 now includes the step where Paul downloads, installs, and tries the pull request DMG before merge, with feedback fixed in the same pull request.
- `ci.yml` generates a throwaway self-signed certificate on the runner, imports it with `import-signing-cert.sh`, signs a copy of the app, and checks verification and the `certificate leaf` designated requirement. It uses no repository secrets. The uploaded test DMG stays ad-hoc signed, so the throwaway certificate, which changes every run, does not affect it.
- The manual checklist records that moving from the ad-hoc test DMG to the first certificate-signed release resets Automation permission once.

#### I5. UI tests on headless runners and signing order: resolved
- Settings UI tests open Settings with the launch argument `--ui-testing-open-settings`, so they do not depend on clicking the `MenuBarExtra`. A separate menu bar test skips with a clear log message if the runner cannot reach status items, and the menu is then covered by the manual checklist. A matching risk row is added.
- Signing is inside-out: nested code and bundles first, then `Focus Block.app` without `--deep`, verified with `codesign --verify --deep --strict --verbose=2`. This is stated in section 5, section 12 step 6–7, and the smoke test.

### Minor

#### M1. App-blocking edge cases: resolved
- Terminal is intentionally **not** protected and can be blocked, because it is an ordinary user app. Sections 2 and 7 and decision 5 say so.
- Adding or removing an app while a session is running takes effect on the next scan (about 2 seconds). Website list changes apply on the next poll (about 1 second). A removed app is not reopened or unhidden.
- If `terminate()` returns `false` and the process is still running, the app is hidden immediately instead of after the 3-second grace period. The quit-policy tests cover this.
- Reloading a blocked tab after the session pauses or ends shows a connection-refused page, because the loopback server has stopped. This is accepted for v1 (section 8).

#### M2. Swift 6.2 toolchain: resolved
I confirmed that KeyboardShortcuts 3.1.0's `Package.swift` declares `// swift-tools-version:6.2`. Section 5 now requires Xcode 26+ / Swift 6.2+, which `macos-26` provides, and notes that XcodeGen is installed with Homebrew if missing.

#### M3. Duplicate transition row: resolved
Removed the duplicate `paused | Terminate | idle` row.

## Independent Technical Design Review — Focus Block (Round 2)

- **Document reviewed:** `technical-design.md`
- **Previous review & response:** `design-round-1.md`, `design-round-1-response.md`
- **Reviewer:** Independent checker (Round 2)
- **Date:** 29 December 2026
- **Verdict:** **APPROVED**

### Summary

All 4 blocking, 5 important, and 3 minor findings from Round 1 have been verified as resolved directly in `technical-design.md`. No stale contradictions remain, all requirements in the requirements brief are satisfied, and no new blocking or important issues were introduced. The design is ready to be committed to `main` and handed to the builder.

---

### Verification of Round 1 Findings

#### Blocking Findings
- **B1 (`-sectcreate __TEXT __info_plist`): Resolved.** Removed the `-sectcreate` embedding and the 404 link. Section 5 specifies `INFOPLIST_FILE = Resources/Info.plist` copied by Xcode to `Focus Block.app/Contents/Info.plist`, stamped with `PlistBuddy` in `build-app.sh` before signing, and verified in `smoke-test.sh`.
- **B2 (Single-arch CI vs. universal smoke test): Resolved.** Every build—including the pre-merge PR test DMG—is now consistently universal (`arm64` + `x86_64`) via `-destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO`, matching `smoke-test.sh` across Sections 1, 5, 11, 13, 14, and Decision 15.
- **B3 (Apple Events pitfalls): Resolved.** Section 8 now wraps every script in `if application id "<bundle id>" is running then … end if` (closing the launch TOCTOU race), runs `AEDeterminePermissionToAutomateTarget` off the main thread and maps `procNotFound` (`-600`) to a distinct "Open the browser to check" state, restricts `NSAppleScript` creation/execution to the dedicated serial queue (dropping the Scripting Bridge alternative), and documents Safari (`current tab`) vs. Chromium (`active tab`) dictionary differences. Fake-adapter integration tests cover the guard and per-browser wording.
- **B4 (`NWListener` loopback binding): Resolved.** Section 8 configures `NWParameters.tcp` with `requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)` and `acceptLocalOnly = true`, creates `NWListener(using: parameters)` without `on:`, and reads `listener.port` when `.ready`. The hardcoded port `47625` and fallback list are removed, and the integration test checks loopback-only binding on a system-assigned port.

#### Important Findings
- **I1 (Two parallel build systems): Resolved.** Consolidated onto XcodeGen + `xcodebuild` for `Focus Block.app`, integration tests, and UI tests, while keeping `FocusCore` as a local Swift package for fast `swift test` unit tests. The hand-assembled SwiftPM `.app` path is fully removed.
- **I2 (Clock-change mitigation): Resolved.** Monotonic `mach_continuous_time` is the sole source of truth while running. On relaunch, same-boot detection uses `kern.bootsessionuuid` (a better choice than comparing monotonic timestamps), falling back to the saved wall-clock deadline only after a reboot. Sections 6, 10, 13, and Decision 16 are consistent.
- **I3 (`Launch at Login` default-on): Resolved.** Off by default across Sections 4, 10, 13, and Decision 11; never auto-registered on launch or under test arguments; state read from `SMAppService.mainApp.status == .enabled` rather than `UserDefaults`.
- **I4 (Pre-merge test DMG workflow & signing verification): Resolved.** Section 14 now includes Paul installing and testing the universal PR test DMG before merge; `ci.yml` exercises `import-signing-cert.sh` and `certificate leaf` designated-requirement checks using a runner-generated throwaway self-signed cert (without repo secrets) while keeping the uploaded PR DMG ad-hoc signed; Section 13's manual checklist notes the one-time Automation permission reset when moving to the first certificate-signed release.
- **I5 (Headless XCUITest `MenuBarExtra` fragility & signing order): Resolved.** Settings UI tests use `--ui-testing-open-settings`, while a separate menu bar test skips with a clear log message if status items are unreachable on the runner (with a matching risk row in Section 15). Inside-out signing (nested code/bundles first, then `Focus Block.app` without `--deep`) and `codesign --verify --deep --strict --verbose=2` are stated consistently in Sections 5, 12, and 13.

#### Minor Findings
- **M1 (App-blocking edge cases): Resolved.** Terminal is explicitly blockable (Sections 2, 7, Decision 5); live list edits during a running session apply on the next scan/poll; `terminate() == false` triggers immediate hiding; post-stop reload connection-refused behavior is documented and accepted for v1.
- **M2 (Swift 6.2 toolchain): Resolved.** Section 5 specifies Xcode 26+ / Swift 6.2+ (for KeyboardShortcuts 3.1.0) on `macos-26` and notes Homebrew installation of XcodeGen if missing.
- **M3 (Duplicate transition row): Resolved.** Removed from Section 6.

---

### Non-Blocking Implementation Note (Minor)

- **Parameterizing `import-signing-cert.sh` for the CI throwaway cert check:** Section 12 step 3 references `$MACOS_SIGNING_CERT_PASSWORD` and step 6 references `"Focus Block Self-Signed"`. When implementing `ci.yml`'s throwaway self-signed cert test, the builder should either pass the cert path/password/identity as arguments or reuse the same env vars and CN on the throwaway cert so `import-signing-cert.sh` exercises the exact same code path in both `ci.yml` and `release.yml`.
