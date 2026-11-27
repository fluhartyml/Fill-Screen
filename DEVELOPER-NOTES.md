# Fill Screen — developer notes

Internal notes for whoever works on this next. The README covers what the app does and how to build it. This file covers how it works inside.

Facts here were checked against the code on 2026-11-27. Anything not checked is marked **(unverified)**.

## Identity

| | |
|---|---|
| Name | Fill Screen |
| Version | 1.0 (`MARKETING_VERSION`) |
| Build number | git commit count (`CURRENT_PROJECT_VERSION`, written by `Scripts/stamp-build.sh`) |
| Bundle ID | `com.fluharty.fillscreen` |
| Platform | macOS, deployment target 27.0 |
| Language | Swift 5 language mode. SwiftUI app lifecycle with some AppKit. |
| Targets | One: the `Fill Screen` app. No test target. |
| Dependencies | None. Apple frameworks only. |
| Distribution | Direct download, not the Mac App Store. Not sandboxed. |
| Signing | Automatic signing, hardened runtime on. Not yet signed with Developer ID or notarized. |

## Architecture

Four source files and one notes file. The Xcode project uses a file-system synchronized group (`PBXFileSystemSynchronizedRootGroup`), so every file in `Fill Screen/` is in the target automatically. There are no per-file entries in `project.pbxproj`.

| File | Contents |
|---|---|
| `FillScreenApp.swift` | `Prefs` (UserDefaults keys and defaults), `FillScreenApp` (the `@main` app; its only scene is a `MenuBarExtra`), `MenuBarMenu`, `AppDelegate`, `SettingsWindowController`. |
| `GreenButtonCatcher.swift` | `GreenButtonCatcher` (singleton: event tap, hit test, fill), the C callback `tapCallback`, `AccessibilityAccess` (permission check, prompt, open System Settings). |
| `SettingsView.swift` | `SettingsView`, the whole settings window in SwiftUI. |
| `BuildStamp.swift` | `BuildStamp`: commit, branch and stamp time (rewritten by the script); version and build read from the bundle. |
| `FillScreen_DeveloperNotes.swift` | Comments only. Spec history and design notes. |

### Key types

- **`Prefs`** — three keys: `fillEnabled` (default true), `showMenuBarIcon` (default false), `askedForAccessibility` (default false). Defaults are registered in `applicationDidFinishLaunching`.
- **`FillScreenApp`** — has no `WindowGroup`. Its only scene is `MenuBarExtra(isInserted: $showMenuBarIcon)`, so the menu bar icon exists only while that switch is on.
- **`AppDelegate`** — starts the catcher, asks for Accessibility once, polls for permission, and shows the settings window.
- **`SettingsWindowController`** — one `NSWindow` hosting `SettingsView` through `NSHostingController`. Style mask: titled, closable, miniaturizable (not resizable). `isReleasedWhenClosed = false`, so closing only hides it.
- **`GreenButtonCatcher`** — owns the event tap and its thread. State shared across threads (`_enabled`, `tap`) is guarded by an `NSLock`.
- **`AccessibilityAccess`** — `isTrusted` (`AXIsProcessTrusted`), `askWithPrompt()` (`AXIsProcessTrustedWithOptions` with the prompt option), `openSettings()` (opens `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`).

### App lifecycle

- `LSUIElement = YES` (set through `INFOPLIST_KEY_LSUIElement`). No Dock icon, no app menu.
- **Launch.** Register defaults. Set the catcher's enabled state from `fillEnabled`. If not trusted and never asked before, show macOS's Accessibility prompt and record that it was asked. Try to start the tap. If that fails, a 2-second repeating `Timer` keeps trying until it succeeds.
- **Login launch.** `launchedAsLoginItem()` reads the current Apple Event. If it is `kAEOpenApplication` and its `keyAEPropData` parameter is `keyAELaunchedAsLogInItem`, the window is not shown. **(unverified on a real login with `SMAppService.mainApp`.)**
- **Reopen.** `applicationShouldHandleReopen` shows the settings window. Opening the app again from Applications is the way back in when the menu bar icon is off.
- **Last window closed.** `applicationShouldTerminateAfterLastWindowClosed` returns false. The helper keeps running.
- **Quit.** A Quit button in the window and in the menu bar menu calls `NSApp.terminate`.

### Settings window

- Three `.switch` toggles: fill, menu bar icon, open at login.
- Open at login uses `SMAppService.mainApp.register()` / `unregister()`. The toggle reads on when the status is `.enabled` or `.requiresApproval`. If it needs approval, a note says so. Errors are shown in red text.
- A 1.5-second `Timer.publish` refreshes the Accessibility state and Login Items status, and calls `startIfTrusted()` once permission appears.
- **Login Items** button: `SMAppService.openSystemSettingsLoginItems()`.
- Text uses `@ScaledMetric` sizes: 18 pt body, 28 pt title, scaled with the system text size. Every control has an accessibility label; some have voice input labels.
- Footer: `BuildStamp.title` ("Fill Screen 1.0 (N)"), `BuildStamp.detail` (commit · branch · built time, or "Unstamped build"), and the no-third-party-code line.

