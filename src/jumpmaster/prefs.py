"""Settings the user changes by asking: pointer speed and overlay colours.

"move slower", "speed up", "set the pointer speed to fast", "make the overlay
text white on dark blue", "reset the overlay colours". A match never reaches a
model or the screen: the brain sends one `prefs.set` event and the app applies
and saves it (Settings shows the same values). Nothing here touches the safety
gate: speed only paces the pointer, and every action still passes the gate and
its confirmations at any speed.

The grammar is whole-sentence and names the pointer or the overlay, so "make
the text white" in a document, or "slow down the video", still goes to the
model as a normal task.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

MIN_CONTRAST = 4.5  # WCAG AA for body text

COLORS = {
    "white": 0xFFFFFF,
    "black": 0x000000,
    "gray": 0x8E8E93,
    "grey": 0x8E8E93,
    "red": 0xD92D20,
    "orange": 0xFF7A45,
    "yellow": 0xFFD60A,
    "green": 0x1E9E4A,
    "teal": 0x0B7072,
    "cyan": 0x22B8CF,
    "blue": 0x1F6FEB,
    "navy": 0x0B1B2B,
    "night": 0x0B1B2B,
    "sky": 0x4DA3FF,
    "purple": 0x7C3AED,
    "pink": 0xE64980,
    "brown": 0x7B4A21,
    "cream": 0xFFF6E5,
    "sunset": 0xFF7A45,
}
_SHADE = {"dark": 0.45, "deep": 0.45, "light": 1.6, "pale": 1.6, "bright": 1.2}


def _shade(hex_: int, k: float) -> int:
    r, g, b = (hex_ >> 16) & 255, (hex_ >> 8) & 255, hex_ & 255
    if k <= 1:
        r, g, b = (round(c * k) for c in (r, g, b))
    else:  # towards white
        t = min(1.0, k - 1)
        r, g, b = (round(c + (255 - c) * t) for c in (r, g, b))
    return (r << 16) | (g << 8) | b


def color(name: str) -> int | None:
    """'white', 'dark blue', 'light grey', '#0b1b2b' -> 0xRRGGBB."""
    s = " ".join(name.lower().replace("-", " ").split())
    if m := re.fullmatch(r"#?([0-9a-f]{6})", s):
        return int(m.group(1), 16)
    if m := re.fullmatch(r"#?([0-9a-f])([0-9a-f])([0-9a-f])", s):
        return int("".join(c * 2 for c in m.groups()), 16)
    words = s.split()
    if len(words) == 2 and words[0] in _SHADE and words[1] in COLORS:
        return _shade(COLORS[words[1]], _SHADE[words[0]])
    return COLORS.get(s)


def luminance(hex_: int) -> float:
    def ch(v: int) -> float:
        c = v / 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4

    return 0.2126 * ch((hex_ >> 16) & 255) + 0.7152 * ch((hex_ >> 8) & 255) + 0.0722 * ch(hex_ & 255)


def contrast(a: int, b: int) -> float:
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def to_hex(v: int) -> str:
    return f"#{v:06X}"


@dataclass(frozen=True)
class Change:
    """What to send in `prefs.set`. `error` set = say it instead, change nothing."""

    pointer_speed: str | None = None  # slow | normal | fast | slower | faster
    overlay_text: int | None = None
    overlay_background: int | None = None
    overlay_reset: bool = False
    error: str | None = None

    def data(self) -> dict:
        d: dict = {}
        if self.pointer_speed:
            d["pointer_speed"] = self.pointer_speed
        if self.overlay_text is not None:
            d["overlay_text"] = to_hex(self.overlay_text)
        if self.overlay_background is not None:
            d["overlay_background"] = to_hex(self.overlay_background)
        if self.overlay_reset:
            d["overlay_reset"] = True
        return d


_PTR = r"(?:(?:the|your) )?(?:mouse|pointer|cursor)"
_SPEED = [
    (
        rf"(?:please )?(?:move|go|be|work) (?:{_PTR} )?(?:a (?:bit|little) )?(?:more )?(slower|slowly|faster|quicker)",
        None,
    ),
    (rf"(?:please )?(?:move|go) (?:{_PTR} )?(?:more )?(?:quickly)", "faster"),
    (rf"(?:please )?slow (?:{_PTR} )?down(?: (?:a (?:bit|little)|{_PTR}))?", "slower"),
    (rf"(?:please )?speed (?:{_PTR} )?up(?: (?:a (?:bit|little)|{_PTR}))?", "faster"),
    (r"(?:please )?(?:a (?:bit|little) )?(slower|faster|quicker)", None),
    (
        rf"(?:please )?(?:set|make|change|put) {_PTR}(?: speed)?(?: to| at)? (slow|slower|normal|fast|faster)",
        None,
    ),
    (rf"(?:please )?{_PTR} speed(?: to)? (slow|normal|fast)", None),
    (rf"(?:please )?(?:move|go) (?:{_PTR} )?(?:at |back to )?(normal)(?: speed)?", None),
    (r"(?:please )?(?:back to )?(normal) speed", None),
]
_WORD = {"slowly": "slower", "quicker": "faster"}

_OVERLAY = r"(?:the |your )?(?:overlay|on ?screen)"
_C = r"([a-z#0-9][a-z0-9 ]*?)"
_VERB = r"(?:please )?(?:make|set|change|turn|show|use)"
_COL = r"(?: colou?r)?(?: to| in)?"
_OVERLAY_RULES = [
    # make the overlay text white on dark blue
    (rf"{_VERB} {_OVERLAY} text{_COL} {_C} (?:on|over|with)(?: an?)? {_C}(?: background)?", ("text", "bg")),
    # make the overlay background dark blue with white text
    (rf"{_VERB} {_OVERLAY} background{_COL} {_C} (?:with|and) {_C} text", ("bg", "text")),
    (rf"{_VERB} {_OVERLAY} text{_COL} {_C} and(?: the)? background{_COL} {_C}", ("text", "bg")),
    (rf"{_VERB} {_OVERLAY} background{_COL} {_C} and(?: the)? text{_COL} {_C}", ("bg", "text")),
    (rf"{_VERB} {_OVERLAY} text{_COL} {_C}", ("text",)),
    (rf"{_VERB} {_OVERLAY} background{_COL} {_C}", ("bg",)),
    # make the overlay white on dark blue
    (rf"{_VERB} {_OVERLAY}{_COL} {_C} on(?: an?)? {_C}(?: background)?", ("text", "bg")),
]
_RESET = (
    rf"(?:please )?(?:reset|restore|clear) {_OVERLAY}(?: text| background)?(?: colou?rs?)?(?: to (?:the )?defaults?)?"
    r"|(?:please )?(?:use|go back to)(?: the)? default (?:overlay|on ?screen) colou?rs?"
)


def _norm(text: str) -> str:
    s = text.lower().strip().strip(".!?").replace("-", " ")
    s = re.sub(r"[,;:]", " ", s)
    return " ".join(s.split())


def match(text: str) -> Change | None:
    """The settings change this sentence asks for, or None (not a settings request)."""
    s = _norm(text)
    if not s or len(s) > 120:
        return None
    for rule, fixed in _SPEED:
        if m := re.fullmatch(rule, s):
            word = fixed or m.group(1)
            return Change(pointer_speed=_WORD.get(word, word))
    if re.fullmatch(_RESET, s):
        return Change(overlay_reset=True)
    for rule, roles in _OVERLAY_RULES:
        m = re.fullmatch(rule, s)
        if not m:
            continue
        got: dict[str, int] = {}
        for role, name in zip(roles, m.groups()):
            value = color(name)
            if value is None:
                return Change(
                    error=f"I don't know the colour “{name}”. Try a name like white, dark blue or a hex code."
                )
            got[role] = value
        if len(got) == 2:
            ratio = contrast(got["text"], got["bg"])
            if ratio < MIN_CONTRAST:
                return Change(
                    error=f"{to_hex(got['text'])} text on {to_hex(got['bg'])} would be hard to read "
                    f"(contrast {ratio:.1f}:1, it needs {MIN_CONTRAST}:1). The overlay colours were not changed."
                )
        return Change(overlay_text=got.get("text"), overlay_background=got.get("bg"))
    return None
