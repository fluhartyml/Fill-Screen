# Fill Screen

Version 1.0 · macOS

Click a window's green button and the window fills your screen, top to bottom and left to right, the way Window ▸ Fill does. It works in every app. It does not go full screen, so the window stays in its Space and your other display stays on.

## What it does

- **Green button fills the window.** Fill Screen catches a click on any window's green button, cancels it, and sizes the window to its screen's visible area: below the menu bar and beside the Dock.
- **Option is the bypass.** Hold Option while you click the green button to get Apple's own full screen instead.
- **Leaving full screen still works.** If a window already covers a whole screen exactly, the click goes through, so the green button takes it out of full screen as usual.
- **Multiple displays.** The window fills the display that holds most of it.
- **Hidden helper.** No Dock icon. No menu bar icon unless you turn one on.

## Requirements

- macOS 27.0 or later (the project's deployment target).
- Xcode 27 to build. The project was created with Xcode 27.0 and builds without errors in Xcode 27.1.
- Accessibility permission, granted in System Settings. Without it the app cannot see or cancel clicks.

## Build and run

1. Clone the repository.
2. Install the git hooks once per clone:
   ```sh
   sh Scripts/install-hooks.sh
   ```
   This sets the build number (see Scripts below). The app builds without it, but its build number will not match the commit.
3. Open `Fill Screen.xcodeproj` in Xcode.
4. In the target's Signing & Capabilities, choose your own development team. The project ships with its author's team selected.
5. Choose the **Fill Screen** scheme and press Run.

Command-line build, unsigned:

```sh
xcodebuild -project "Fill Screen.xcodeproj" -scheme "Fill Screen" -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

macOS ties Accessibility permission to the app's signature and location. A rebuilt or moved copy may need permission granted again.

## Using it

1. Put Fill Screen in your Applications folder and open it.
2. macOS asks once for Accessibility permission. Allow it in System Settings ▸ Privacy & Security ▸ Accessibility.
3. The settings window opens. It has three switches:
   - **Green button fills the window** (on by default)
   - **Show icon in the menu bar** (off by default)
   - **Open at login**
4. Below the switches it shows whether Accessibility is allowed, with an **Open Accessibility Settings** button.
5. Close the window. Fill Screen keeps running in the background.

To get back to the settings, open the app again from Applications, or use the menu bar icon if you turned it on. The menu bar icon's menu has Open Fill Screen, the fill switch, and Quit.

When macOS opens Fill Screen at login, it starts without showing its window.

The footer of the settings window shows the version and build, for example `Fill Screen 1.0 (2)`, and the commit it was built from.

## Turning it off

- In the settings window, turn off **Green button fills the window**. This switches the click catcher off completely.
- Or click **Quit Fill Screen**.
- Backups in System Settings: remove Fill Screen from Login Items, or switch it off under Accessibility. The settings window has a **Login Items** button that opens that page.

## Scripts

All scripts are POSIX `sh` and live in `Scripts/`.

| Script | What it does |
|---|---|
| `install-hooks.sh` | Copies the three hooks below into `.git/hooks/`, makes them executable, then runs each one to prove it works. Run once per clone. |
| `stamp-build.sh` | Sets `CURRENT_PROJECT_VERSION` in `project.pbxproj` to the git commit count (`git rev-list --count HEAD`). Writes the short commit hash, branch and stamp time into `Fill Screen/BuildStamp.swift`. Adds `+` to the hash when the tree has other uncommitted changes. |
| `post-commit` | Git hook. Runs `stamp-build.sh` after every commit. |
| `post-checkout` | Git hook. Runs `stamp-build.sh` after a branch or tag checkout. Does nothing on a single-file checkout. |
| `post-merge` | Git hook. Runs `stamp-build.sh` after a merge or pull. |

The stamp is written by hooks, not by an Xcode build phase, because the project uses user script sandboxing, and a sandboxed build phase cannot read `.git`.

After a commit, `project.pbxproj` and `BuildStamp.swift` show as modified in the working tree. That is the stamp for the new commit. It is expected.

## Project layout

```
Fill Screen.xcodeproj/                 Xcode project, one app target, shared scheme
Fill Screen/
  FillScreenApp.swift                  App entry point, app delegate, settings window, menu bar menu, preferences keys
  GreenButtonCatcher.swift             Event tap, green-button hit test, the fill, Accessibility helpers
  SettingsView.swift                   The settings window (SwiftUI)
  BuildStamp.swift                     Build number and commit shown in the footer (written by stamp-build.sh)
  FillScreen_DeveloperNotes.swift      Developer notes as comments (no code)
  Assets.xcassets/                     App icon and accent color slots
Scripts/                               Build-number script and git hooks
DEVELOPER-NOTES.md                     How it works inside, build settings, known issues, history
README.md                              This file
```

## Third-party code

None. Fill Screen uses only Apple's system frameworks (AppKit, SwiftUI, ServiceManagement, ApplicationServices, Combine, Foundation). It has no Swift packages, CocoaPods, Carthage or other dependencies.

Tools used to build it, none of which are included in the app:

| Tool | Author | License |
|---|---|---|
| Xcode and the macOS SDK | Apple Inc. | Xcode and Apple SDKs Agreement |
| Git | The Git project (Linus Torvalds and contributors) | GPL-2.0 |
| `sh`, `sed`, `find`, `date` (used by the scripts) | Shipped with macOS by Apple; derived from FreeBSD and other open-source projects | Various open-source licenses, mainly BSD |

Michael Fluharty's copyright covers his original work only and claims none of the work of Apple, the Git project, or any other third party.

## Copyright

Copyright © 2026 Michael Fluharty.

No license file is included.
