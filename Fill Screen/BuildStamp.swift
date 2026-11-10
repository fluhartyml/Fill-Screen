//
//  BuildStamp.swift
//  Fill Screen
//
//  ⚠️ THE VALUES BELOW ARE REWRITTEN BY `Scripts/stamp-build.sh`. Do not hand-edit them.
//  Every build carries CURRENT_PROJECT_VERSION = git rev-list --count HEAD, and the app
//  shows it in the settings window footer: "Fill Screen 1.0 (N)".
//
//  REM Michael, 2026-09-04: "lets make that number the build number of the app from now on
//  so it is uniform viewable in the app in xcode and app store connect."
//  → CLI Claude.Apartment/Workshop/BUILD-NUMBER-STANDARD.md
//

import Foundation

enum BuildStamp {
    /// Short SHA of HEAD when this build was stamped. "+" suffix = uncommitted changes.
    static let commit = "unstamped"

    /// Branch HEAD was on when this build was stamped.
    static let branch = "unstamped"

    /// Local time the stamp was generated — effectively the build time.
    static let built = "unstamped"

    /// True when this binary was never stamped. That is itself the answer: it predates
    /// stamping, so it is older than any stamped build.
    static var isStamped: Bool { commit != "unstamped" }

    /// The build number — `CURRENT_PROJECT_VERSION`, which is the git commit count.
    /// Read from the bundle, not stamped here: one source, nothing to keep in step.
    static var number: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    /// Marketing version.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    /// The line that gets read out loud: "Fill Screen 1.0 (N)".
    static var title: String { "Fill Screen \(version) (\(number))" }

    /// The second line: which commit exactly, and when it was built.
    static var detail: String {
        isStamped ? "Commit \(commit) · \(branch) · built \(built)" : "Unstamped build"
    }
}