## How the fill works

All of this is in `GreenButtonCatcher.swift`.

### 1. Catching the click

- `CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, ...)` on `leftMouseDown` and `leftMouseUp`.
- `.defaultTap` makes it an active tap. Returning nil from the callback cancels the event. A listen-only tap could not do that.
- Creating the tap needs Accessibility permission. `startIfTrusted()` returns false without trying when `AXIsProcessTrusted()` is false.
- The tap runs on its own `Thread` ("Fill Screen green-button tap", QoS `.userInteractive`) with its own `CFRunLoop`. `startIfTrusted()` waits on a semaphore until the thread has created the tap or failed.
- Why a separate thread: Accessibility queries about Fill Screen's own window are answered by Fill Screen's main thread. A tap on the main thread that hit-tests the settings window would wait on itself until the AX timeout.
- If macOS disables the tap (`.tapDisabledByTimeout` or `.tapDisabledByUserInput`), the callback re-enables it when the switch is on.
- The fill switch calls `CGEvent.tapEnable(tap:enable:)`. Off means the tap is disabled, not just ignoring events.

### 2. Finding the green button

- On mouse down, `AXUIElementCopyElementAtPosition` on a system-wide `AXUIElement` at `event.location`. `CGEvent.location` and Accessibility both use global coordinates with the origin at the top left of the primary display, so no conversion is needed.
- The system-wide element has a messaging timeout of 0.25 s (`AXUIElementSetMessagingTimeout`), so a hung app cannot stall clicks for long.
- The element is the green button when its `AXSubrole` is `kAXFullScreenButtonSubrole` or `kAXZoomButtonSubrole`. Zoom is included so windows that cannot go full screen also fill.
- The window is the element's `kAXWindowAttribute`.

### 3. Deciding to pass through

The click goes through untouched when:

- the fill switch is off,
- Option is held (`event.flags.contains(.maskAlternate)`),
- the element under the pointer is not a green button, or
- the window's frame equals some screen's full frame exactly (it is treated as being in full screen, so the click means "leave full screen").

There is no AX "full screen" attribute constant in the macOS 27.0 SDK headers, so the full-screen check compares frames.

### 4. Cancelling and filling

- Otherwise the mouse down returns nil and `swallowNextMouseUp` is set, so the matching mouse up is cancelled too. Any new mouse down clears the flag first.
- The fill runs on a serial `DispatchQueue` (`com.fluharty.fillscreen.fill`), so the tap callback returns at once.
- `fill(_:)` reads the window's current frame from `kAXPositionAttribute` and `kAXSizeAttribute`.
- On the main thread (`DispatchQueue.main.sync`, because `NSScreen` is main-thread only) it picks the screen with the largest overlap with the window (`NSScreen.main` if none overlaps) and takes its `visibleFrame`.
- It converts that AppKit rectangle (origin bottom left, y up) to AX coordinates (origin top left, y down):
  `axY = NSScreen.screens[0].frame.height − visibleFrame.maxY`. `screens[0]` is the primary display.
- It sets position, then size, then position again. Some apps clamp a size that would run off screen from the old position; the second move settles it.
- The target is the exact visible frame, with no margins.

## Build settings

From `Fill Screen.xcodeproj/project.pbxproj`. Debug and Release match unless noted.

| Setting | Value | Note |
|---|---|---|
| `MACOSX_DEPLOYMENT_TARGET` | 27.0 | |
| `SWIFT_VERSION` | 5.0 | Swift 5 language mode |
| `MARKETING_VERSION` | 1.0 | |
| `CURRENT_PROJECT_VERSION` | commit count | Written by `stamp-build.sh`. Committed value lags one commit behind; see Build number. |
| `PRODUCT_BUNDLE_IDENTIFIER` | `com.fluharty.fillscreen` | |
| `GENERATE_INFOPLIST_FILE` | YES | No Info.plist file. Keys come from `INFOPLIST_KEY_*`. |
| `INFOPLIST_KEY_LSUIElement` | YES | Hidden helper |
| `INFOPLIST_KEY_CFBundleDisplayName` | Fill Screen | |
| `INFOPLIST_KEY_LSApplicationCategoryType` | `public.app-category.utilities` | |
| `INFOPLIST_KEY_NSHumanReadableCopyright` | no-third-party-code line | |
| `ENABLE_APP_SANDBOX` | NO | An event tap and AX control of other apps' windows need it off |
| `ENABLE_HARDENED_RUNTIME` | YES | Needed for Developer ID notarization |
| `ENABLE_USER_SCRIPT_SANDBOXING` | YES | Why the build stamp is a git hook, not a build phase |
| `CODE_SIGN_STYLE` | Automatic | `DEVELOPMENT_TEAM` is set to the author's team. Change it to build signed on another account. |
| `SWIFT_COMPILATION_MODE` | wholemodule | Release only |

