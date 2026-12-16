import Foundation
import Testing
@testable import JumpmasterClient
@testable import JumpmasterCore

/// No permission request may ever run on the main thread: a system dialog
/// would block the whole app until it is answered.
@Suite(.serialized) @MainActor struct PermissionGateTests {
    /// Swap the system calls for recorders, run, and put them back.
    func withFakeGate(granted: Bool = false, _ body: (_ askedOnMain: @escaping () -> [Bool]) async -> Void) async {
        let ask = PermissionGate.ask, read = PermissionGate.read
        defer { PermissionGate.ask = ask; PermissionGate.read = read }
        let lock = NSLock()
        nonisolated(unsafe) var threads: [Bool] = []
        PermissionGate.ask = { _ in
            lock.lock(); threads.append(Thread.isMainThread); lock.unlock()
            return true
        }
        PermissionGate.read = { _ in granted }
        await body { lock.lock(); defer { lock.unlock() }; return threads }
    }

    @Test func requestFromTheMainThreadAsksOffTheMainThread() async {
        await withFakeGate { asked in
            for kind in PermissionGate.Kind.allCases {
                #expect(Thread.isMainThread)
                let ok = await withCheckedContinuation { c in
                    PermissionGate.request(kind) { ok in
                        #expect(Thread.isMainThread)  // the answer comes back on the main thread
                        c.resume(returning: ok)
                    }
                }
                #expect(ok)
            }
            #expect(asked() == [false, false, false])
        }
    }

    @Test func askingOnTheMainThreadIsRefusedAndCounted() async {
        await withFakeGate(granted: false) { asked in
            let before = PermissionGate.mainThreadViolations
            for kind in PermissionGate.Kind.allCases {
                #expect(PermissionGate.perform(kind) == false)  // only the current state, no dialog
            }
            #expect(asked().isEmpty)
            #expect(PermissionGate.mainThreadViolations == before + 3)
        }
    }

