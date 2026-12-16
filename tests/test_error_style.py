"""All failure and error text is drawn in one style: the danger red.

`.errorStyle()` / `ErrorText` (app/Sources/JumpmasterClient/UI/Theme.swift) is
the only way to colour error text. This guard fails when a line of SwiftUI text
that shows an error is drawn without it, or reaches for the red directly.
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "app" / "Sources"
THEME = SOURCES / "JumpmasterClient" / "UI" / "Theme.swift"

# What an expression that holds error text looks like in this codebase.
ERRORISH = re.compile(
    r"""Text\(\s*(?:
        why\b | [\w.]*[eE]rror\b | [\w.]*[fF]ail\w* | [\w.]*[pP]roblem\w* |
        "(?:Could\ not|Cannot|Can't|Failed|Error|Unable)[^"]*" |
        [^)]*==\s*\.error
    )""",
    re.X,
)
# Lines that match the pattern but are not error text, each with its reason.
NOT_ERRORS = {
    # (file name, fragment of the line): reason
}
RED = re.compile(r"\b(?:P|Theme\.Palette)\.cutaway\b")


def ui_lines() -> list[tuple[Path, int, str]]:
    out = []
    files = [p for p in sorted(SOURCES.rglob("*.swift")) if "FixtureApp" not in p.parts]
    assert len(files) > 40
    for p in files:
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            if not line.lstrip().startswith("//"):
                out.append((p, n, line))
    return out


def styled(line: str) -> bool:
    return ".errorStyle(" in line or "ErrorText(" in line


def test_error_text_uses_the_error_style() -> None:
    bad = []
    for p, n, line in ui_lines():
        if not ERRORISH.search(line) or styled(line):
            continue
        if any(p.name == f and frag in line for (f, frag) in NOT_ERRORS):
            continue
        bad.append(f"{p.relative_to(ROOT)}:{n}: {line.strip()[:110]}")
    assert not bad, "error text drawn without .errorStyle():\n" + "\n".join(bad)


def test_text_never_takes_the_red_directly() -> None:
    # Red on text goes through the one style; icons, dots and fills may use the colour.
    bad = [
        f"{p.relative_to(ROOT)}:{n}: {line.strip()[:110]}"
        for p, n, line in ui_lines()
        if p != THEME and RED.search(line) and re.search(r"\bText\(", line)
    ]
    assert not bad, "use .errorStyle() for red text:\n" + "\n".join(bad)


def test_the_style_is_the_danger_red_and_nothing_else() -> None:
    theme = THEME.read_text(encoding="utf-8")
    block = theme[theme.index("public enum ErrorStyle") : theme.index("public enum Theme")]
    assert "lightHex = Brand.danger" in block and "darkHex = Brand.dangerOnDark" in block
    assert "Theme.Palette.cutaway" in block
    assert "foregroundStyle(ErrorStyle.color)" in block
    assert re.search(r"cutaway = dynamic\(Brand\.danger, Brand\.dangerOnDark\)", theme)
    brand = (SOURCES / "JumpmasterCore" / "Brand.swift").read_text(encoding="utf-8")
    assert re.search(r"danger[^\n]*0xB42318", brand) and re.search(r"dangerOnDark[^\n]*0xF97066", brand)


def test_every_state_that_can_fail_is_styled() -> None:
    """The places that hold failure text, by name: each is drawn with the style."""
    app = SOURCES / "JumpmasterApp"
    expect = {
        "PopoverView.swift": [
            "errorStyle(failed)",
            "errorStyle(state.answerFailed)",
            "ErrorText(wait.text)",
            "errorStyle(state.live && state.liveFailed)",
        ],
        "OnboardingView.swift": ["errorStyle(demoFailed)"],
        "HistoryView.swift": ["errorStyle(t.failed)", "errorStyle(!s.ok)"],
        "SettingsView.swift": ["errorStyle(brainFailed)", "ErrorText(why)", "ErrorText(note)"],
        "SpeechModel.swift": ["ErrorText(why)"],
        "ShortcutRecorder.swift": ["errorStyle(p.blocking)"],
    }
    for name, needles in expect.items():
        src = (app / name).read_text(encoding="utf-8")
        for needle in needles:
            assert needle in src, f"{name}: {needle} is gone; failure text there must keep the error style"


def test_the_brain_and_the_app_agree_on_what_a_failure_line_is() -> None:
    swift = (SOURCES / "JumpmasterCore" / "Recovery.swift").read_text(encoding="utf-8")
    assert 'prefixes = ["Task failed", "Error:"]' in swift
    session = (ROOT / "src" / "jumpmaster" / "server" / "session.py").read_text(encoding="utf-8")
    assert 'text = "Task failed"' in session and 'f"Task failed: ' in session
