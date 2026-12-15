"""Skydive parity in an app session: a new instruction interrupts the running
task and replans (redirect), and a spoken request can start before the user
stops talking (early start from a partial transcript)."""

import asyncio
import json

import pytest

from jumpmaster.config import Config
from jumpmaster.decide.fake import FakeDecider
from jumpmaster.providers.fake import FakeProvider
from jumpmaster.server import Hub
from jumpmaster.server.session import HEADER
from test_server import ack, client, frame, send, until
from ws_test_server import socket_dir, ws_connection

SPEECH = b"\x00\x10\x00\xf0"  # not silence
HALF_SECOND = SPEECH * (24000 * 2 // 2 // len(SPEECH))


def planner(calls, scripts, gates=()):
    """A planner whose n-th task streams scripts[n]; gates[n] (an Event) holds its last line back."""

    class Planner(FakeProvider):
        async def stream(self, *a, **kw):
            n = len(calls)
            calls.append(json.dumps([a, kw], default=str))
            lines = scripts[min(n, len(scripts) - 1)]
            for line in lines[:-1]:
                yield line + "\n"
            if n < len(gates) and gates[n] is not None:
                await gates[n].wait()
            yield lines[-1]

    return lambda *_: Planner()


async def finish(ws):
    """Acknowledge whatever the task still sends; return it once finished."""
    async with asyncio.timeout(3):
        while True:
            event = json.loads(await ws.recv())
            if event["type"] == "computer.commands":
                await ack(ws, event["data"]["cmds"][0])
            elif event["type"] == "task.updated" and event["data"]["state"] == "done":
                return event["data"]
            assert event["type"] != "error", event


def test_a_typed_instruction_interrupts_the_running_task_and_replans(monkeypatch):
    calls = []
    hold = asyncio.Event()
    monkeypatch.setattr(
        "jumpmaster.server.session.get_provider",
        planner(calls, [["click 4 6", 'done "first"'], ["click 9 9", 'done "second"']], [hold]),
    )

    async def run():
        async with client() as (ws, s):
            await send(ws, "input.text.append", text="tidy up the first report")
            await until(ws, "computer.commands")  # the first task is mid-flight, its click not acknowledged
            first = s.job
            await send(ws, "input.text.append", text="no, tidy up the second report instead")
            stopped = await until(ws, "task.updated", state="stopped")
            assert stopped["title"] == "tidy up the first report"
            assert any("redirected" in n for n in stopped["notes"])
            assert first.done() and not s.pending
            await until(ws, "computer.label.updated", label="Thinking")
            await asyncio.sleep(0.02)
            await ws.send(frame(18))  # a redirect plans from a fresh look at the screen
            done = await finish(ws)
            assert done["title"] == "no, tidy up the second report instead"
            assert len(calls) == 2 and "interrupted" in calls[1] and "tidy up the first report" in calls[1]

    asyncio.run(run())


def test_a_spoken_instruction_redirects_too(monkeypatch):
    calls = []
    hold = asyncio.Event()
    monkeypatch.setattr(
        "jumpmaster.server.session.get_provider",
        planner(calls, [["click 4 6", 'done "first"'], ["click 9 9", 'done "second"']], [hold]),
    )

    async def run():
        async with client() as (ws, s):  # stt = fake:search
            await send(ws, "input.text.append", text="tidy up the first report")
            await until(ws, "computer.commands")
            await ws.send(HEADER.pack(2, 0, 1) + SPEECH * 40)
            await send(ws, "input.audio.end")
            assert (await until(ws, "task.updated", state="stopped"))["title"] == "tidy up the first report"
            await until(ws, "computer.label.updated", label="Thinking")
            await asyncio.sleep(0.02)
            await ws.send(frame(18))
            assert (await finish(ws))["title"] == "search"

    asyncio.run(run())


def test_other_clients_cannot_redirect_a_users_task(monkeypatch):
    """Only the user's own words interrupt: a task re-activated from the list
    (or an MCP client) still gets "busy"."""
    hold = asyncio.Event()
    monkeypatch.setattr("jumpmaster.server.session.get_provider", planner([], [["click 4 6", 'done "first"']], [hold]))

    async def run():
        async with client() as (ws, s):
            await send(ws, "input.text.append", text="tidy up the first report")
            await until(ws, "computer.commands")
            job = s.job
            with pytest.raises(ValueError, match="busy"):
                await s.start("something else", user=False)
            assert s.job is job and not job.done()

    asyncio.run(run())


@pytest.fixture
def eager(monkeypatch):
    """A decider that is sure the words so far are a complete request for us."""
    sure = FakeDecider({"addressed_to_agent": 0.95, "intent_complete": 0.95})
    monkeypatch.setattr("jumpmaster.server.session.get_decider", lambda *_: sure)
    return sure


async def early_client(stt, **cfg):
    hub = Hub(Config(provider="fake", decider="fake", stt=f"fake:{stt}", **cfg))
    return hub


async def open_session(hub, tmp):
    ws_cm = ws_connection(hub.websocket, tmp + "/ws")
    ws = await ws_cm.__aenter__()
    await send(ws, "session.create", mode="dry-run", modes=["dry-run", "background", "drive"])
    await until(ws, "session.created")
    await until(ws, "computer.label.updated", label="Listening")
    await ws.send(frame())
    await send(ws, "media.frame.meta", seq=17, display=7)
    s = next(iter(hub.sessions))
    await s.ring.wait_first()
    return ws_cm, ws, s


def test_a_complete_request_starts_before_the_user_stops_speaking(monkeypatch, eager):
    calls = []
    hold = asyncio.Event()
    monkeypatch.setattr("jumpmaster.server.session.get_provider", planner(calls, [["click 4 6", 'done "ok"']], [hold]))
    full = "open the notes app and write hello"

    async def run():
        hub = await early_client(full)
        with socket_dir() as tmp:
            cm, ws, s = await open_session(hub, tmp)
            try:
                for i in range(4):  # 2 s of speech, talk keys still held
                    await ws.send(HEADER.pack(2, 0.1 * i, i + 1) + HALF_SECOND)
                    await asyncio.sleep(0.05)  # audio arrives over time, not in one burst
                started = await until(ws, "task.updated", state="active")
                assert started["title"] == "open the notes app and write"  # the words heard so far
                c = (await until(ws, "computer.commands"))["cmds"][0]  # acting, and no input.audio.end yet
                await ws.send(HEADER.pack(2, 0.5, 9) + HALF_SECOND)
                await send(ws, "input.audio.end")
                noted = await until(ws, "task.updated", task_id=started["task_id"])
                while not any("full request" in n for n in noted["notes"]):
                    noted = await until(ws, "task.updated", task_id=started["task_id"])
                assert s.early is None and s.planning.task == full  # same task, now with the whole sentence
                await ack(ws, c)
                hold.set()
                await finish(ws)
                assert len(calls) == 1  # one task, not two
            finally:
                await cm.__aexit__(None, None, None)

    asyncio.run(run())


def test_no_early_start_when_unsure_or_turned_off(monkeypatch):
    calls = []
    monkeypatch.setattr("jumpmaster.server.session.get_provider", planner(calls, [['done "ok"']]))
    full = "open the notes app and write hello"

    async def run(decider, **cfg):
        monkeypatch.setattr("jumpmaster.server.session.get_decider", lambda *_: decider)
        hub = await early_client(full, **cfg)
        with socket_dir() as tmp:
            cm, ws, s = await open_session(hub, tmp)
            try:
                for i in range(5):
                    await ws.send(HEADER.pack(2, 0.1 * i, i + 1) + HALF_SECOND)
                    await asyncio.sleep(0.05)  # audio arrives over time, not in one burst
                await asyncio.sleep(0.2)
                assert s.job is None and s.early is None and not calls
                await send(ws, "input.audio.end")
                assert (await finish(ws))["title"] == full
            finally:
                await cm.__aexit__(None, None, None)

    asyncio.run(run(FakeDecider({"addressed_to_agent": 0.95, "intent_complete": 0.3})))  # not a full request yet
    calls.clear()
    asyncio.run(run(FakeDecider({"addressed_to_agent": 0.95, "intent_complete": 0.95}), early_start=False))


def test_a_spoken_stop_is_never_an_early_task(monkeypatch, eager):
    calls = []
    monkeypatch.setattr("jumpmaster.server.session.get_provider", planner(calls, [['done "ok"']]))

    async def run():
        hub = await early_client("stop stop stop stop stop stop stop")
        with socket_dir() as tmp:
            cm, ws, s = await open_session(hub, tmp)
            try:
                for i in range(5):
                    await ws.send(HEADER.pack(2, 0.1 * i, i + 1) + HALF_SECOND)
                    await asyncio.sleep(0.05)  # audio arrives over time, not in one burst
                await asyncio.sleep(0.2)
                assert s.job is None and not calls
            finally:
                await cm.__aexit__(None, None, None)

    asyncio.run(run())


def test_over_the_talk_cap_with_early_start_says_what_was_heard(monkeypatch):
    """The first seconds were transcribed while the keys were held, so the
    message must not claim that nothing was sent."""
    monkeypatch.setattr("jumpmaster.server.session.get_provider", planner([], [['done "ok"']]))

    async def run():
        async with client() as (ws, s):
            chunk = SPEECH * 12000  # 1 s
            for i in range(121):
                await ws.send(HEADER.pack(2, i * 1000, i + 1) + chunk)
                if i < 4:
                    await asyncio.sleep(0.02)
            await send(ws, "input.audio.end")
            message = (await until(ws, "error", code="audio"))["message"]
            assert "ran past 120 s" in message and "Only its first seconds were heard" in message
            assert "Nothing was sent" not in message
            assert s.job is None and not s.audio

    asyncio.run(run())


def test_each_frame_reaches_the_model_with_its_time_and_the_time_now():
    """A stream of timestamped frames, not video: the prompt carries when the
    frame was captured and what time it is now on the same clock."""
    from jumpmaster.brain.prompt import build_context
    from jumpmaster.types import Frame

    f = Frame(jpeg=b"", width=100, height=50, t=12.5, seq=3)
    kw = dict(task="task", frame=f, turn=1, max_turns=5, held="", confirmed=[], feedback=[])
    text = build_context(**kw, now=14.0)
    assert "captured at t=12.50s (now t=14.00s)" in text
    assert "now t=" not in build_context(**kw)
