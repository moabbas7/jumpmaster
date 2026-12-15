"""Settings by request: "move slower", overlay colours. Grammar, contrast
check, and the session path (one `prefs.set`, no task, no model, no input)."""

import asyncio
import json
from pathlib import Path

import pytest

from jumpmaster import prefs
from test_server import client, send, until

ROOT = Path(__file__).resolve().parents[1]


@pytest.mark.parametrize(
    "text, want",
    [
        ("move slower", "slower"),
        ("Move slower.", "slower"),
        ("please slow down", "slower"),
        ("slow down a bit", "slower"),
        ("move the mouse slower", "slower"),
        ("speed up", "faster"),
        ("go faster", "faster"),
        ("move the pointer faster", "faster"),
        ("faster", "faster"),
        ("set the pointer speed to fast", "fast"),
        ("mouse speed slow", "slow"),
        ("normal speed", "normal"),
        ("move at normal speed", "normal"),
    ],
)
def test_pointer_speed_requests(text, want):
    assert prefs.match(text).data() == {"pointer_speed": want}


@pytest.mark.parametrize(
    "text",
    [
        "slow down the video",
        "scroll down slower",
        "type slower",
        "go to the next slide faster",
        "make the text white",  # a document, not the overlay
        "make the background dark blue",
        "search for a faster laptop",
        "",
        "move the file to the desktop",
    ],
)
def test_ordinary_tasks_are_not_settings(text):
    assert prefs.match(text) is None


def test_overlay_colours_by_request():
    c = prefs.match("make the overlay text white on dark blue")
    assert c.error is None and c.overlay_text == 0xFFFFFF
    assert prefs.contrast(c.overlay_text, c.overlay_background) >= prefs.MIN_CONTRAST
    assert c.data() == {"overlay_text": "#FFFFFF", "overlay_background": prefs.to_hex(c.overlay_background)}
    both = prefs.match("Make the overlay background navy with white text").data()
    assert both == {"overlay_text": "#FFFFFF", "overlay_background": "#0B1B2B"}
    assert prefs.match("set the overlay text colour to #ffcc00").data() == {"overlay_text": "#FFCC00"}
    assert prefs.match("make the overlay background black").data() == {"overlay_background": "#000000"}
    assert prefs.match("make the on-screen text yellow on black").data()["overlay_text"] == "#FFD60A"
    assert prefs.match("reset the overlay colours").data() == {"overlay_reset": True}
    assert prefs.match("reset the overlay colors to default").data() == {"overlay_reset": True}


def test_unreadable_pairs_are_refused_with_the_measured_contrast():
    c = prefs.match("make the overlay text yellow on white")
    assert c.data() == {} and "hard to read" in c.error and "4.5:1" in c.error
    assert prefs.match("make the overlay text white on white").error
    unknown = prefs.match("make the overlay text plaid")
    assert unknown.data() == {} and "plaid" in unknown.error


def test_contrast_is_the_wcag_formula():
    assert prefs.contrast(0xFFFFFF, 0x000000) == pytest.approx(21.0)
    assert prefs.contrast(0x777777, 0xFFFFFF) == pytest.approx(4.48, abs=0.01)  # the classic near miss
    assert prefs.contrast(0x0B1B2B, 0xF5F8FC) > 15  # the brand pair


def test_every_named_colour_has_a_readable_partner():
    for name, value in prefs.COLORS.items():
        assert max(prefs.contrast(value, 0x0B1B2B), prefs.contrast(value, 0xFFFFFF)) >= prefs.MIN_CONTRAST, name


def test_a_request_becomes_one_prefs_event_and_no_task():
    async def run():
        async with client() as (ws, s):
            await send(ws, "input.text.append", text="move slower")
            assert await until(ws, "prefs.set") == {"pointer_speed": "slower"}
            assert s.job is None and s.current is None and s.tasks.active() is None
            await send(ws, "input.text.append", text="make the overlay text white on dark blue")
            got = await until(ws, "prefs.set")
            assert got["overlay_text"] == "#FFFFFF" and set(got) == {"overlay_text", "overlay_background"}
            await send(ws, "input.text.append", text="make the overlay text yellow on white")
            assert "hard to read" in (await until(ws, "say"))["text"]
            assert s.job is None

    asyncio.run(run())


def test_changing_speed_while_a_confirmation_waits_changes_nothing_about_it():
    """Speed never skips a safety confirmation: the risky line still waits for
    the user's answer after "move faster", and a no is still a no."""
    from test_server import DELETE

    async def run():
        async with client("background") as (ws, s):
            work = asyncio.create_task(s.call("act", lines=[DELETE]))
            request = await until(ws, "confirm.request")
            await send(ws, "input.text.append", text="move faster")
            assert await until(ws, "prefs.set") == {"pointer_speed": "faster"}
            assert not work.done()  # still waiting for the answer
            await send(ws, "confirm.reply", confirm_id=request["confirm_id"], approved=False)
            assert "denied" in (await work)[-1]

    asyncio.run(run())


def test_speed_presets_use_only_models_the_code_names():
    table = json.loads((ROOT / "src/jumpmaster/speed_presets.json").read_text())
    assert table["benchmarked"] is False
    code = "\n".join(
        p.read_text(errors="ignore")
        for base in ("src/jumpmaster", "app/Sources/JumpmasterCore/BrainLaunch.swift")
        for p in ([ROOT / base] if base.endswith(".swift") else (ROOT / base).rglob("*.py"))
    )
    for vendor, pair in table["planners"].items():
        assert set(pair) == {"default", "fastest"}
        for model in pair.values():
            assert model in code, (vendor, model)
    assert table["decider"] in code
    swift = (ROOT / "app/Sources/JumpmasterCore/Prefs.swift").read_text()
    for vendor, pair in table["planners"].items():
        assert f'"{vendor}": ("{pair["default"]}", "{pair["fastest"]}")' in swift, vendor
    assert f'decider = "{table["decider"]}"' in swift
