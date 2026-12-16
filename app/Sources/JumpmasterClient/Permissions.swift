import AppKit
import ApplicationServices
import AVFoundation
import CoreGraphics

/// The one place Jumpmaster asks macOS for a permission.
///
/// Asking can show a system dialog, and the call does not return until the
/// user answers it. So a request never runs on the main thread: `request`
/// hops to its own queue and calls back on the main thread, and `perform`
/// refuses to ask when it finds itself on the main thread (it records the
/// mistake and only reads the current state). The raw system calls that can
/// prompt appear in this file only; tests/test_permission_guard.py fails if
/// one is written anywhere else.
public enum PermissionGate {
    public enum Kind: String, CaseIterable, Sendable {
        case microphone, screenRecording, accessibility

        public var name: String {
            switch self {
            case .microphone: return "Microphone"
            case .screenRecording: return "Screen Recording"
            case .accessibility: return "Accessibility"
            }
        }

        /// The System Settings pane for it.
        public var pane: String {
            switch self {
            case .microphone: return "Privacy_Microphone"
            case .screenRecording: return "Privacy_ScreenCapture"
            case .accessibility: return "Privacy_Accessibility"
            }
        }

        /// What the app shows while the system dialog is up.
        public var waiting: String { "Waiting for you to allow \(name)" }

        /// What the app shows when it is off.
        public var off: String { "\(name) is off for Jumpmaster. Turn it on in System Settings > Privacy & Security." }
    }

    static let queue = DispatchQueue(label: "io.github.moabbas7.jumpmaster.permissions", qos: .userInitiated)
    private static let lock = NSLock()
    private static var violationCount = 0

    /// Requests that were asked to run on the main thread. Stays 0; tests read it.
    public static var mainThreadViolations: Int {
        lock.lock()
        defer { lock.unlock() }
        return violationCount
    }

    /// The call that may prompt. Tests replace it; it is always called off the main thread.
    public static var ask: (Kind) -> Bool = system
    /// The current state, never prompting. Tests replace it.
    public static var read: (Kind) -> Bool = current

    /// Whether it is allowed now. Never prompts, safe on any thread.
    public static func granted(_ kind: Kind) -> Bool { read(kind) }

    /// Ask for it without blocking the caller; `done` runs on the main thread.
    public static func request(_ kind: Kind, done: @escaping (Bool) -> Void) {
        queue.async {
            let ok = perform(kind)
            DispatchQueue.main.async { done(ok) }
        }
    }

    public static func request(_ kind: Kind) async -> Bool {
        await withCheckedContinuation { c in request(kind) { c.resume(returning: $0) } }
    }

    /// Ask now, on this thread. On the main thread it does not ask: it counts
    /// the mistake and returns the current state, so the app can never hang
    /// on a permission dialog.
    public static func perform(_ kind: Kind) -> Bool {
        if Thread.isMainThread {
            lock.lock()
            violationCount += 1
            lock.unlock()
            NSLog("Jumpmaster: permission request for %@ refused on the main thread", kind.rawValue)
            return granted(kind)
        }
        return ask(kind)
    }

    /// Open its pane in System Settings. macOS lists an app there only after
    /// the app has asked, so this asks first (off the main thread).
    public static func openSettings(_ kind: Kind) {
        request(kind) { ok in
            guard !ok, let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(kind.pane)") else { return }
            NSWorkspace.shared.open(u)
        }
    }

    static func current(_ kind: Kind) -> Bool {
        switch kind {
        case .microphone: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .screenRecording: return CGPreflightScreenCaptureAccess()
        case .accessibility: return AXIsProcessTrusted()
        }
    }

    static func system(_ kind: Kind) -> Bool {
        switch kind {
        case .microphone:
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { return current(kind) }
            let done = DispatchSemaphore(value: 0)
            var ok = false
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                ok = granted
                done.signal()
            }
            done.wait()
            return ok
        case .screenRecording:
            return CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
        case .accessibility:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
    }
}
