import Foundation

/// What starting Jumpmaster from the Dock icon or the open shortcut does.
/// The same gesture starts a session and stops one (a toggle): with a task
/// running it stops the task, otherwise it opens the command box (or
/// onboarding, before the first run). Pure, so it is tested without AppKit.
public enum SessionEntry: Equatable {
    case onboarding
    case open
    case stop

    public static func action(onboarded: Bool, taskRunning: Bool) -> SessionEntry {
        if !onboarded { return .onboarding }
        return taskRunning ? .stop : .open
    }
}
