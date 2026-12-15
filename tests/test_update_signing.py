"""This build takes updates only from its own repository, signed by its own
key. A release signed by any other key (another project's, a leaked test key,
a fresh one) is refused, and the release tool cannot produce one."""

from __future__ import annotations

import base64
import importlib.util
import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).parent))

from fake_github import FakeGitHub, keygen, keys_json, write_release  # noqa: E402
from jumpmaster import update  # noqa: E402
from jumpmaster.update import Feed, UpdateError  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
DMG = b"fake dmg bytes " * 1000
# The public half of the release key. Changing the shipped key is a deliberate
# act: this line has to change with it.
OUR_KEY = "EltJdbYKUTsij9mUSxZQLI7NEnSELSmIKu6lJWMoS0s="  # gitleaks:allow (a PUBLIC key)


def tool():
    spec = importlib.util.spec_from_file_location("sign_update", ROOT / "scripts/ci/sign_update.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


@pytest.fixture
def gh(tmp_path):
    d = tmp_path / "feed"
    d.mkdir()
    with FakeGitHub(d) as fake:
        fake.dir = d
        yield fake


def shipped_feed(gh) -> Feed:
    # keys_file=None: the keys shipped in this build, as the real feed uses.
    return Feed.loopback(gh.base, keys_file=None)


def test_the_build_ships_exactly_our_key_and_our_repo():
    data = json.loads(update.KEYS_FILE.read_text())
    assert [k["ed25519"] for k in data["keys"]] == [OUR_KEY]
    assert update.load_keys() == [base64.b64decode(OUR_KEY)]
    assert update.FEED_REPO == "moabbas7/jumpmaster"
    assert update.default_feed({}).repo == "moabbas7/jumpmaster"
    assert Feed().releases_api == "https://api.github.com/repos/moabbas7/jumpmaster/releases?per_page=20"


@pytest.mark.parametrize("n", range(3))
def test_a_release_signed_with_any_other_key_is_refused_by_the_shipped_key(gh, tmp_path, n):
    other_priv, other_pub = keygen()  # stands for any key that is not ours, such as an upstream project's
    assert base64.b64encode(other_pub).decode() != OUR_KEY
    write_release(gh.dir, "9.9.9", {"macos-arm64": DMG}, other_priv)
    with pytest.raises(UpdateError, match="not signed by Jumpmaster"):
        update.check("0.1.0", "macos-arm64", shipped_feed(gh))
    with pytest.raises(UpdateError, match="not signed by Jumpmaster"):
        update.download("0.1.0", tmp_path / "dl", "macos-arm64", shipped_feed(gh))
    assert not list((tmp_path / "dl").glob("*.dmg")) if (tmp_path / "dl").exists() else True


def test_an_unsigned_release_is_never_offered(gh):
    write_release(gh.dir, "9.9.9", {"macos-arm64": DMG}, None)
    assert update.check("0.1.0", "macos-arm64", shipped_feed(gh))["status"] != "available"


def test_the_release_tool_signs_what_the_app_accepts(tmp_path, monkeypatch):
    priv, pub = keygen()
    keys = tmp_path / "keys.json"
    keys.write_text(keys_json(pub))
    monkeypatch.setattr(update, "KEYS_FILE", keys)
    monkeypatch.setenv("JUMPMASTER_UPDATE_SIGNING_KEY", base64.b64encode(priv).decode())
    assets = tmp_path / "assets"
    assets.mkdir()
    (assets / "Jumpmaster-macOS.dmg").write_bytes(DMG)
    assert tool().main(["manifest", "0.1.0", str(assets)]) == 0
    raw = (assets / "jumpmaster-update.json").read_bytes()
    update.verify_signature(raw, (assets / "jumpmaster-update.json.sig").read_bytes(), [pub])
    m = json.loads(raw)
    assert m["tag"] == "v0.1.0" and m["notes_url"] == "https://github.com/moabbas7/jumpmaster/releases/tag/v0.1.0"
    assert m["assets"]["macos-arm64"]["size"] == len(DMG) and set(m["assets"]) == {"macos-arm64"}
    update.parse_manifest(raw)


def test_the_release_tool_refuses_a_key_that_is_not_the_shipped_one(tmp_path, monkeypatch):
    priv, _ = keygen()
    monkeypatch.setenv("JUMPMASTER_UPDATE_SIGNING_KEY", base64.b64encode(priv).decode())
    assets = tmp_path / "assets"
    assets.mkdir()
    (assets / "Jumpmaster-macOS.dmg").write_bytes(DMG)
    with pytest.raises(UpdateError, match="not signed by Jumpmaster"):
        tool().main(["manifest", "0.1.0", str(assets)])
    assert not (assets / "jumpmaster-update.json").exists()  # nothing half-published


@pytest.mark.parametrize("bad", ["", "not base64!", base64.b64encode(b"short").decode()])
def test_the_release_tool_needs_a_real_key(tmp_path, monkeypatch, bad):
    monkeypatch.setenv("JUMPMASTER_UPDATE_SIGNING_KEY", bad)
    (tmp_path / "Jumpmaster-macOS.dmg").write_bytes(DMG)
    with pytest.raises(SystemExit):
        tool().main(["manifest", "0.1.0", str(tmp_path)])


def test_keygen_never_overwrites_a_private_key(tmp_path):
    priv = tmp_path / "k" / "key"
    pub = tmp_path / "keys.json"
    assert tool().main(["keygen", str(priv), str(pub), "--id", "t"]) == 0
    if sys.platform != "win32":  # POSIX file modes; Windows uses ACLs
        assert priv.stat().st_mode & 0o777 == 0o600
    assert len(update.load_keys(pub)) == 1
    with pytest.raises(SystemExit):
        tool().main(["keygen", str(priv), str(pub)])


def test_no_private_key_material_in_the_tree():
    """The shipped key file holds a public key only, and nothing named like the private key is tracked."""
    data = json.loads(update.KEYS_FILE.read_text())
    assert all(set(k) == {"id", "ed25519"} for k in data["keys"])
    assert not list(ROOT.glob("**/update_signing_key*"))
