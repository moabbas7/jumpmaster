"""No colour from the project this one started from, or from Jumpmaster's
earlier palettes, is left anywhere in the repository; and the files that
draw the brand use only the Jumpmaster palette (with one danger red, for
errors, failed states and the confirmation pause).

The banned values are kept as hashes, so this file does not contain them.
They are every colour in the original stylesheet and theme file (hex and
rgb forms), plus the earlier Jumpmaster palettes. White and black are not
banned: white is in the palette's rules, and black is a contrast fallback.
"""

from __future__ import annotations

import hashlib
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

PALETTE = {
    "172630": "ink",
    "31708e": "primary",
    "5085a5": "blue",
    "687864": "sage",
    "a9b8a5": "sage on dark",
    "8fc1e3": "light blue",
    "f7f9fb": "light background",
    "ffffff": "white",
    "b42318": "danger (errors, failed states, the confirmation pause)",
    "f97066": "danger on dark",
}

BANNED = frozenset(
    {
        "01cb9a9449aeecab",
        "044f4bcb8eae59ee",
        "082109367c518c0f",
        "09752bded4cc2e23",
        "0fe881b94b78ec43",
        "0ffcbfd77169f72d",
        "1b03debd1ec52e4d",
        "1baf56332ce8bb31",
        "228dafe62a1bbc1a",
        "2624a1fc780f6ecf",
        "26d7a28b7d0b6ebc",
        "27b0338ef28ef1a1",
        "2ae1c8bca280a4f3",
        "41a1acaf788ee77e",
        "4a2b18615dbab9b1",
        "4d225236e10503e6",
        "5660eb7d990d2176",
        "5dfa1ebe25dd021a",
        "61b0920265e38367",
        "64506f4a009784c2",
        "66dcf925f7b0b03b",
        "6716276bee874d51",
        "6bf04f534ac09d24",
        "7290af75e1758b72",
        "7411f89b45cf634f",
        "746c2cb6c340185f",
        "7751a1491de3853e",
        "7d228c5df24f6b57",
        "817feef366344b5d",
        "8292095732407495",
        "88feb6d1a2099900",
        "8f2224138158869f",
        "99b7cc7002d0e05a",
        "9d4993069d497d0f",
        "a5669ad225031156",
        "a9c38db016e9e66d",
        "ac90f3387f0e57d7",
        "b07870f536e25630",
        "bd53917244b4b657",
        "be3aa7cd00025a05",
        "c056600f41049f51",
        "c30c2957402618d0",
        "cd42cbb83cc0ee17",
        "cdf977d434bd6dc5",
        "d5b6e28f569acb0c",
        "e5b990e885a521a7",
        "eafe7ce9faf1a81a",
        "efac97b8f3d695df",
        "f56f8837608f1e2f",
        "f6d5bccc6cc20071",
        "fcd62bb576c3b3f3",
        "feeebcb63e1a5ea4",
    }
)

HEX = re.compile(r"(?:#|0x)([0-9a-fA-F]{8}|[0-9a-fA-F]{6})(?![0-9a-fA-F])")
SHORT = re.compile(r"#([0-9a-fA-F]{3})(?![0-9a-fA-F])")
RGB = re.compile(r"rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})")

# The files that draw the brand: every colour in them is a palette colour.
BRAND_FILES = (
    "docs/style.css",
    "docs/favicon.svg",
    "clients/linux/packaging/jumpmaster.svg",
    "app/scripts/make_icon.swift",
    "app/Sources/JumpmasterCore/Brand.swift",
    "app/Sources/JumpmasterClient/UI/Theme.swift",
    "app/Sources/JumpmasterClient/UI/Logo.swift",
    "app/Sources/JumpmasterClient/UI/BuddyViews.swift",
    "app/Sources/JumpmasterClient/UI/DemoStage.swift",
    "app/Sources/JumpmasterClient/UI/DrawShots.swift",
    "app/Sources/JumpmasterApp/OnboardingStyle.swift",
    "app/Sources/JumpmasterApp/OnboardingArt.swift",
    "app/Sources/JumpmasterApp/Components.swift",
)


def tracked() -> list[Path]:
    out = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
    return [ROOT / p for p in out.decode().split("\0") if p]


def colours(text: str) -> set[str]:
    found = {m[:6].lower() for m in HEX.findall(text)}
    found |= {"".join(c * 2 for c in m.lower()) for m in SHORT.findall(text)}
    found |= {
        "%02x%02x%02x" % (int(r), int(g), int(b)) for r, g, b in RGB.findall(text) if max(int(r), int(g), int(b)) < 256
    }
    return found


def digest(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()[:16]


def test_the_scanner_sees_every_form():
    assert colours("a #AbCdEf b 0x123456 c #abc d rgba(1, 2, 3, 0.5) e #11223344") == {
        "abcdef",
        "123456",
        "aabbcc",
        "010203",
        "112233",
    }


def test_no_inherited_colour_is_left_anywhere():
    hits = []
    for path in tracked():
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, FileNotFoundError):
            continue  # images and other binaries; deleted but not yet committed
        bad = sorted(c for c in colours(text) if digest(c) in BANNED)
        if bad:
            hits.append(f"{path.relative_to(ROOT).as_posix()}: {', '.join('#' + c for c in bad)}")
    assert not hits, "colours from the original project or an earlier palette:\n" + "\n".join(hits)


def test_brand_files_use_only_the_palette():
    hits = []
    for rel in BRAND_FILES:
        extra = sorted(colours((ROOT / rel).read_text(encoding="utf-8")) - set(PALETTE))
        if extra:
            hits.append(f"{rel}: {', '.join('#' + c for c in extra)}")
    assert not hits, "colours outside the Jumpmaster palette:\n" + "\n".join(hits)


def test_no_gradient_is_drawn_on_the_site_or_the_icon():
    for rel in (
        "docs/style.css",
        "docs/favicon.svg",
        "clients/linux/packaging/jumpmaster.svg",
        "app/scripts/make_icon.swift",
    ):
        assert "gradient" not in (ROOT / rel).read_text(encoding="utf-8").lower(), rel
