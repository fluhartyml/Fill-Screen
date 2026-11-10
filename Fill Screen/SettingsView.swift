//
//  SettingsView.swift
//  Fill Screen
//
//  The whole app, as you see it: three switches, the Accessibility state, and the build.
//
//  REM B-184.2: "Opening it shows its settings, three switches: Green button fills the
//  window · Show icon in the menu bar · Open at login."
//  REM B-184.3: "turning it off has to be easy to find. Login Items is for power users, so
//  the app window is the main place, and Login Items and Accessibility are only backups."
//
//  Text is 18 pt or larger and scales with the system text size (@ScaledMetric). Every
//  control has a short accessibility label. No overflow menus; nothing needs a modifier key.
//

import Combine
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(Prefs.fillEnabled) private var fillEnabled = true
    @AppStorage(Prefs.showMenuBarIcon) private var showMenuBarIcon = false

    @State private var trusted = AccessibilityAccess.isTrusted
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 18
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 28

    /// Permission and Login Items can change in System Settings while the window is open.
    private let refresh = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Fill Screen")
                .font(.system(size: titleSize, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            Text("Click a window's green button and the window fills the screen, top to bottom and left to right. Hold Option while you click to go full screen instead.")
                .font(.system(size: bodySize))
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Toggle("Green button fills the window", isOn: $fillEnabled)
                .accessibilityLabel("Green button fill")
                .accessibilityInputLabels(["Green button fill", "Green button fills the window"])
                .onChange(of: fillEnabled) { _, on in GreenButtonCatcher.shared.setEnabled(on) }

            Toggle("Show icon in the menu bar", isOn: $showMenuBarIcon)
                .accessibilityLabel("Menu bar icon")
                .accessibilityInputLabels(["Menu bar icon", "Show icon in the menu bar"])

            Toggle("Open at login", isOn: loginBinding)
                .accessibilityLabel("Open at login")

            if loginStatus == .requiresApproval {
                Text("Open at login is waiting for your OK in System Settings ▸ Login Items.")
                    .font(.system(size: bodySize))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let loginError {
                Text(loginError)
                    .font(.system(size: bodySize))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            accessibilitySection

            Divider()

            // REM B-184.3 — the backups, named so they can be found.
            Text("You can also turn Fill Screen off in System Settings: remove it from Login Items, or switch it off under Accessibility.")
                .font(.system(size: bodySize))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    .accessibilityLabel("Login Items")
                Spacer()
                // A hidden helper has no Dock icon, so quitting gets its own button.
                Button("Quit Fill Screen") { NSApp.terminate(nil) }
                    .accessibilityLabel("Quit")
            }

            Divider()

            footer
        }
        .toggleStyle(.switch)
        .font(.system(size: bodySize))
        .controlSize(.large)
        .padding(24)
        .frame(width: 560)
        .onReceive(refresh) { _ in refreshState() }
        .onAppear { refreshState() }
    }

    // MARK: - Accessibility permission

    @ViewBuilder private var accessibilitySection: some View {
        HStack(spacing: 10) {
            Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(trusted ? .green : .orange)
                .accessibilityHidden(true)
            Text(trusted ? "Accessibility: allowed" : "Accessibility: not allowed yet")
                .font(.system(size: bodySize, weight: .semibold))
        }
        .accessibilityElement(children: .combine)

        // REM B-184.5: "It needs Accessibility permission (macOS asks once) to catch the
        // green-button click."
        if !trusted {
            Text("Fill Screen needs Accessibility permission to catch the green button. Turn on Fill Screen in the list, then come back here.")
                .font(.system(size: bodySize))
                .fixedSize(horizontal: false, vertical: true)
        }

        Button("Open Accessibility Settings") { AccessibilityAccess.openSettings() }
            .accessibilityLabel("Accessibility settings")
            .accessibilityInputLabels(["Accessibility settings", "Open Accessibility Settings"])
    }

    // MARK: - Footer: build number and credits

    @ViewBuilder private var footer: some View {
        // REM the build number standard: "uniform viewable in the app in xcode and app
        // store connect." Fill Screen 1.0 (N), N = git commit count.
        Text(BuildStamp.title)
            .font(.system(size: bodySize, weight: .semibold))
            .textSelection(.enabled)
        Text(BuildStamp.detail)
            .font(.system(size: bodySize))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
        Text("Uses no third-party code. Its copyright covers original work only and claims none of anyone else's.")
            .font(.system(size: bodySize))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Open at login

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { loginStatus == .enabled || loginStatus == .requiresApproval },
            set: { on in
                loginError = nil
                do {
                    if on { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                } catch {
                    loginError = "Open at login could not be changed: \(error.localizedDescription)"
                }
                loginStatus = SMAppService.mainApp.status
            }
        )
    }

    private func refreshState() {
        trusted = AccessibilityAccess.isTrusted
        loginStatus = SMAppService.mainApp.status
        if trusted { GreenButtonCatcher.shared.startIfTrusted() }
    }
}
