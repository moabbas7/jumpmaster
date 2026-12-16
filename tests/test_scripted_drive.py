"""A scripted model (fake:) can never drive the real mouse and keyboard.

It replays fixed clicks and keys without looking at the screen. Dry-run and
Guide post nothing; Background is allowed only for a client limited to one
declared app. Drive is refused whatever the client, the target app, the
consent or the environment say.
"""

from __future__ import annotations

import inspect
import itertools

import pytest

from jumpmaster.config import Config
from jumpmaster.server.dispatch import scripted
from jumpmaster.server.session import Session


def session(**attrs) -> Session:
    s = Session(Config(provider="fake", decider="local"), ws=None)
    for k, v in attrs.items():
        setattr(s, k, v)
    return s


@pytest.mark.parametrize(
    ("target", "local", "consent"),
    list(itertools.product([None, "", "FixtureApp", "Safari"], [True, False], [True, False])),
)
def test_a_scripted_model_never_runs_drive(target, local, consent, monkeypatch) -> None:
    for name in ("JUMPMASTER_FAKE_SCRIPT_FILE", "JUMPMASTER_TEST", "JUMPMASTER_ALLOW_SCRIPTED_DRIVE", "CI"):
        monkeypatch.setenv(name, "1")
    s = session(target_app=target, local=local, consent=consent, modes={"dry-run", "background", "drive", "guide"})
    assert s.scripted_ok("drive") is False


def test_background_needs_one_declared_app_and_a_real_client() -> None:
    assert session(target_app="FixtureApp", local=False).scripted_ok("background") is True
    assert session(target_app=None, local=False).scripted_ok("background") is False
    assert session(target_app="FixtureApp", local=True).scripted_ok("background") is False
    for mode in ("dry-run", "guide"):
        assert session(target_app=None, local=True).scripted_ok(mode) is True


def test_the_rule_has_no_switch_and_covers_every_fake_provider() -> None:
    src = inspect.getsource(Session.scripted_ok)
    code = src.split('"""')[-1]
    assert "drive" not in code, "Drive must not appear as an allowed mode for a scripted model"
    assert "environ" not in code and "getenv" not in code, "no environment switch may widen this rule"
    for spec in ("fake", "fake:demo", "fake:scripted", "fake:anything"):
        assert scripted(spec)
    assert not scripted("openai:gpt") and not scripted(None)
