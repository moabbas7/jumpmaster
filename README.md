<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/jumpmaster-logo-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/jumpmaster-logo-light.png">
    <img src="assets/jumpmaster-logo-light.png" alt="Jumpmaster" width="480" height="120">
  </picture>
</h1>

<p align="center"><b>The best open-source alternative to OpenAI Skydive. Just talk, and it does it.</b></p>

Jumpmaster is an open-source voice and screen agent for macOS, and an alternative to OpenAI Skydive. You talk or type, it sees the screen and clicks, types and scrolls in your apps. It works with the model you choose: OpenAI, Anthropic, Google Gemini, OpenRouter, or a model running on your own machine. A safety gate in code checks every action before it runs, and your screen and voice go only to the model provider you picked.

<p align="center">
  <img src="assets/jumpmaster-demo.gif" alt="Jumpmaster drawing on a small test app: a numbered step on the search field, a box around the Search button, a label, a circle around one result, an arrow to the Send button, and a written answer card." width="840" height="525">
</p>

<p align="center">
  <a href="https://github.com/moabbas7/jumpmaster/actions/workflows/ci.yml"><img src="https://github.com/moabbas7/jumpmaster/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14 or later">
</p>

## Install

macOS 14 or later. The download is built for Apple silicon.

**DMG.** [Download Jumpmaster-macOS.dmg](https://github.com/moabbas7/jumpmaster/releases/latest/download/Jumpmaster-macOS.dmg), open it and drag Jumpmaster to Applications.

**One line in Terminal.** The installer checks the download's SHA-256 against the release's `SHA256SUMS` before installing, and stops if the checksum is missing or does not match. It never uses sudo.

```bash
curl -fsSL https://moabbas7.github.io/jumpmaster/install.sh | sh
```

**Homebrew.**

```bash
brew install --cask moabbas7/jumpmaster/jumpmaster
```

**From source.** Needs the Command Line Tools (`xcode-select --install`; Xcode is not needed) and Python 3.11+ or [uv](https://docs.astral.sh/uv/).

```bash
git clone https://github.com/moabbas7/jumpmaster && cd jumpmaster && make app
open app/build/Jumpmaster.app
```

**First open.** Jumpmaster is not notarized by Apple yet, so macOS blocks the first open of the DMG build:

1. Drag Jumpmaster to Applications and open it once. macOS says it cannot check it.
2. Open **System Settings > Privacy & Security** and click **Open Anyway**.

Once is enough. The one-line installer skips this step: it checks the download against `SHA256SUMS` first and only then clears the quarantine flag on Jumpmaster.app.

## Quick start

You do not need an API key to try it.

1. Open Jumpmaster. Onboarding asks for the macOS permissions it needs and tells you plainly what it will send and to whom.
2. On the "Pick a model" step, choose **Demo**: a scripted model that needs no key and no network.
3. Onboarding ends with a **dry run**: Jumpmaster plans steps on your real screen and shows where it would act, and clicks nothing.

From a source checkout, the same demo runs in the terminal:

```bash
make demo                     # scripted dry run, no key needed
make doctor                   # what is missing, and how to fix it, in plain words
```

When you are ready for real work, pick a model in onboarding or Settings and paste its key (saved in your login Keychain). See [Models](#models).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/jumpmaster-app-popover-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/jumpmaster-app-popover-light.png">
    <img src="assets/jumpmaster-app-popover-light.png" alt="The Jumpmaster menu-bar popover: a field to type a request with the talk shortcut shown beneath it, the mode switch, and a running task with its steps and a Stop button." width="360">
  </picture>
  <img src="assets/jumpmaster-app-onboarding-light.png" alt="Jumpmaster onboarding, the Pick a model step." width="440">
</p>

### Using the app

**Talk: hold ⌃Space** (Control and Space) from any app, and let go when you are done. The default is ⌃⇧Space (Control+Shift+Space) on a Mac with more than one keyboard layout, because macOS switches the input source on ⌃Space there. Or type in the popover. The shortcut is shown on the last onboarding screen, under the popover's ask field and in Settings > Shortcuts. Before you have a model key, try an instant command such as "scroll down" from the onboarding dry run.

If short push-to-talk clips are transcribed in the wrong language, add an ISO 639-1 language code (such as `fr` for French or `zh` for Chinese) at the top level of the brain's `~/.config/jumpmaster/config.toml`:

```toml
stt_language = "fr"
```

Restart the brain for the change to take effect (quit and reopen the app if it starts the brain for you). For a brain you start yourself, you can also set `JUMPMASTER_STT_LANGUAGE=fr`. The code goes to speech-to-text (OpenAI, Groq, a compatible server, whisper-local or Gemini) and tells the planner how to read you; Live mode detects the language itself. Leave it unset or empty to keep automatic language detection.

**Early start.** While you hold the talk keys, the brain transcribes what you have said so far about once a second (at most 8 times per recording). When those words are already a complete request, it starts on the first step and receives the full sentence when you let go. Each check is one more speech-to-text request to the speech service you chose. To wait for the whole sentence every time, set `early_start = false` in the same config file.

**Change your mind mid-task.** Type or say a new instruction while a task runs: the running task stops (as with Esc twice) and Jumpmaster plans the new one from the screen as it is. Settings requests such as "move slower" or "make the overlay text white on dark blue" change the setting and leave the running task alone.

- **Open shortcut** (⇧⌘Space by default): opens Jumpmaster, and stops the task if one is running. It is a toggle.
- **Dock.** Turn on Settings > Startup > "Show in Dock" and a Dock click does the same: it starts a session, or stops the running task.
- **Pointer speed.** Slow, Normal or Fast in Settings, or by voice: "move slower".
- **Overlay colours.** Ask for them, for example "make the overlay text white on dark blue". The choice is saved in Settings and checked for readable contrast.
- **Spoken replies** are off by default; answers are written on screen. Turn on Speak replies in Settings > Voice to hear them, spoken on your Mac with no key and no network.

<p align="center">
  <img src="assets/jumpmaster-app-settings-light.png" alt="Jumpmaster Settings, General tab: input mode, pointer speed Slow, Normal or Fast, and overlay text and background colours." width="600">
</p>

### Modes

Pick one in the popover.

| Mode | What it does | Your pointer | When you touch the mouse or keyboard |
|---|---|---|---|
| Dry-run | Plans the input and shows the companion at the target. Posts nothing. | untouched | the current command stops |
| Background (app default) | Acts in the app it is working on through Accessibility (press, focus, insert text), else sends input to that app only. Another app can stay in front. | never moves | nothing: keep working in other apps |
| Drive | Uses the real mouse and keyboard, like a person. Needs "Allow Drive mode" in Settings. | moves | you take over: the command stops and held keys and buttons are released |
| Guide | Answers "how do I...?" out loud, then flies the companion to the right spot with a label and can circle, highlight or draw an arrow. Never clicks or types: the app refuses every acting command in this mode. | never moves | nothing: you are meant to follow along |

In every mode, **Esc twice** within one second stops everything. Actions that need your confirmation show a countdown pill with Cancel and Now. If the countdown ends without an answer, the action is not done.

### Permissions

Onboarding walks you through each one and opens the right System Settings page.

| Permission | Why |
|---|---|
| Screen Recording | frames for the model |
| Accessibility | pressing buttons, focusing fields and inserting text; posting input; noticing when you touch the mouse or keyboard |
| Microphone | push to talk, open only while the talk shortcut (⌃Space by default) is held |
| Input Monitoring | only if macOS refuses the listen-only input tap without it |

### How it works

```mermaid
flowchart LR
    U[You<br/>voice or text] --> P
    S[Screen<br/>change-gated, timestamped frames] --> P
    D{Decision model<br/>for me? done? risky?} --> P
    P[Planner model<br/>one command per line] -->|each line as it is written| G
    D --> G
    G[Safety gate<br/>allow / confirm / deny, in code] --> E[Executor<br/>clicks, types, scrolls]
    E --> M[Your Mac]
    M -->|new frames| S
    I[You: Esc twice,<br/>mouse or keyboard] -.->|stop or pause| E
```

- **Frames, not video.** Jumpmaster sends a stream of change-gated, timestamped frames: a frame goes out when the screen changes, downscaled and stamped with its time, so the model has a sense of time passing. Capture uses ScreenCaptureKit and is Retina and multi-display aware.
- **Commands run as they stream.** The planner writes one command per line (`click`, `type`, `press`, `drag`, `scroll`, ...) and each line is handled the moment it is complete.
- **A fast decision model.** Bounded questions (is this speech for me, is the step done, is this action risky, is the plan stale) go to a typed decision backend instead of the planner.
- **Instant commands, no model.** "Scroll down", "next tab", "zoom in", "press cmd+t", "open Safari" and similar requests are matched before any model call and go through the same safety gate. See [Command grammar](#command-grammar).

Jumpmaster has two parts. The **brain** (Python, `src/jumpmaster/`) holds the planner loop, decision model, safety gate and task list, and listens on a local WebSocket (`jumpmaster serve`). The **app** (Swift, `app/`) captures the screen, shows the overlay and executes commands. They speak the protocol in [`protocol/`](protocol/README.md). Experimental Windows and Linux clients live in [`clients/`](clients/README.md).

## Models

One `vendor:model` string picks the planner. There are no vendor SDKs; every adapter is a thin HTTP client.

| Provider string | Uses |
|---|---|
| `openai:<model>` | OpenAI Responses API, streamed |
| `openai-realtime:<model>` | OpenAI Realtime over WebSocket |
| `anthropic:<model>` | Anthropic Messages API, streamed |
| `gemini:<model>` | Google Gemini, streamed |
| `gemini-live:<model>` | Gemini Live API (audio and frames in) |
| `gemini-computer-use:<model>` | Gemini Computer Use, actions converted to commands |
| `openrouter:<model id>` | any model on OpenRouter, e.g. `openrouter:anthropic/claude-haiku-5.5` |
| `deepseek:<model>` | DeepSeek Chat Completions, streamed with thinking off, e.g. `deepseek:deepseek-flash` (`deepseek-v4-pro` cannot read images) |
| `ollama:<model>`, `lmstudio:<model>`, `vllm:<model>`, `openai-compatible:<model>` | local or self-hosted servers |
| `chatgpt:` or `chatgpt:<model>` | your ChatGPT plan, no API key: runs the Codex CLI you installed and signed in with (`codex login`), locked down (no shell, apps, web search or MCP servers, read-only, ephemeral) to one tool that returns command lines. In the app: Settings > Models > Use my ChatGPT plan |

Decision models (`--decider`): `openai:gpt-6-luna` (OpenAI Decisions API), `structured:<provider string>` (JSON answers from any provider above), `jev` (TypeSafe), `jev:openrouter:typesafe/jev-1.14` (Jev through OpenRouter's Decisions API, same OpenRouter key as the planner), `local` (offline heuristics, used when no key is set).

With `run --voice-file`, the decision model checks whether you were addressing Jumpmaster. If the model gives no answer, Jumpmaster skips that utterance and keeps listening. When the file ends without an accepted request, the command exits with code 3 if transcription or a decision failed, or code 1 for silence or background speech alone.

Speech-to-text (`--stt`) for push to talk: `openai:gpt-4o-mini-transcribe` by default, `deepseek:asr`, `gemini:<model>`, or on this computer, with no key (table below). `jumpmaster serve` and the app use `deepseek:asr` by themselves when DeepSeek is the model and no OpenAI key is set.

| Model | Download | Notes |
|---|---|---|
| `parakeet:v3` | 670 MB | recommended, 25 European languages |
| `canary:180m-flash` | 580 MB | English, French, German or Spanish, following your Mac's language |
| `whisper:small` | 250 MB | 99 languages, weaker on single words |
| `whisper:turbo` | 1.1 GB | 99 languages, slow on Intel Macs |

In the app, download and pick one in Settings > Voice. From the command line: `jumpmaster speech-model install parakeet:v3`, then `jumpmaster serve --stt parakeet:v3`. The speech engine (ONNX Runtime, about 121 MB) comes with Jumpmaster.dmg; a source install adds it when its Python is 3.12 or 3.13 (`make app`, or `pip install -e '.[local-stt]'`). Nothing installs Python packages later: Settings > Voice only downloads the model. While a model here is in use, your voice stays on this Mac and Live mode stays off. Files come from Hugging Face, pinned to a revision and checked by SHA-256; a copy already downloaded by Handy is reused. After that, transcription is offline. Parakeet and Canary are by NVIDIA (CC BY 4.0), Whisper by OpenAI; the ONNX files are by istupakov and onnx-community.

Keys are read from environment variables (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`, `DEEPSEEK_API_KEY`, ...) at call time and never written to disk. Use another variable name with `--key-env anthropic=MY_CLAUDE_KEY`. See `.env.example`.

**Pointer lane (optional).** With `JUMPMASTER_POINTER=dexter` and `JUMPMASTER_DEXTER_URL=ws://host:port/ws` pointing at a running [Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) server (Apache 2.0, not bundled; you run it yourself), the planner can write `point "Click the \"Apply\" button"` and a small pointer model finds the target. The clicks, scrolls and drags it returns go through the same safety gate and modes. It only sees frames of the one app the client targets. `jumpmaster doctor` checks the connection. The instruction text and the app's frames go to that server: for a remote one use `wss://` or an SSH tunnel and set `DEXTER_SERVER_KEY` (server) and `JUMPMASTER_DEXTER_KEY` (Jumpmaster); `ws://` to another host is refused unless `JUMPMASTER_DEXTER_ALLOW_CLEARTEXT=1`.

**Speed presets.** In the app, Settings has **Speed: Default / Fastest** for each provider and shows which planner and decision models each preset uses. The presets are labelled "not benchmarked" until they have been tested; see the [Roadmap](#roadmap).

**Demo.** `fake:demo` is the scripted model behind the Demo choice in onboarding and `make demo`. It needs no key and no network.

**Config.** Any config field can be set in `~/.config/jumpmaster/config.toml`, or as an environment variable named `JUMPMASTER_<FIELD>` (for example `JUMPMASTER_PROVIDER`, `JUMPMASTER_DECIDER`, `JUMPMASTER_MAX_TURNS`, `JUMPMASTER_OLLAMA_BASE_URL`). See `.env.example`.

## Safety

Jumpmaster acts for you, and you can always stop it.

- **A gate in code.** Every command is allowed, held for your confirmation, or denied before it runs. The rules are code on your Mac, not a request to the model. Dangerous shell text is denied outright.
- **Asks only before what you cannot undo.** Sending a message or email, deleting, purchases and payments, and entering credentials ask first, with a countdown (3 seconds by default, 1 to 10 in Settings), Cancel and Now; no answer means no. Everything else runs without a prompt. Settings > Safety can turn confirmations off; the deny rules still apply.
- **Esc twice stops everything.** Press it twice within one second; held keys are released. `--live` refuses to start if it cannot listen for this. The Stop button and the open shortcut stop a running task too.
- **Your input wins.** In the CLI and in the app's Drive and Dry-run modes, moving the mouse or typing stops the agent. In Background mode your pointer is never moved, so you keep working in other apps while it acts. With a gamepad, head pointer or other assistive pointer, set Settings > Safety > Pointer tolerance to Assistive: pointer drift no longer counts as taking over, while a deliberate move, a click or a key still does.
- **Background by default in the app.** Dry-run (plans, posts nothing) and Drive (real mouse and keyboard, its own opt-in in Settings) are one click away. The command line stays dry-run unless you pass `--live` and confirm.
- **Passwords stay out.** Password and secure field values are never read or sent.
- **Signed updates.** Update manifests are signed with the project's own Ed25519 key, and the app refuses anything else. Nothing downloads without your OK.
- **MCP stays local.** HTTP binds to `127.0.0.1` and requires a bearer token. Anyone with the token can use the same brain and see screen images, so share it only with clients you trust.

Report vulnerabilities privately; see [SECURITY.md](SECURITY.md).

## Privacy

- Screen frames, and audio if you use cloud speech, go only to the model provider you chose, directly from your Mac.
- With a local model (Ollama, LM Studio, vLLM) nothing leaves the machine.
- No screen images, video or microphone audio are written to disk in normal use. The only exception is the developer `bench` command, which says so in its help.
- Transcripts, action logs, history and memory stay on your Mac, in `~/.jumpmaster` and `~/Library/Application Support/Jumpmaster` (owner-only). Settings > Privacy has a switch, "Keep a history of tasks and actions" (off removes the file), and a **Delete history** button.
- No telemetry, no analytics, no accounts.
- Update checks are one unauthenticated request to GitHub's releases API, only when you ask or opt into a daily check.
- API keys live in the macOS Keychain. The app hands them only to the brain process it starts, as that process's environment; they are never written to files or logs, and provider errors that echo a key back are scrubbed.

The first time it runs, one screen says what will be sent before any frame is sent: "Jumpmaster sends your screen, your voice and the text of the app you are using to &lt;provider&gt;, while it is running." While it is connected, the menu bar shows what goes where: "Screen → OpenAI" while it works for you, "Shared with OpenAI when you ask" while idle, and "OpenRouter (Google model)" when a router passes your request on.

| What | Whole screen (default) | Private mode (one app) |
|---|---|---|
| Screen frames | Every window on the display you use | That app's windows only, the rest black |
| Voice | While you hold the talk shortcut (⌃Space by default), or always while Live is on | Same |
| Accessibility text | The app being acted on; never password fields | That app only; never password fields |

| Who gets it | What | How often |
|---|---|---|
| Your model (OpenRouter, OpenAI, Anthropic, Google, DeepSeek) | Newest frame, task, accessibility text, your notes for the app in use | Once per planning turn |
| Live model (Google by default, or OpenAI) | Voice and screen | While Live is on: about 1 frame a second while you talk |
| DeepSeek, if it is your model, no OpenAI key is saved and no speech model on this Mac is selected | Push-to-talk audio | Per push to talk |
| OpenAI, if its key is saved | Push-to-talk audio, unless a speech model on this Mac is selected; the action and frame for the safety check | Per push to talk; per click or typed text |

Settings > Privacy switches between the whole screen and Private mode. From the command line, `--exclude-app <bundle id>` hides any app from capture. The full page: [What leaves your computer](https://moabbas7.github.io/jumpmaster/what-leaves-your-computer/).

## CLI

`make app` (or `make brain-only` to skip the app) puts the `jumpmaster` command in `.venv`. To install by hand instead:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -e ".[dev]"            # add ,voice for the microphone: ".[dev,voice]"
```

Grant Screen Recording, Accessibility and Input Monitoring to the terminal you run it from, then check your setup. `doctor` shows permissions, which API keys it can see (names only, never values), the selected model and whether its key is available (here, and in the app), and which models answer, then lists what to fix in plain words, with the exact System Settings page to open:

```bash
jumpmaster doctor
```

Dry run on your real screen. It prints the commands and the OS events they would cause, and injects nothing:

```bash
export OPENROUTER_API_KEY=...       # and OPENAI_API_KEY for the decision model
jumpmaster run --dry-run --text "search for Jev in the browser" \
  --provider openrouter:anthropic/claude-haiku-5.5 --decider openai:gpt-6-luna
```

When the dry run looks right, go live. Jumpmaster asks you to confirm first. Press **Esc twice** within one second to stop everything; touching the mouse or keyboard pauses the agent.

```bash
jumpmaster run --live --text "search for Jev in the browser" \
  --provider openrouter:anthropic/claude-haiku-5.5 --decider openai:gpt-6-luna
```

Talk instead of typing:

```bash
jumpmaster run --voice --provider gemini:gemini-3.1-flash-lite           # microphone
jumpmaster run --voice-file hello.wav --provider gemini:gemini-3.1-flash-lite
jumpmaster run --voice-file hola.wav --stt whisper-local --stt-language es   # voice stays on this Mac (below)
jumpmaster replay runs/                                                  # timing table of the last run
```

More commands:

| Command | What it does |
|---|---|
| `jumpmaster run` | Run the agent loop (`--text`, `--voice`, `--voice-file`, `--dry-run` by default, `--live`) |
| `jumpmaster serve` | Run the brain behind a local WebSocket for the app (`--host`, `--port`, default `127.0.0.1:8765`) |
| `jumpmaster doctor` | Check permissions, keys and providers (`--ping` sends a tiny request to each provider with a key) |
| `jumpmaster models --provider openrouter` | List a provider's public models (`--vision`, `--tools`, `--refresh`); no key is sent |
| `jumpmaster replay runs/` | Print a recorded run with its timing table |
| `jumpmaster bench` | Measure capture and provider latency (developer tool; `bench live` saves frames to its output folder) |
| `jumpmaster speech-model install\|status\|remove` | Manage the on-device speech-to-text model |
| `jumpmaster notes` | Per-app notes: instructions the model follows in one app only |
| `jumpmaster update` | Check GitHub for a signed newer release, or download and verify it |
| `jumpmaster mcp` | Serve MCP over stdio or HTTP |

Every action logs observation, transport, inference, dispatch, app response and feedback time to local JSONL; `jumpmaster replay` prints the table.

### Voice that stays on your Mac

`--stt whisper-local` (in the app: Settings > Voice > "Voice stays on this Mac") turns speech into text on a Whisper server on this Mac. Jumpmaster sends the audio only to a literal loopback address (127.0.0.1 or ::1), never follows a redirect, ignores proxy settings for this call and sends no key. Live mode is refused while it is on, because Live streams the microphone to its model. The text of your request still goes to the model you picked. No model is bundled; install the server once (tested with whisper.cpp v1.9.5, commit `d1be6fde11ac6e0407606b4e42fe72d34add8037`):

```bash
git clone --depth 1 --branch v1.9.5 https://github.com/ggml-org/whisper.cpp
cmake -S whisper.cpp -B whisper.cpp/build -DCMAKE_BUILD_TYPE=Release -DWHISPER_BUILD_SERVER=ON -DWHISPER_SDL2=OFF -DWHISPER_CURL=OFF
cmake --build whisper.cpp/build -j 8 --target whisper-server
curl -L --fail -o whisper.cpp/models/ggml-base.bin \
  https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-base.bin
shasum -a 256 whisper.cpp/models/ggml-base.bin   # 60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe
whisper.cpp/build/bin/whisper-server --host 127.0.0.1 --port 8178 \
  --inference-path /v1/audio/transcriptions -l auto -m whisper.cpp/models/ggml-base.bin
jumpmaster doctor --stt whisper-local --stt-language es   # does the local server answer?
```

Use a multilingual model (not `.en`) for other languages, and `-l auto` (the server's own default is English). Another port: `JUMPMASTER_WHISPER_LOCAL_BASE_URL=http://127.0.0.1:PORT/v1`. `--stt-language` takes an ISO 639-1 code (`es`, `fr`, `de`, `pt-BR`, `ar`, `hi`, `zh`, `ja`, `ko`, `ru` ...).

Per-app notes are instructions the model follows in one app only. They are sent with a request only while that app is the target app or in front, never for other apps, and they never turn confirmations off. Up to 10 apps, 5 notes each; stored in `~/.jumpmaster/app-notes.json`. In the app: Settings > Privacy > Notes for one app, which lists the apps that are running under the names your Mac gives them (so on a French Mac, Mail is Courrier). Set `app_notes = false` in the config to never send them:

```bash
jumpmaster notes add Mail "Sign emails with 'Best, Sam'"
jumpmaster notes                                                         # list them
jumpmaster notes remove Mail                                             # or: jumpmaster notes clear
```

### Command grammar

```
move X Y            click X Y [left|right|middle] [xN]     double X Y
drag X1 Y1 X2 Y2    scroll X Y DX DY                        type "text"
press KEY[+KEY]     hold KEY | release KEY                  wait MS
hold mouse [left|right|middle] | release mouse
inspect X Y W H     say "short spoken reply"                done "summary"
task add "..." | task activate ID | task done ID | note "..."
point "Click the \"Apply\" button"   (pointer lane, when configured)
press #N            type #N "text"      focus #N             (accessibility element N)
open "Safari"       open "Downloads"                        (open an app or a folder)
point X Y ["label"] | point #N ["label"]                     (Guide mode: show, never act)
circle X Y R        arrow X1 Y1 X2 Y2   highlight X Y W H    clear   (ink on the overlay)
```

**Instant commands.** These requests skip the model: the brain matches them first and sends the lines above through the same safety gate and mode.

| Say or type | Runs |
|---|---|
| scroll up / down [N], scroll down a bit | `scroll` at the pointer (push to talk) or the screen centre |
| next tab, previous tab | `press control+tab`, `press control+shift+tab` |
| zoom in, zoom out | `press cmd+=`, `press cmd+-` |
| press cmd+t, press return | `press ...` |
| click, double click, right click | at the pointer when you release the talk shortcut (⌃Space by default) |
| type hello, type "see you at 5, ok" | `type "..."` (quote text that reads like a task) |
| open Safari, open the Downloads folder | `open "..."`: Background opens without taking focus, Drive brings it forward, Dry-run only checks the name |
| again, a little more | repeats the last scroll (or half of it) within 15 seconds |

Coordinates are screenshot pixels; the executor maps them to screen points. When the app limits itself to one target app, each turn also lists that app's accessibility elements as `#N`, and the model can act on an element by its number instead of guessing pixels. The app checks the element again right before acting and refuses if it changed.

For models that use a 0–1000 grid, Guide scales each point of a pen or marker stroke to the screenshot. It clips the bounds of boxes, highlights, ellipses and eraser marks to the frame. If both ends of a line or arrow land on one pixel, Guide rejects it.

### Building and testing the app

```bash
make app                             # .venv brain + app/build/Jumpmaster.app, ad-hoc signed
make app-debug                       # same with a faster debug build
make app-stable                      # signed with a local identity so permissions survive rebuilds
```

Every ad-hoc build has a new signature, and macOS ties Screen Recording, Accessibility, Input Monitoring and Microphone to it, so after a rebuild those permissions quietly stop working (System Settings still shows them on, for the old build). If you rebuild often, use `make app-stable`: it creates a self-signed signing identity in its own keychain on the first run (`app/scripts/local-identity.sh`) and signs every later build with it, so the permissions you grant once are kept. The identity stays on your Mac and is not a Developer ID. Switching an existing install from ad-hoc to `make app-stable` needs one last round of granting.

When nothing answers at the brain URL (`ws://127.0.0.1:8765/v1/session` by default), the app starts the brain from this folder's `.venv` (or with `uv run`) using the model you picked, and stops it when you quit. The key you paste in onboarding or Settings is stored in your login Keychain and handed only to that brain process, as its environment: never over the network, never to files or logs. Saving a key or picking another model restarts that brain, so a pasted key works right away. If something is missing, the popover says what to run. The brain's log is `~/Library/Logs/Jumpmaster/brain.log`.

To run the brain yourself (another port, a remote machine, your own keys from the environment), start it first and the app uses it as is, or turn off "Start the brain automatically" in Settings. Keys saved in the app are not sent to a brain you started; export them before `jumpmaster serve`:

```bash
jumpmaster serve --provider openrouter:anthropic/claude-haiku-5.5 --decider openai:gpt-6-luna
```

For scripts and CI there is a headless client with the same stack and no UI:

```bash
app/build/jumpmaster-client doctor           # permissions, displays, keyboard layout
app/build/jumpmaster-client connect --brain ws://127.0.0.1:8765 --mode background --target-app FixtureApp
```

Swift tests run offline (no capture, no microphone, no posted input):

```bash
app/scripts/test.sh                  # use this rather than plain `swift test` with only the Command Line Tools
```

Background mode is tested end to end against `FixtureApp`, a small test app in the package.

## MCP

Use Jumpmaster from Claude Code, Codex, Cursor or any other MCP client.

`jumpmaster mcp` serves MCP over stdio. For HTTP, set `JUMPMASTER_MCP_TOKEN` to a random secret generated with `openssl rand -hex 32`, start `jumpmaster mcp --http 127.0.0.1:8766`, and send `Authorization: Bearer <token>` on every request to `http://127.0.0.1:8766/mcp`. Put your provider keys in the environment the server starts in. If a client cannot find `jumpmaster`, use the full path from `command -v jumpmaster`.

Claude Code:

```bash
claude mcp add jumpmaster -- jumpmaster mcp
```

Codex (`~/.codex/config.toml`):

```toml
[mcp_servers.jumpmaster]
command = "jumpmaster"
args = ["mcp"]
```

Cursor (`.cursor/mcp.json`):

```json
{ "mcpServers": { "jumpmaster": { "command": "jumpmaster", "args": ["mcp"] } } }
```

Tools:

| Tool | What it does |
|---|---|
| `jumpmaster_observe` | Latest screen frame plus label, mode and tasks |
| `jumpmaster_run_task` | Start a task (`text`, `mode`, optional `provider` and `decider`); returns a task id |
| `jumpmaster_task_status`, `jumpmaster_tasks` | Follow one task or list them |
| `jumpmaster_act` | Send command lines, validated and passed through the safety gate |
| `jumpmaster_decide` | Ask the decision model typed questions about the current frame |
| `jumpmaster_point` | Hand one mouse step (`Click the "Apply" button`) to the optional pointer lane |
| `jumpmaster_stop` | Stop the planner and cancel pending commands |
| `jumpmaster_set_mode` | Switch between `dry-run`, `background`, `drive` and `guide` while idle |

Run `jumpmaster serve` with the app connected and the MCP server drives the app through the same brain. With no app connected, it captures the screen itself and runs in dry-run only.

## Live mode

Live mode keeps one realtime multimodal model connected: it hears you continuously, sees the screen as it changes (about one frame per second while you talk, fewer when idle) and acts through tool calls while you are still speaking. It is separate from the `--live` flag, which only turns off dry-run.

- **Tools.** `act` runs command lines, `find` resolves a described target from the target app's accessibility tree first and falls back to a grounding model, `check` asks the decision model whether something is done, `say` shows text in the speech bubble, and `task` hands longer multi-step work to the regular planner.
- **Same safety.** Every action goes through the same gate as the rest of Jumpmaster: confirmation for sends, deletes, payments and credentials, the Dry-run, Background and Drive modes, and Esc twice. Raw coordinates are only accepted near something `find` returned.
- **Privacy.** Live streams your voice and the whole screen to the Live model while it is on. In Private mode only the app you pick is captured and read: accessibility lookups read that app only and anything outside its windows is masked out of the frames. Password field values are never read in either mode.
- **Providers.** `live_provider` in `jumpmaster.toml`: `gemini-live:<model>` (default) or `openai-realtime:<model>`. `qwen:<model>` (Qwen Omni realtime) is experimental and untested: the CLI can use it, the app never offers it. `fake:fixture` runs offline for tests.

Turn it on with **Live** in the app's popover, or headless with `app/build/jumpmaster-client connect --target-app FixtureApp --mode background --live`. `jumpmaster bench live` compares Live mode with the planner loop on `FixtureApp`. It reports the runs, success rate, and median and p95 latencies. For the first action it also splits the time into capture to model response, model response to input posted, and posted to result back. Add `--clients headless,overlay` to run the same requests with the companion overlay the app shows. Every run, failures included, goes to `results.json`.

Live mode is a preview. Results with real models are still being measured, and the OpenAI Realtime backend has not been run against the live API yet.

## Skydive feature parity

What OpenAI describes for Skydive on [its announcement page](https://openai.com/index/meet-skydive/) (dated December 14, 2026), and what Jumpmaster does. Jumpmaster is not affiliated with OpenAI.

| Feature | OpenAI Skydive, per its page | Jumpmaster |
|---|---|---|
| Typed or spoken instructions | Type or use voice, switching within a session | Yes: push to talk or type in the popover |
| Early start on partial speech | "Will often start working on the first step of a task while you're still describing the full request" | While you hold the talk keys, the words so far are checked about once a second; when they are already a complete request it starts, and gets the full sentence when you let go. In Live mode the model acts while you talk |
| Redirect mid-task | You can give feedback and change direction as it works | Type or say a new instruction while it works: the running task stops and it replans from the screen as it is, knowing what it was doing |
| Overlay drawings with colour change | Overlays graphics, draws simple visuals, annotates apps, replies with on-screen text; background and text colour can be changed by asking | Circles, arrows, highlights, labels and text replies; overlay text and background colours change by asking, are saved in Settings and are checked for contrast |
| Guide / teach mode | Teaching example: "it can circle where on the screen you should click" | Guide mode explains, points and draws, and never clicks or types |
| Pointer speed | Mouse speed can be slowed down or sped up | Slow / Normal / Fast in Settings or by voice |
| Start and stop | Start from the Skydive icon in ChatGPT, the Dock or a shortcut; stop with the stop button, Escape twice or the same shortcut | Start from the menu bar, the Dock (optional) or a shortcut; stop with Stop, Esc twice or the same shortcut |
| User input priority | "Skydive will always prioritize user inputs over agent inputs" | Moving the mouse or typing stops the agent in Drive and Dry-run; Background never moves your pointer |
| Review pause | "Will also ask for your review and pause for a few seconds before taking certain actions, like sending a message or permanently deleting files" | Pauses with a countdown before sending, deleting, paying or entering credentials. If you do not answer, it does not do it |
| Real-time safety checks | Safeguards check what it is about to say or do in real time and can block the response or stop the action | A safety gate in code allows, confirms or denies every command before it runs |
| Screen input | "Live video feed of the entire desktop" | A continuous stream of change-gated, timestamped frames (not video) |
| Nothing recorded to disk | "We don't save images or video of your screen or audio from your microphone during use of the Skydive app for any reason" | No screen images, video or microphone audio are written to disk in normal use |
| Speed tiers | "Default" and "Fastest" | Speed: Default / Fastest presets per provider, labelled "not benchmarked" until tested |
| Any model | Runs on OpenAI's models inside the ChatGPT app | Any: OpenAI, Anthropic, Gemini, OpenRouter, local models, OpenAI-compatible servers |

## Roadmap

- Windows and Linux clients. Experimental clients are in [`clients/`](clients/README.md) for contributors. CI attaches an experimental, unsupported Linux AppImage to releases; there is no supported download for either system yet.
- A notarized build, so the first open needs no "Open Anyway".
- Benchmarked model presets, replacing the "not benchmarked" labels on Speed: Default / Fastest.

Ideas and bug reports are welcome in [issues](https://github.com/moabbas7/jumpmaster/issues).

## Contributing

Pull requests are welcome. Tests run offline with no network and no real input. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup and the rules that keep this safe to run on people's machines.

```bash
make test                     # Python tests, then Swift tests (CI runs the same on macOS)
```

## License

MIT. See [LICENSE](LICENSE).

Not affiliated with OpenAI.
