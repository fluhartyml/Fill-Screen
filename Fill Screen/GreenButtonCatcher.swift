//
//  GreenButtonCatcher.swift
//  Fill Screen
//
//  Catches a click on any window's green button and fills the window instead of going
//  full screen.
//
//  REM B-184, Michael 2026-11-07: clicking the green button "fills the window top to bottom
//  and left to right, the way Fill does, in every app, instead of going full screen. Your
//  second display stays on. Today double-clicking the title bar is hit or miss."
//
//  HOW (every symbol checked in the macOS 27.0 SDK headers, not from memory):
//    1. CGEvent.tapCreate at the session level, as an active (.defaultTap) tap on left mouse
//       down/up — an active tap may return nil to cancel the click.
//    2. On mouse down, AXUIElementCopyElementAtPosition (system-wide element) asks what is
//       under the pointer. CGEvent.location and AX both use global top-left coordinates.
//    3. If its AXSubrole is kAXFullScreenButtonSubrole or kAXZoomButtonSubrole, it is the
//       green button. Its kAXWindowAttribute is the window.
//    4. Cancel the down (and its matching up), then set the window's kAXPositionAttribute
//       and kAXSizeAttribute to the visible frame of its screen.
//
//  The tap runs on its own thread so a hit test on Fill Screen's own window (whose AX
//  answers come from our main thread) cannot deadlock, and so the window stays responsive.
//

import AppKit
import ApplicationServices

final class GreenButtonCatcher {
    static let shared = GreenButtonCatcher()

    // Shared between the main thread and the tap thread.
    private let lock = NSLock()
    private var _enabled = true
    private var tap: CFMachPort?

    // Tap thread only.
    private var swallowNextMouseUp = false
    private let systemWide = AXUIElementCreateSystemWide()

    // Fills run here, off the tap thread, so the click callback returns at once.
    private let fillQueue = DispatchQueue(label: "com.fluharty.fillscreen.fill")

    private init() {
        // A busy app must not stall every click on the Mac: give up on a hit test quickly.
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
    }

    private var enabled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _enabled
    }

    /// REM B-184.3: "turning it off has to be easy to find." The switch disables the tap
    /// outright, so with it off no click passes through Fill Screen at all.
    func setEnabled(_ on: Bool) {
        lock.lock()
        _enabled = on
        let t = tap
        lock.unlock()
        if let t { CGEvent.tapEnable(tap: t, enable: on) }
    }

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return tap != nil
    }

    /// Installs the tap if Accessibility permission has been given. Returns true when the
    /// tap is installed (now or earlier). Call on the main thread.
    @discardableResult
    func startIfTrusted() -> Bool {
        if isRunning { return true }
        guard AXIsProcessTrusted() else { return false }

        let ready = DispatchSemaphore(value: 0)
        var created = false
        let thread = Thread { [self] in
            let mask = CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
                     | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
            guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                               place: .headInsertEventTap,
                                               options: .defaultTap,
                                               eventsOfInterest: mask,
                                               callback: tapCallback,
                                               userInfo: Unmanaged.passUnretained(self).toOpaque())
            else { ready.signal(); return }

            lock.lock()
            tap = port
            let on = _enabled
            lock.unlock()
            created = true

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: on)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Fill Screen green-button tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return created
    }

    // MARK: - The click

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS switches a tap off if it is ever slow. Switch it back on (if wanted).
            lock.lock(); let t = tap; let on = _enabled; lock.unlock()
            if let t, on { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)

        case .leftMouseUp:
            if swallowNextMouseUp {
                swallowNextMouseUp = false
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .leftMouseDown:
            swallowNextMouseUp = false
            guard enabled else { return Unmanaged.passUnretained(event) }

            // REM B-184.4: "holding Option while you click the green button skips the app
            // and does Apple's own full screen, so you never have to turn it off to get
            // full screen." Option is only a bypass — the switch is the way to turn it off.
            if event.flags.contains(.maskAlternate) { return Unmanaged.passUnretained(event) }

            guard let window = greenButtonWindow(at: event.location) else {
                return Unmanaged.passUnretained(event)
            }
            // A window already in full screen fills its whole screen; a green-button click
            // there means "leave full screen". Let it through.
            if let frame = Self.frame(of: window), Self.isFullScreen(frame) {
                return Unmanaged.passUnretained(event)
            }

            swallowNextMouseUp = true
            fillQueue.async { Self.fill(window) }
            return nil

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    /// The window whose green button is under `point`, or nil if the point is not on one.
    private func greenButtonWindow(at point: CGPoint) -> AXUIElement? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              let element = hit,
              let subrole = Self.string(element, kAXSubroleAttribute),
              subrole == kAXFullScreenButtonSubrole || subrole == kAXZoomButtonSubrole
        else { return nil }

        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    // MARK: - The fill

    /// Sets the window to the visible frame of the screen it is mostly on: below the menu
    /// bar, beside the Dock, the way Window ▸ Fill does. The window stays in its Space, so
    /// the other display stays on.
    private static func fill(_ window: AXUIElement) {
        guard let frame = frame(of: window) else { return }
        let target: CGRect? = DispatchQueue.main.sync {
            guard let screen = screen(for: frame) else { return nil }
            return axRect(fromAppKit: screen.visibleFrame)
        }
        guard let target else { return }

        // Position, size, then position again: some apps clamp a size that would run off
        // the screen from the old position, and the second move settles it.
        setPoint(window, kAXPositionAttribute, target.origin)
        setSize(window, target.size)
        setPoint(window, kAXPositionAttribute, target.origin)
    }

    // MARK: - Coordinates

    /// AX uses global coordinates with the origin at the TOP-left of the primary display and
    /// y growing down; AppKit (NSScreen) puts it at the BOTTOM-left with y growing up.
    /// The primary display is NSScreen.screens[0]. Main thread only.
    private static func axRect(fromAppKit r: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// The screen holding most of the window (main thread only).
    private static func screen(for axFrame: CGRect) -> NSScreen? {
        var best: NSScreen?
        var bestArea: CGFloat = 0
        for screen in NSScreen.screens {
            let overlap = axRect(fromAppKit: screen.frame).intersection(axFrame)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > bestArea { bestArea = area; best = screen }
        }
        return best ?? NSScreen.main
    }

    /// True when the frame covers a whole screen exactly (menu bar area included).
    private static func isFullScreen(_ axFrame: CGRect) -> Bool {
        DispatchQueue.main.sync {
            NSScreen.screens.contains { axRect(fromAppKit: $0.frame) == axFrame }
        }
    }

    // MARK: - AX helpers

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        var pos: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let pos, let size,
              CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }

    private static func setPoint(_ window: AXUIElement, _ attribute: String, _ point: CGPoint) {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return }
        AXUIElementSetAttributeValue(window, attribute as CFString, value)
    }

    private static func setSize(_ window: AXUIElement, _ size: CGSize) {
        var s = size
        guard let value = AXValueCreate(.cgSize, &s) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }
}

/// The C callback the event tap calls. `refcon` is the catcher.
private func tapCallback(proxy: CGEventTapProxy,
                         type: CGEventType,
                         event: CGEvent,
                         refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let catcher = Unmanaged<GreenButtonCatcher>.fromOpaque(refcon).takeUnretainedValue()
    return catcher.handle(type: type, event: event)
}

/// Accessibility permission: the one thing macOS must grant before any click can be caught.
enum AccessibilityAccess {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's own "Fill Screen would like to control this computer" prompt.
    static func askWithPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Opens System Settings ▸ Privacy & Security ▸ Accessibility.
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
