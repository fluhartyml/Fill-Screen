//
//  FillScreen_DeveloperNotes.swift
//  Fill Screen
//
//  Developer Notes — persistent memory for whoever works on this next. Comment-only file.
//  Created: 2026 NOV 09 (Claude Code)
//

// ============================================================================
// MARK: - PROJECT IDENTITY
// ============================================================================
//
//  Name:           Fill Screen  (working name — Michael, B-184.6, 2026-11-09:
//                  "'Fill Screen' should be the working name.")
//  Bundle ID:      com.fluharty.fillscreen
//  Platform:       macOS, deployment target 27.0 (the SDK it was created with)
//  Language:       Swift 5 mode, SwiftUI app lifecycle + a little AppKit
//  Distribution:   direct download (download.com), NOT the Mac App Store
//  Sandbox:        OFF (ENABLE_APP_SANDBOX = NO). Hardened runtime ON for Developer ID later.
//  Signing:        not signed yet — Developer ID is a later step.
//  Location:       /Users/michaelfluharty/Developer.complex/Fill Screen/
//  Spec:           Amber sheet B-184 … B-184.6, all LOCKED 2026-11-09
//                  (~/Desktop/Amber Sheets/Amber-Sheet-ALL-A-to-F-2026-11-09.html)
//  Third-party:    none.

// ============================================================================
// MARK: - REM HISTORY — THE SPEC IN HIS WORDS
// ============================================================================
//
//  B-184 (his idea, 2026-11-07): clicking the green button "fills the window top to bottom
//  and left to right, the way Fill does, in every app, instead of going full screen. Your
//  second display stays on. Today double-clicking the title bar is hit or miss: with Zoom,
//  each app picks its own size (Terminal fills all four directions, Safari only top to
//  bottom)."
//
//  B-184.1 (his word, 2026-11-07; locked 2026-11-09 "yes lock all four"):
//  "no clutter in the menu bar. It runs as a hidden helper."
//      → LSUIElement = YES. Menu bar icon OFF by default.
//
//  B-184.2 (his design, 2026-11-07; locked): "the app lives in the Applications folder.
//  Opening it shows its settings, three switches: Green button fills the window · Show icon
//  in the menu bar · Open at login. With the icon hidden, opening the app is always the way
//  back in."
//      → Window shown on launch and on reopen (applicationShouldHandleReopen).
//
//  B-184.3 (his word, 2026-11-07; locked): "turning it off has to be easy to find. Login
//  Items is for power users, so the app window is the main place, and Login Items and
//  Accessibility are only backups."
//      → The first switch disables the event tap outright. Backups named in the window,
//        with a Login Items button and an Open Accessibility Settings button.
//
//  B-184.4 (Claude's proposal; locked): "holding Option while you click the green button
//  skips the app and does Apple's own full screen, so you never have to turn it off to get
//  full screen."
//      → Option is ONLY a bypass. Nothing in the app needs a modifier key.
//
//  B-184.5 (his word, 2026-11-09: "download.com will."): "Signed and handed out directly,
//  through download.com, not the Mac App Store. It needs Accessibility permission (macOS
//  asks once) to catch the green-button click."
//
//  B-184.6 (2026-11-09): "'Fill Screen' should be the working name."

// ============================================================================
// MARK: - HOW THE CLICK IS CAUGHT  (GreenButtonCatcher.swift)
// ============================================================================
//
//  1. CGEvent.tapCreate(.cgSessionEventTap, .headInsertEventTap, .defaultTap) on
//     leftMouseDown + leftMouseUp, on its own thread with its own run loop.
//     An ACTIVE tap (not .listenOnly) is required: returning nil cancels the click.
//     Creating it needs Accessibility permission; until granted, the app re-checks every
//     2 s (AppDelegate) and every 1.5 s while the window is open.
//  2. Mouse down → AXUIElementCopyElementAtPosition(system-wide, x, y). CGEvent.location
//     and AX share global top-left coordinates, so no conversion is needed for the hit test.
//     Messaging timeout 0.25 s so a hung app cannot stall clicks.
//  3. AXSubrole == kAXFullScreenButtonSubrole or kAXZoomButtonSubrole → the green button.
//     (Zoom is included so windows that cannot go full screen fill too — "in every app".)
//     Its kAXWindowAttribute is the window.
//  4. Option held → pass through untouched (B-184.4).
//     Window already covering a whole screen exactly (it is in full screen) → pass through,
//     so the green button still means "leave full screen".
//  5. Otherwise cancel the down AND its matching up, then on a background queue set
//     kAXPositionAttribute / kAXSizeAttribute to NSScreen.visibleFrame of the screen holding
//     most of the window, converted to AX top-left coordinates:
//        axY = primaryScreen.frame.height − visibleFrame.maxY
//     Position → size → position again (some apps clamp size from the old position).
//
//  WHY A SEPARATE THREAD: AX queries about Fill Screen's OWN window are answered by our
//  main thread. A tap on the main thread hit-testing our own settings window would wait on
//  itself until the AX timeout. Off the main thread it just works.
//
//  WHY NOT kAX "AXFullScreen": there is no such constant in the macOS 27.0 SDK headers, so
//  the full-screen check compares the window's frame with the screen's whole frame instead.

