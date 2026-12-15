"""~/.jumpmaster holds the brain's control socket, so it must stay private (0700)."""

import pytest

from jumpmaster.server import socket_path
from jumpmaster.tasks import TaskStore


def mode(path):
    return path.stat().st_mode & 0o777


@pytest.fixture
def home(tmp_path, monkeypatch):
    monkeypatch.setenv("HOME", str(tmp_path))
    return tmp_path


def test_task_store_creates_a_private_data_dir(home):
    TaskStore(home / ".jumpmaster" / "tasks.sqlite").close()
    assert mode(home / ".jumpmaster") == 0o700


def test_cli_then_brain_works_on_a_fresh_home(home):
    TaskStore(home / ".jumpmaster" / "tasks.sqlite").close()
    assert socket_path(8765) == home / ".jumpmaster" / "control-8765.sock"


def test_brain_tightens_a_dir_others_could_only_read(home):
    (home / ".jumpmaster").mkdir(mode=0o755)
    (home / ".jumpmaster").chmod(0o755)
    socket_path(8765)
    assert mode(home / ".jumpmaster") == 0o700


@pytest.mark.parametrize("unsafe", [0o775, 0o777, 0o757])
def test_brain_still_refuses_a_dir_others_could_write(home, unsafe):
    (home / ".jumpmaster").mkdir()
    (home / ".jumpmaster").chmod(unsafe)
    with pytest.raises(PermissionError):
        socket_path(8765)
    assert mode(home / ".jumpmaster") == unsafe
