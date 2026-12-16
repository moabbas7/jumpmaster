"""No macOS permission request may run on the main thread.

A request can raise a system dialog, and the call does not return until the
user answers it. Every request therefore goes through PermissionGate
(app/Sources/JumpmasterClient/Permissions.swift), which asks on its own queue.
This guard fails when a call that can raise a dialog is written anywhere else,
or when the two calls that raise one implicitly lose their "already granted" guard.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "app" / "Sources"
GATE = SOURCES / "JumpmasterClient" / "Permissions.swift"

# Calls that show (or can show) a system permission dialog.
PROMPTING = [
    "AVCaptureDevice.requestAccess",
    "CGRequestScreenCaptureAccess",
    "AXIsProcessTrustedWithOptions",
    "kAXTrustedCheckOptionPrompt",
    "AXTrustedCheckOptionPrompt",
    "requestRecordPermission",
    "SFSpeechRecognizer.requestAuthorization",
    "IOHIDRequestAccess",
    "CGRequestListenEventAccess",
    "CGRequestPostEventAccess",
]


def swift_files() -> list[Path]:
    files = sorted(SOURCES.rglob("*.swift"))
    assert len(files) > 40, "the Swift sources moved; fix this guard"
    return files


def code(path: Path) -> str:
    """The file without // comments, so prose may name the calls."""
    return "\n".join(line.split("//")[0] for line in path.read_text(encoding="utf-8").splitlines())


@pytest.mark.parametrize("call", PROMPTING)
def test_prompting_calls_live_only_in_the_gate(call: str) -> None:
    where = [str(p.relative_to(ROOT)) for p in swift_files() if p != GATE and call in code(p)]
    assert not where, f"{call} can raise a system dialog: call PermissionGate.request instead, in {where}"


def test_the_gate_asks_off_the_main_thread() -> None:
    src = code(GATE)
    # The raw calls sit in system(), reached only through `ask`, which perform() refuses on the main thread.
    assert re.search(r"if Thread\.isMainThread \{[^}]*violationCount \+= 1", src, re.S)
    perform = src[src.index("public static func perform") : src.index("public static func openSettings")]
    assert perform.index("Thread.isMainThread") < perform.index("return ask(kind)")
    assert len(re.findall(r"\bsystem\(", src)) == 1, "system() may only be the default value of `ask`"
    assert len(re.findall(r"\bask\(kind\)", src)) == 1, "only perform() may ask"
    request = src[src.index("public static func request") : src.index("public static func perform")]
    assert "queue.async" in request and "DispatchQueue.main.async" in request


def test_the_microphone_is_opened_only_after_it_is_allowed() -> None:
    # AVAudioEngine.inputNode raises the microphone dialog and blocks until it is answered.
    users = [p for p in swift_files() if ".inputNode" in code(p)]
    assert [p.name for p in users] == ["Audio.swift"]
    src = code(users[0])
    start = src[src.index("public func start() throws") :]
    assert start.index("guard allowed() else") < start.index(".inputNode")


def test_screen_content_is_read_only_after_it_is_allowed() -> None:
    # SCShareableContent raises the Screen Recording dialog when access is off.
    call = "SCShareableContent.excludingDesktopWindows"
    users = [p for p in swift_files() if call in code(p)]
    assert [p.name for p in users] == ["Capture.swift"]
    src = code(users[0])
    assert src.count(call) == 1, "read screen content through ScreenCapturer.shareableContent()"
    helper = src[src.index("static func shareableContent()") :]
    assert helper.index("PermissionGate.granted(.screenRecording)") < helper.index(call)
    for other in ("CGWindowListCreateImage", "CGDisplayCreateImage", "SCScreenshotManager"):
        assert not [p.name for p in swift_files() if other in code(p)], other


def test_the_talk_key_never_listens_without_the_microphone() -> None:
    src = code(SOURCES / "JumpmasterApp" / "AppState.swift")
    # Both places that open the microphone check first, and nothing sets "listening" before the check.
    assert src.count("try mic.start()") == 2
    for m in re.finditer(r"try mic\.start\(\)", src):
        before = src[max(0, m.start() - 400) : m.start()]
        assert "guard microphoneReady() else { return }" in before
    body = src[src.index("func startListening()") : src.index("func microphoneReady()")]
    assert body.index("guard microphoneReady()") < body.index("listening = true")


def test_real_sessions_refuse_input_without_accessibility() -> None:
    # Without Accessibility macOS drops posted clicks and keys silently; a session must refuse, not report success.
    line = "s.inputAllowed = { PermissionGate.granted(.accessibility) }"
    for rel in ("JumpmasterApp/AppState.swift", "jumpmaster-client/Connect.swift"):
        assert line in code(SOURCES / rel), f"{rel} must set inputAllowed on the session it opens"
    session = code(SOURCES / "JumpmasterClient" / "ClientSession.swift")
    assert session.count("refusedForAccessibility(cmd, backend: backend)") == 2


def test_the_safety_stop_must_really_be_on_before_the_app_acts() -> None:
    # macOS can create an event tap and leave it disabled; then Esc twice does nothing.
    tap = code(SOURCES / "JumpmasterClient" / "InputTap.swift")
    start = tap[tap.index("public func start() -> Bool") : tap.index("public func stop()")]
    assert "StopTapPlan.order(" in start and "CGEvent.tapIsEnabled(tap: t)" in start
    assert start.index("CGEvent.tapEnable(tap: t, enable: true)") < start.index("CGEvent.tapIsEnabled(tap: t)")
    assert "s.requireStop = true" in code(SOURCES / "JumpmasterApp" / "AppState.swift")
    session = code(SOURCES / "JumpmasterClient" / "ClientSession.swift")
    assert "if requireStop, !stopWorking()" in session


def test_esc_twice_works_without_input_monitoring() -> None:
    # Seen live: with Accessibility only, macOS strips key events from the tap, so Esc never arrived.
    main = code(SOURCES / "JumpmasterApp" / "main.swift")
    arm = main[main.index("func armEscStop() -> Bool") :][:700]
    assert "UserInputTap.hearsKeys" in arm and "Keys.escapeKeyCode" in arm and "userPressedEscape()" in arm
    assert "state.armEscStop = " in main and 'state == "active"' in main
    app = code(SOURCES / "JumpmasterApp" / "AppState.swift")
    assert "UserInputTap.hearsKeys || (self?.armEscStop() ?? false)" in app


def test_capture_restarts_when_the_system_stops_the_stream() -> None:
    # Seen live: macOS stopped the stream, nothing restarted it, and every later task failed for lack of frames.
    session = code(SOURCES / "JumpmasterClient" / "ClientSession.swift")
    assert 'e.hasPrefix("capture stopped"), let c, self.capturer === c' in session
    restart = session[session.index("func captureStoppedBySystem()") :][:700]
    assert "captureRetry.next()" in restart and "self.startCapture()" in restart
    assert "captureRetry.reset()" in session[session.index("func sendFrame(") :][:300]
