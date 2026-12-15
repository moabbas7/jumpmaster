"""The data folder and everything made in it is owner-only (0700), whatever
the umask, and whichever part of Jumpmaster makes it first."""

import asyncio
import os
import stat
import subprocess
import sys
from pathlib import Path

import pytest

from jumpmaster import datadir
from jumpmaster.datadir import DATA_DIR_NAME, PRIVATE_ERROR, ensure_private_dir, within_data_dir

pytestmark = pytest.mark.skipif(sys.platform == "win32", reason="POSIX modes")
SRC = Path(__file__).resolve().parents[1] / "src"


def mode(path):
    return stat.S_IMODE(os.stat(path).st_mode)


@pytest.fixture
def home(tmp_path, monkeypatch):
    monkeypatch.setenv("HOME", str(tmp_path))
    return tmp_path


@pytest.fixture(params=[0o002, 0o022, 0o077, 0o000])
def umask(request):
    old = os.umask(request.param)
    yield request.param
    os.umask(old)


def test_new_folder_and_its_new_parents_are_private_under_any_umask(home, umask):
    leaf = ensure_private_dir(home / DATA_DIR_NAME / "models" / "x")
    assert [mode(p) for p in (leaf, leaf.parent, leaf.parent.parent)] == [0o700] * 3


@pytest.mark.parametrize("loose", [0o755, 0o750, 0o711, 0o500])
def test_a_folder_others_could_only_read_is_tightened(home, loose):
    d = home / DATA_DIR_NAME
    d.mkdir()
    d.chmod(loose)
    ensure_private_dir(d)
    assert mode(d) == 0o700


@pytest.mark.parametrize("unsafe", [0o775, 0o777, 0o757, 0o720, 0o702])
def test_a_folder_others_could_write_is_refused_and_left_alone(home, unsafe):
    d = home / DATA_DIR_NAME
    d.mkdir()
    d.chmod(unsafe)
    with pytest.raises(PermissionError, match="private"):
        ensure_private_dir(d)
    assert mode(d) == unsafe


def test_the_error_names_the_folder_the_way_the_app_explains_it(home):
    d = home / DATA_DIR_NAME
    d.mkdir()
    d.chmod(0o777)
    with pytest.raises(PermissionError) as exc:
        ensure_private_dir(d)
    assert str(exc.value) == f"{datadir.DATA_DIR_DISPLAY} {PRIVATE_ERROR}"


def test_a_file_in_the_way_is_an_error(home):
    (home / "f").write_text("x")
    with pytest.raises(NotADirectoryError):
        ensure_private_dir(home / "f")


def test_adopt_false_keeps_a_folder_the_user_chose(home):
    d = home / "runs"
    d.mkdir()
    d.chmod(0o755)
    assert ensure_private_dir(d, adopt=False) == d
    assert mode(d) == 0o755
    assert mode(ensure_private_dir(home / "new-runs", adopt=False)) == 0o700


def test_within_data_dir(home):
    assert within_data_dir(home / DATA_DIR_NAME)
    assert within_data_dir(home / DATA_DIR_NAME / "a" / "b")
    assert not within_data_dir(home / (DATA_DIR_NAME + "-other"))
    assert not within_data_dir(home / "runs")
    assert within_data_dir(home / "custom" / "x", root=home / "custom")


def creators(home):
    """Each part of Jumpmaster that can be the first to make the data folder."""
    from jumpmaster.app_notes import AppNotes
    from jumpmaster.catalog import _write_cache
    from jumpmaster.clock import SessionClock
    from jumpmaster.providers.chatgpt import ChatGPTProvider
    from jumpmaster.server import socket_path
    from jumpmaster.tasks import TaskStore
    from jumpmaster.telemetry import Telemetry

    root = home / DATA_DIR_NAME

    def chatgpt():
        p = ChatGPTProvider("m", codex_bin="/nonexistent/codex", workdir=str(root / "chatgpt-workdir"))
        p._argv = ["/nonexistent/codex"]  # skip the launch lookup: the workdir is made next
        try:
            asyncio.run(p._client())
        except Exception:
            pass  # no Codex here: the workdir is made before the launch fails

    return {
        "server": (lambda: socket_path(8765), root),
        "tasks": (lambda: TaskStore(root / "tasks.sqlite").close(), root),
        "notes": (lambda: AppNotes.in_data_dir(root).add("Mail", "sign as Sam"), root),
        "catalog": (lambda: _write_cache(root / "catalog" / "openrouter.json", 0.0, []), root / "catalog"),
        "telemetry": (lambda: Telemetry(root / "runs", SessionClock()).close(), root / "runs"),
        "chatgpt": (chatgpt, root / "chatgpt-workdir"),
    }


@pytest.mark.parametrize("who", ["server", "tasks", "notes", "catalog", "telemetry", "chatgpt"])
def test_whoever_runs_first_the_data_folder_is_private(home, umask, who):
    make, made = creators(home)[who]
    make()
    assert mode(home / DATA_DIR_NAME) == 0o700
    assert mode(made) == 0o700


@pytest.mark.parametrize("first", ["tasks", "notes", "catalog", "telemetry", "chatgpt"])
def test_the_brain_starts_after_any_other_part_made_the_folder(home, umask, first):
    from jumpmaster.server import socket_path

    creators(home)[first][0]()
    assert socket_path(8765) == home / DATA_DIR_NAME / "control-8765.sock"


@pytest.mark.parametrize("umask_value", [0o002, 0o022])
def test_brain_process_starts_with_a_private_data_folder(umask_value):
    """The real `jumpmaster serve` under a loose umask: the folder it makes is 0700."""
    import shutil
    import socket
    import tempfile

    # A short home: a unix socket path is limited to about 100 bytes.
    tmp_path = Path(tempfile.mkdtemp(prefix="jm-", dir="/tmp"))

    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    env = dict(os.environ, HOME=str(tmp_path), PYTHONPATH=str(SRC))
    code = (
        f"import os, sys; os.umask({umask_value}); sys.argv = ['jumpmaster', 'serve', '--port', '{port}', "
        "'--provider', 'fake:demo', '--decider', 'local']; from jumpmaster.cli import main; main()"
    )
    proc = subprocess.Popen([sys.executable, "-c", code], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    sock = tmp_path / DATA_DIR_NAME / f"control-{port}.sock"
    try:
        import time

        deadline = time.monotonic() + 30
        while time.monotonic() < deadline and not sock.exists() and proc.poll() is None:
            time.sleep(0.1)
        assert sock.exists(), (
            proc.stdout.read().decode(errors="replace") if proc.poll() is not None else "brain did not start"
        )
        assert mode(tmp_path / DATA_DIR_NAME) == 0o700
    finally:
        proc.terminate()
        proc.wait(10)
        shutil.rmtree(tmp_path, ignore_errors=True)
