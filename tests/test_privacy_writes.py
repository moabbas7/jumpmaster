"""Privacy guard: the brain never writes screen images, video or microphone
audio to disk in normal use.

Static: every call in src/jumpmaster that can write binary data to a file is
on a short allow-list with its reason, and every image `.save(` goes to an
in-memory buffer. Runtime: an app session that receives frames and speech and
runs a task leaves no image or audio file behind. The one exception is the
developer command `bench live`, which says so in its help.
"""

import ast
import asyncio
from pathlib import Path

from test_server import HEADER, ack, client, send, until

SRC = Path(__file__).resolve().parents[1] / "src" / "jumpmaster"
MEDIA = {
    ".jpg",
    ".jpeg",
    ".png",
    ".gif",
    ".tiff",
    ".bmp",
    ".heic",
    ".webp",
    ".mov",
    ".mp4",
    ".wav",
    ".pcm",
    ".m4a",
    ".mp3",
    ".caf",
    ".aiff",
    ".flac",
    ".ogg",
}

# file -> why a binary write there is not screen or microphone data
ALLOWED = {
    "update.py": "the downloaded installer of an update the user asked for",
    "audio/local_speech.py": "speech model weights downloaded on request",
    "audio/sources.py": "write_wav: a helper for tests and the bench's generated request, never the microphone",
    "audio/stt.py": "wave.open on an in-memory BytesIO that is uploaded, not saved",
    "bench_live.py": "developer bench: frame-*.jpg only with --save-frames; request.wav is generated speech",
}


def binary_writes(tree):
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        f = node.func
        name = f.attr if isinstance(f, ast.Attribute) else getattr(f, "id", "")
        modes = [a.value for a in list(node.args) + [k.value for k in node.keywords] if isinstance(a, ast.Constant)]
        if name == "write_bytes" or (
            name in {"open", "fdopen"} and any(isinstance(m, str) and "b" in m and set(m) & set("wax+") for m in modes)
        ):
            yield node.lineno, name


def test_binary_file_writes_are_all_accounted_for():
    found = {}
    for path in sorted(SRC.rglob("*.py")):
        rel = path.relative_to(SRC).as_posix()
        hits = list(binary_writes(ast.parse(path.read_text(encoding="utf-8"))))
        if hits:
            found[rel] = hits
    assert set(found) == set(ALLOWED), f"new binary write, or a stale allow-list entry: {found}"


def test_images_are_only_ever_encoded_into_memory():
    for path in sorted(SRC.rglob("*.py")):
        for node in ast.walk(ast.parse(path.read_text(encoding="utf-8"))):
            if (
                isinstance(node, ast.Call)
                and isinstance(node.func, ast.Attribute)
                and node.func.attr == "save"
                and node.args
            ):
                first = node.args[0]
                assert isinstance(first, ast.Name) and first.id == "buf", (
                    f"{path.name}:{node.lineno} saves an image to a path"
                )


def test_the_bench_saves_frames_only_behind_its_flag_and_says_so():
    lines = (SRC / "bench_live.py").read_text(encoding="utf-8").splitlines()
    (i,) = [n for n, line in enumerate(lines) if ".jpg" in line and "write_bytes" in line]
    assert "if self.save_frames" in lines[i - 1]
    text = (SRC / "cli.py").read_text(encoding="utf-8")
    assert "--save-frames" in text and "only Jumpmaster command that saves screen images to disk" in text


def test_a_session_with_frames_and_speech_leaves_no_media_on_disk(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("TMPDIR", str(tmp_path / "tmp"))
    (tmp_path / "tmp").mkdir()

    async def run():
        async with client() as (ws, s):
            data = Path(s.cfg.data_dir)
            before = {p for p in data.rglob("*") if p.is_file()} if data.exists() else set()
            await ws.send(HEADER.pack(2, 0, 1) + b"\x00\x10\x00\xf0" * 12000)
            await send(ws, "input.audio.end")
            await until(ws, "task.updated", title="search")
            await ack(ws, (await until(ws, "computer.commands"))["cmds"][0])
            await asyncio.sleep(0.2)
            after = {p for p in data.rglob("*") if p.is_file()} if data.exists() else set()
            return after - before

    new = asyncio.run(run())
    written = [p for p in list(new) + [p for p in tmp_path.rglob("*") if p.is_file()] if p.suffix.lower() in MEDIA]
    assert written == []
    assert not [p for p in tmp_path.rglob("*") if p.is_file() and p.stat().st_size > 4096], "a large file was written"