// ============================================================================
// MARK: - THINGS THE SPEC DID NOT SETTLE (Claude's calls, 2026-11-09)
// ============================================================================
//
//  • At login the window is NOT shown (keyAELaunchedAsLogInItem in the open event), so the
//    helper starts silently. Not yet verified on a real login with SMAppService.mainApp.
//  • The Accessibility prompt is shown once, on the first launch only.
//  • A "Quit Fill Screen" button sits in the window: a hidden helper has no Dock icon.
//  • Fills to the exact visible frame (no margins), even if macOS's tiling margins are on.
//  • Swift 5 language mode (simplest for a C event-tap callback on its own thread).

// ============================================================================
// MARK: - BUILD NUMBER STANDARD
// ============================================================================
//
//  CURRENT_PROJECT_VERSION = git rev-list --count HEAD, written by Scripts/stamp-build.sh
//  from the post-commit / post-checkout / post-merge hooks. Run Scripts/install-hooks.sh on
//  every clone. Shown in the window footer as "Fill Screen 1.0 (N)" plus the commit.
//  → CLI Claude.Apartment/Workshop/BUILD-NUMBER-STANDARD.md

// ============================================================================
// MARK: - DOCS  (added 2026-11-27, Claude Code)
// ============================================================================
//
//  README.md            what the app does, requirements, build/run, scripts, layout,
//                       third-party code (none), copyright.
//  DEVELOPER-NOTES.md   the long form of this file: architecture, the fill step by step,
//                       build settings, build number, testing, known issues, history.
//  Keep all three in step when anything changes.

// ============================================================================
// MARK: - FILE MAP  (added 2026-11-27)
// ============================================================================
//
//  FillScreenApp.swift       Prefs (UserDefaults keys), FillScreenApp (@main; only scene is a
//                            MenuBarExtra shown while showMenuBarIcon is on), MenuBarMenu,
//                            AppDelegate, SettingsWindowController.
//  GreenButtonCatcher.swift  GreenButtonCatcher (tap, hit test, fill), tapCallback (C),
//                            AccessibilityAccess (trusted / prompt / open Settings).
//  SettingsView.swift        the settings window. Refreshes Accessibility + Login Items
//                            state every 1.5 s. Open at login = SMAppService.mainApp.
//  BuildStamp.swift          commit / branch / built, rewritten by Scripts/stamp-build.sh.
//  The project uses a file-system synchronized group: any file in "Fill Screen/" is in
//  the target automatically. project.pbxproj was hand-written (AA000… object IDs).

// ============================================================================
// MARK: - BUILD CHECK  (2026-11-27)
// ============================================================================
//
//  xcodebuild -scheme "Fill Screen" -configuration Debug CODE_SIGNING_ALLOWED=NO build
//  → BUILD SUCCEEDED, Xcode 27.1, macOS 27.2.1, no compiler warnings. Only the harmless
//    appintentsmetadataprocessor "no AppIntents.framework dependency" note.
//  No test target. The scheme's Test action has no testables.
//  Manual end-to-end run: NOT recorded as done yet. Checklist in DEVELOPER-NOTES.md.

// ============================================================================
// MARK: - KNOWN ISSUES  (2026-11-27)
// ============================================================================
//
//  • Login launch without a window: unverified on a real login (see above).
//  • AppIcon.appiconset has slots but no image files.
//  • Not Developer ID signed or notarized yet. DEVELOPMENT_TEAM is the author's team.
//  • isFullScreen() is an exact frame match: a normal window sized exactly to a screen's
//    whole frame is treated as full screen and its click passes through.
//  • AX position/size are requests; apps with a max window size may not fill fully
//    (unverified per app).
//  • The tap thread calls DispatchQueue.main.sync (isFullScreen, fill). A busy main
//    thread delays green-button clicks; a long delay makes macOS disable the tap, which
//    the callback re-enables on .tapDisabledByTimeout.
//  • After every commit, project.pbxproj and BuildStamp.swift show as modified: that is
//    post-commit restamping the working tree. Each commit holds the previous stamp.

// ============================================================================
// MARK: - HISTORY  (from git log)
// ============================================================================
//
//  2026-11-09 20:57  e62a6ba  Fill Screen 1.0 — first commit, 17 files.
//  2026-11-27                 Docs: README rewritten, DEVELOPER-NOTES.md added, this file
//                             updated. No code changes.
