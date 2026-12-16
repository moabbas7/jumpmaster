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
}