    @Test func requestReturnsAtOnceWhileTheDialogIsUp() async {
        let ask = PermissionGate.ask
        defer { PermissionGate.ask = ask }
        let dialog = DispatchSemaphore(value: 0)
        PermissionGate.ask = { _ in dialog.wait(); return true }  // a dialog nobody answers yet
        nonisolated(unsafe) var answered = false
        let started = Date()
        PermissionGate.request(.microphone) { _ in answered = true }
        #expect(Date().timeIntervalSince(started) < 0.2)  // the caller was not blocked
        try? await Task.sleep(for: .milliseconds(150))
        #expect(!answered)
        dialog.signal()
        for _ in 0..<100 where !answered { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(answered)
    }

    @Test func theMicrophoneIsNotOpenedBeforeAccessIsGranted() {
        // Opening the input node is what raises the microphone dialog.
        let mic = MicStreamer()
        mic.allowed = { false }
        #expect(throws: MicStreamer.Failure.self) { try mic.start() }
        #expect(!mic.running)
    }

    @Test func screenContentIsNotReadBeforeAccessIsGranted() async {
        await withFakeGate(granted: false) { _ in
            await #expect(throws: ScreenCapturer.NotAllowed.self) { _ = try await ScreenCapturer.shareableContent() }
        }
    }

    @Test func everyKindHasWaitingAndOffWords() {
        for kind in PermissionGate.Kind.allCases {
            #expect(kind.waiting.contains(kind.name))
            #expect(kind.off.contains("System Settings"))
            #expect(kind.pane.hasPrefix("Privacy_"))
        }
    }

    /// Seen live: Accessibility off, Background mode, and the task said
    /// "Clicked" while nothing happened. Input is refused instead.
    @Test func inputIsRefusedNotFakedWhenAccessibilityIsOff() async {
        var cfg = SessionConfig()
        cfg.mode = .background
        cfg.inputTap = false
        let s = ClientSession(config: cfg, overlay: nil)
        s.latest = Mapping(shotW: 1000, shotH: 500, display: DisplayGeometry(id: 1, x: 0, y: 0, widthPt: 500, heightPt: 250, scale: 2))
        s.inputAllowed = { false }
        var asked: [PermissionGate.Kind] = []
        var done: [(String, ExecOutcome)] = []
        s.events.permission = { asked.append($0) }
        s.events.commandDone = { c, out in done.append((c.line, out)) }
        s.queue = [WireCommand(cmdID: "c0", line: "click 10 10", mode: "background"),
                   WireCommand(cmdID: "c1", line: "type \"Ada\"", mode: "background")]
        s.pump()
        for _ in 0..<300 where done.count < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(done.count == 2)
        #expect(done.allSatisfy { !$0.1.ok && $0.1.error == ClientSession.accessibilityOff })
        #expect(s.executor.postedCount == 0)
        #expect(asked == [.accessibility, .accessibility])
    }

    @Test func aDryRunNeedsNoAccessibility() async {
        var cfg = SessionConfig()
        cfg.mode = .dryRun
        cfg.inputTap = false
        let s = ClientSession(config: cfg, overlay: nil)
        s.latest = Mapping(shotW: 1000, shotH: 500, display: DisplayGeometry(id: 1, x: 0, y: 0, widthPt: 500, heightPt: 250, scale: 2))
        s.inputAllowed = { false }
        var done: [ExecOutcome] = []
        s.events.commandDone = { _, out in done.append(out) }
        s.queue = [WireCommand(cmdID: "c0", line: "click 10 10", mode: "dry-run")]
        s.pump()
        for _ in 0..<300 where done.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(done.first?.ok == true)
    }

    /// Seen live: the tap existed but macOS had it disabled, so Esc twice did
    /// nothing while a task ran. The app now refuses to act without a working stop.
    @Test func inputIsRefusedWhileEscTwiceCannotBeHeard() async {
        var cfg = SessionConfig()
        cfg.mode = .background
        cfg.inputTap = false
        let s = ClientSession(config: cfg, overlay: nil)
        s.latest = Mapping(shotW: 1000, shotH: 500, display: DisplayGeometry(id: 1, x: 0, y: 0, widthPt: 500, heightPt: 250, scale: 2))
        s.requireStop = true
        s.stopWorking = { false }
        var told = 0
        var done: [ExecOutcome] = []
        s.events.stopUnavailable = { told += 1 }
        s.events.commandDone = { _, out in done.append(out) }
        s.queue = [WireCommand(cmdID: "c0", line: "click 10 10", mode: "background")]
        s.pump()
        for _ in 0..<300 where done.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(done.first?.ok == false && done.first?.error == ClientSession.stopUnavailable)
        #expect(s.executor.postedCount == 0 && told == 1)
    }

    @Test func aTapThatIsNotInstalledIsNotWorking() {
        #expect(!UserInputTap(clock: SessionClock()).working)
    }

    @Test func escFromTheHotKeyCountsLikeEscFromTheTap() {
        // Twice within a second stops everything; once does not.
        let tap = UserInputTap(clock: SessionClock())
        var decisions: [InputArbiter.Decision] = []
        var escapes = 0
        tap.onDecision = { d, _ in decisions.append(d) }
        tap.onEscape = { escapes += 1 }
        tap.handle(ObservedInput(kind: .keyDown, keyCode: Keys.escapeKeyCode, time: 10.0))
        #expect(decisions.isEmpty && escapes == 1)
        tap.handle(ObservedInput(kind: .keyDown, keyCode: Keys.escapeKeyCode, time: 10.3))
        #expect(decisions == [.killAll] && escapes == 2)
    }

    /// Seen live: the Dock's window fills the screen on current macOS, so
    /// every Drive click in Private mode was refused as "Blocked by Dock".
    @Test func aFullScreenDockWindowBlocksOnlyItsOwnStrip() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let usable = CGRect(x: 0, y: 30, width: 1440, height: 790)  // menu bar on top, Dock strip at the bottom
        let info: [[String: Any]] = [
            ["kCGWindowOwnerName": "Dock", "kCGWindowOwnerPID": 300, "kCGWindowLayer": 20, "kCGWindowAlpha": 1.0,
             "kCGWindowBounds": ["X": CGFloat(0), "Y": 0, "Width": 1440, "Height": 900]],
            ["kCGWindowOwnerName": "FixtureApp", "kCGWindowOwnerPID": 500, "kCGWindowLayer": 0, "kCGWindowAlpha": 1.0,
             "kCGWindowBounds": ["X": CGFloat(980), "Y": 416, "Width": 420, "Height": 368]],
        ]
        func top(_ x: Double, _ y: Double, _ stack: [StackedWindow]) -> StackedWindow? {
            stack.first { x >= $0.x && x < $0.x + $0.w && y >= $0.y && y < $0.y + $0.h }
        }
        let fixed = Executor.clickStack(info, target: 500, own: 700, ownClickThrough: [], ownTakingClicks: [], screens: [(screen, usable)])
        #expect(top(1156, 513, fixed)?.isTarget == true)  // the search field is reachable
        #expect(top(700, 860, fixed)?.owner == "Dock")  // the Dock strip still blocks
        // Without screen sizes nothing is assumed: the Dock window blocks whole, as before.
        let old = Executor.clickStack(info, target: 500, own: 700, ownClickThrough: [], ownTakingClicks: [])
        #expect(top(1156, 513, old)?.owner == "Dock")
        // A Dock window that does not fill the screen (a stack, a menu) blocks whole.
        var small = info
        small[0]["kCGWindowBounds"] = ["X": CGFloat(1000), "Y": 400, "Width": 300, "Height": 300]
        let stack = Executor.clickStack(small, target: 500, own: 700, ownClickThrough: [], ownTakingClicks: [], screens: [(screen, usable)])
        #expect(top(1156, 513, stack)?.owner == "Dock")
    }
}
