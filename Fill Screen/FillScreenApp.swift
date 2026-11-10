//
//  FillScreenApp.swift
//  Fill Screen
//
//  The app is a hidden helper (LSUIElement = YES in the build settings): no Dock icon and,
//  unless you turn it on, no menu bar icon.
//
//  REM B-184.1, Michael 2026-11-07: "no clutter in the menu bar." It runs as a hidden helper.
//  REM B-184.2: opening the app shows its settings. With the icon hidden, opening the app is
//  always the way back in — that is why the window is shown on launch AND on reopen
//  (AppDelegate), and the menu bar icon is only an extra door, off by default.
//

import AppKit
import ServiceManagement
import SwiftUI

/// UserDefaults keys. One place, so the window, the menu and the catcher agree.
enum Prefs {
    static let fillEnabled = "fillEnabled"          // Green button fills the window
    static let showMenuBarIcon = "showMenuBarIcon"  // Show icon in the menu bar
    static let askedForAccessibility = "askedForAccessibility"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            fillEnabled: true,
            // REM B-184.1 — off by default: "no clutter in the menu bar."
            showMenuBarIcon: false,
            askedForAccessibility: false,
        ])
    }
}

@main
struct FillScreenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(Prefs.showMenuBarIcon) private var showMenuBarIcon = false

    var body: some Scene {
        // The menu bar icon exists only while the switch is on (isInserted).
        MenuBarExtra("Fill Screen",
                     systemImage: "arrow.up.left.and.arrow.down.right",
                     isInserted: $showMenuBarIcon) {
            MenuBarMenu()
        }
    }
}

/// The menu behind the optional menu bar icon. Plain buttons, no overflow menu.
struct MenuBarMenu: View {
    @AppStorage(Prefs.fillEnabled) private var fillEnabled = true

    var body: some View {
        Button("Open Fill Screen") { SettingsWindowController.shared.show() }
            .accessibilityLabel("Open settings")
        Toggle("Green button fills the window", isOn: $fillEnabled)
            .accessibilityLabel("Green button fill")
            .onChange(of: fillEnabled) { _, on in GreenButtonCatcher.shared.setEnabled(on) }
        Divider()
        Button("Quit Fill Screen") { NSApp.terminate(nil) }
            .accessibilityLabel("Quit")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var trustTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        let defaults = UserDefaults.standard
        GreenButtonCatcher.shared.setEnabled(defaults.bool(forKey: Prefs.fillEnabled))

        // REM B-184.5: "It needs Accessibility permission (macOS asks once) to catch the
        // green-button click." Asked on the first launch only; after that the window shows
        // the state and an Open Accessibility Settings button.
        if !AXIsProcessTrusted() && !defaults.bool(forKey: Prefs.askedForAccessibility) {
            defaults.set(true, forKey: Prefs.askedForAccessibility)
            AccessibilityAccess.askWithPrompt()
        }

        // Start catching as soon as permission exists; until then, keep checking quietly.
        // (A permission granted in System Settings does not notify the app.)
        if !GreenButtonCatcher.shared.startIfTrusted() {
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                if GreenButtonCatcher.shared.startIfTrusted() {
                    timer.invalidate()
                    self?.trustTimer = nil
                }
            }
        }

        // REM B-184.2: "Opening it shows its settings." Not when macOS opens it at login —
        // a window at every login would be the clutter B-184.1 forbids.
        if !Self.launchedAsLoginItem() {
            SettingsWindowController.shared.show()
        }
    }

    /// Double-clicking the app in /Applications while it is already running lands here.
    /// REM B-184.2: "With the icon hidden, opening the app is always the way back in."
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return true
    }

    /// Closing the window keeps the helper running — the window is settings, not the app.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// macOS marks a launch at login with keyAELaunchedAsLogInItem ('lgit') in the
    /// kAEOpenApplication event (AERegistry.h). If it is absent, treat it as a normal open.
    private static func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }
}

/// The one settings window, hosted in AppKit so it can be shown from launch, reopen and
/// the menu bar icon alike.
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            let w = NSWindow(contentViewController: hosting)
            w.title = "Fill Screen"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
