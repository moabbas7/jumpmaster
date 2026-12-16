import Foundation

/// When the connection to the brain drops on its own, the app tries again by
/// itself: at once, then after short, growing waits. Pure, so tests pin it.
public struct ReconnectPolicy: Equatable, Sendable {
    public static let delays: [TimeInterval] = [0, 1, 2, 4, 8]
    public private(set) var attempt = 0

    public init() {}

    /// The wait before the next try, or nil when it is time to stop and show Retry.
    public mutating func next() -> TimeInterval? {
        guard attempt < Self.delays.count else { return nil }
        defer { attempt += 1 }
        return Self.delays[attempt]
    }

    /// A connection came up: the next drop starts from the first delay again.
    public mutating func reset() { attempt = 0 }
}

/// What the talk key does, given the microphone permission. Pure, so tests
/// pin that no state leaves the app "Listening" without an open microphone.
public enum TalkStart: Equatable, Sendable {
    /// Open the microphone and listen.
    case listen
    /// Not answered yet: ask (off the main thread) and show the waiting state. Not listening.
    case ask
    /// Refused or restricted: say so. Not listening.
    case off

    public enum Access: Sendable { case allowed, undecided, refused }

    public static func decide(_ access: Access) -> TalkStart {
        switch access {
        case .allowed: return .listen
        case .undecided: return .ask
        case .refused: return .off
        }
    }
}

/// Which kind of event tap can hear the user (Esc twice, takeover) with the
/// permissions the app has. A listen-only tap needs Input Monitoring; macOS
/// creates it without that permission but leaves it disabled, so it hears
/// nothing. A pass-through tap works with Accessibility, which the app
/// already needs to act. Pure, so tests pin the order.
public enum StopTapPlan: Equatable, Sendable {
    case listenOnly, passThrough

    public static func order(inputMonitoring: Bool, accessibility: Bool) -> [StopTapPlan] {
        var out: [StopTapPlan] = []
        if inputMonitoring { out.append(.listenOnly) }
        if accessibility { out.append(.passThrough) }
        return out
    }
}

/// Whether a line the brain sent reports a failure, so it is drawn in the
/// error style. The brain starts those lines with "Task failed"
/// (server/session.py); tests/test_error_style.py keeps the two in step.
public enum FailureText {
    public static let prefixes = ["Task failed", "Error:"]
    public static func matches(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return prefixes.contains { t.hasPrefix($0) }
    }
}

/// A short line the popover shows after a setting was changed by voice or text.
public struct SettingNote: Equatable, Sendable {
    public static let lifetime: TimeInterval = 6
    public let text: String
    public let at: Date

    public init?(_ message: String?, at: Date = Date()) {
        guard let m = message?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty else { return nil }
        text = m
        self.at = at
    }

    public func visible(at now: Date) -> Bool { now.timeIntervalSince(at) < Self.lifetime }
}
