"""The data folder (~/.jumpmaster) and the one way to create it.

The folder holds the brain's control socket, tasks, notes, logs with typed
text and catalog caches, so it and every folder made
inside it are owner-only (0700). Every creation goes through
`ensure_private_dir`; tests/test_datadir_guard.py fails on a bare mkdir.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

DATA_DIR_NAME = ".jumpmaster"
# How the folder is written in messages and docs.
DATA_DIR_DISPLAY = "~/" + DATA_DIR_NAME
PRIVATE_ERROR = "must be private (0700)"


def data_dir() -> Path:
    """The default data folder. Read at call time so a changed HOME is honoured."""
    return Path.home() / DATA_DIR_NAME


def display(path: str | Path) -> str:
    """`~/.jumpmaster/...` for paths in the home folder, else the path itself."""
    p = Path(path)
    try:
        return "~/" + p.relative_to(Path.home()).as_posix()
    except ValueError:
        return str(p)


def within_data_dir(path: str | Path, root: str | Path | None = None) -> bool:
    """Whether `path` is the data folder (default, or `root`) or inside it."""
    p = Path(os.path.abspath(Path(path).expanduser()))
    for base in (data_dir(), *([Path(root).expanduser()] if root else [])):
        b = Path(os.path.abspath(base))
        if p == b or b in p.parents:
            return True
    return False


def ensure_private_dir(path: str | Path, *, adopt: bool = True) -> Path:
    """Make `path` an owner-only folder and return it.

    Missing: created with 0700, and so is every missing parent. Existing,
    ours, and not writable by group or others: tightened to 0700 (it was made
    under a default umask, so nothing can have been planted in it). Existing
    and owned by someone else, or writable by others: PermissionError
    ("... must be private (0700)") and the folder is left as it is.

    `adopt=False` leaves an existing folder exactly as its owner made it (a
    folder the user picked that is not ours to change, such as a runs folder
    or a download folder outside the data folder); a new one is still 0700.

    Windows has no POSIX modes: the user profile's ACLs protect the folder.
    """
    p = Path(path).expanduser()
    if sys.platform == "win32":
        os.makedirs(p, exist_ok=True)
        return p
    if not p.exists():
        parent = p.parent
        if parent != p and not parent.exists():
            ensure_private_dir(parent, adopt=adopt)
        try:
            os.mkdir(p, 0o700)
        except FileExistsError:
            pass  # another process made it first; checked below like any existing folder
        else:
            os.chmod(p, 0o700)  # mkdir's mode is cut by the umask and may gain setgid from the parent
            return p
    if not adopt:
        if not p.is_dir():
            raise NotADirectoryError(str(p))
        return p
    info = p.stat()
    if not p.is_dir():
        raise NotADirectoryError(str(p))
    if info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise PermissionError(f"{display(p)} {PRIVATE_ERROR}")
    if info.st_mode & 0o777 != 0o700:
        os.chmod(p, 0o700)
    return p
