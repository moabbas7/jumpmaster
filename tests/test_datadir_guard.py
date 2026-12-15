"""No folder is made behind the back of `datadir.ensure_private_dir`.

Every mkdir/makedirs call in the brain must be in datadir.py, or on the short
list below with its reason. A new bare mkdir of the data folder (the class of
bug where one command made it 0755 and the brain then refused to start) fails
here. The data folder's name is also spelled in one place only.
"""

import ast
import re
from pathlib import Path

SRC = Path(__file__).resolve().parents[1] / "src" / "jumpmaster"
MAKERS = {"mkdir", "makedirs", "mkdtemp", "TemporaryDirectory"}
# file -> why a folder made there is not the data folder
ALLOWED = {
    "datadir.py": "the helper itself",
    "bench_live.py": "the explicit `bench` output folder the user names with --out",
}
# The folder as a path part ("~/.jumpmaster", '/ ".jumpmaster"'), not an attribute or a dotted id.
FOLDER = re.compile(r"""(?:[/"'~]|^)\.jumpmaster(?![\w.])""")
# Temporary folders from the system (0700 by mkdtemp) are not the data folder.
TEMP = {"mkdtemp", "TemporaryDirectory"}


def calls(tree):
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            f = node.func
            name = f.attr if isinstance(f, ast.Attribute) else f.id if isinstance(f, ast.Name) else None
            if name in MAKERS:
                yield name, node.lineno


def test_every_folder_is_made_by_ensure_private_dir():
    found = []
    for path in sorted(SRC.rglob("*.py")):
        rel = path.relative_to(SRC).as_posix()
        if rel in ALLOWED:
            continue
        for name, line in calls(ast.parse(path.read_text(encoding="utf-8"))):
            if name not in TEMP:
                found.append(f"src/jumpmaster/{rel}:{line}: {name}() - use datadir.ensure_private_dir")
    assert not found, "\n".join(found)


def test_the_data_folder_name_is_spelled_in_one_place():

    found = []
    for path in sorted(SRC.rglob("*.py")):
        rel = path.relative_to(SRC).as_posix()
        if rel == "datadir.py":
            continue
        for n, text in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if FOLDER.search(text):
                found.append(f"src/jumpmaster/{rel}:{n}: {text.strip()[:100]}")
    assert not found, "use datadir.data_dir() / DATA_DIR_DISPLAY:\n" + "\n".join(found)


def test_the_guard_sees_a_bare_mkdir():
    tree = ast.parse("from pathlib import Path\nPath.home().joinpath('x').mkdir()\nimport os\nos.makedirs('y')\n")
    assert [n for n, _ in calls(tree)] == ["mkdir", "makedirs"]