No entitlements file. No build phases besides the standard Sources, Frameworks and Resources (all empty lists, filled by the synchronized group). The project file was written by hand: its object IDs are `AA000…` placeholders, `objectVersion = 110`.

## Build number

- Standard: `CURRENT_PROJECT_VERSION = git rev-list --count HEAD`. It is an integer that only goes up on a branch, which `CFBundleVersion` and App Store Connect both require. A commit hash would not.
- `Scripts/stamp-build.sh` finds the first `project.pbxproj` within two levels, rewrites every `CURRENT_PROJECT_VERSION = …;` line with `sed`, and fills `commit`, `branch` and `built` in `BuildStamp.swift`. A `+` after the hash means the tree had uncommitted changes other than those two files.
- Hooks `post-commit`, `post-checkout` (only when `$3` is 1, a branch or tag checkout) and `post-merge` run the script. They find the repo with `git rev-parse --show-toplevel`, not from `$0`, because they are copied into `.git/hooks/`.
- `Scripts/install-hooks.sh` copies the hooks and then runs each one. It tests `post-checkout` both ways: with `$3 = 0` it must not change the tree.
- Because `post-commit` runs after the commit is written, each commit's own `project.pbxproj` and `BuildStamp.swift` hold the previous stamp. The working tree is restamped right after. Expect those two files to show as modified after every commit.
- `BuildStamp.number` and `.version` are read from the bundle (`CFBundleVersion`, `CFBundleShortVersionString`), not stamped.

## Testing

- No unit or UI test target. The shared scheme has a Test action with no testables.
- 2026-11-27: `xcodebuild ... -configuration Debug CODE_SIGNING_ALLOWED=NO build` succeeded in Xcode 27.1 on macOS 27.2.1 with no compiler warnings. The only warning was from `appintentsmetadataprocessor` ("no AppIntents.framework dependency found"), which is harmless.
- Manual checks to run after a change **(none of these are recorded as done as of 2026-11-27)**:
  1. First launch asks for Accessibility; the window shows "not allowed yet".
  2. After granting, the window switches to "allowed" within about 1.5 s, without relaunching.
  3. Green button on a Safari, Terminal and Finder window fills to the visible frame.
  4. Option-click on the green button enters Apple's full screen; green button in full screen leaves it.
  5. With two displays, a window fills the display that holds most of it, and the other display stays on.
  6. Fill switch off: green button behaves normally.
  7. Menu bar icon switch shows and hides the icon.
  8. Open at login, then log out and in: the app runs and the window does not appear.
  9. Close the window, open the app again from Applications: the window comes back.

## Known issues and limits

- **Not run-tested end to end (unverified).** The code builds. There is no record of a full manual pass of the checks above.
- **Login-launch detection is unverified** on a real login.
- **No app icon art.** `AppIcon.appiconset` has the size slots but no image files.
- **Not Developer ID signed or notarized.** Needed before handing it out directly.
- **Exact-frame full-screen check.** A normal window sized exactly to a screen's full frame (menu bar area included) is treated as full screen, and its green button passes through.
- **Apps can refuse a size.** AX position and size changes are requests. Windows with a maximum size, or apps that ignore AX, may not fill completely **(unverified per app)**.
- **Main-thread dependency in the tap.** The full-screen check and the fill both call `DispatchQueue.main.sync`. If Fill Screen's main thread is busy, green-button clicks wait. If the wait is long, macOS disables the tap; the callback re-enables it on the next event it receives.
- **Accessibility permission and rebuilds.** macOS keys the permission to the app's code signature. A differently signed rebuild may need permission granted again (general macOS behaviour, not tested here).
- **Swift 5 mode.** Chosen for the C callback on its own thread. Moving to Swift 6 mode will need the cross-thread state reviewed for strict concurrency.

## History

From `git log`. Times are local (-0600).

| Date | Commit | What changed |
|---|---|---|
| 2026-11-09 20:57 | `e62a6ba` | Fill Screen 1.0. First commit, 17 files, 1,444 lines: Xcode project and shared scheme, `FillScreenApp.swift`, `GreenButtonCatcher.swift`, `SettingsView.swift`, `BuildStamp.swift`, `FillScreen_DeveloperNotes.swift`, asset catalog, README, `.gitignore`, and the build-number scripts and hooks. |
| 2026-11-27 | (this commit) | Documentation: README rewritten, this file added, `FillScreen_DeveloperNotes.swift` brought up to date. No code changes. |

Until this point the repository was local only, with no remote.
