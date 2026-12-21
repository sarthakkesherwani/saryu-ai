# Build, test and troubleshoot

[Home](../README.md) · [User guide](guide.md)

## Local build

Run these commands in Terminal from the repository root on an Apple silicon Mac with macOS 14 or later. A native arm64 shell, Xcode developer tools with Swift 6 or later, and Python 3.9+ with `venv` are required.

```sh
uname -m
xcrun --find swiftc
xcrun --find clang++
python3 --version
./scripts/build.sh
codesign --verify --strict --verbose=2 "dist/Saryu AI.app"
open "dist/Saryu AI.app"
```

The first command should print `arm64`. Budget about 8 GB of free space for the downloads, build products and app. The script uses CMake and Ninja from your path when available. Otherwise it installs them inside `.build/tools` using Python. For a lower memory build, run `JOBS=2 ./scripts/build.sh`.

The script checks the pinned llama.cpp source archive and model against SHA-256 digests, compiles the Metal and Accelerate backends, links the native executable, generates the app icon and signs the bundle locally. The resulting ad hoc signature is for local use. The build does not use an Apple Developer ID or notarization.

The app runs from its own bundle. You can keep `.build` for faster rebuilds. To update a clean checkout, quit the app, run `git pull --ff-only` and build again. Replace your Applications copy with the new bundle if you installed one. Moving the app does not move your chat history.

## Model and runtime

Saryu uses a pretrained 2B model with Unsloth's Q4_K_M quantization. [model_source.py](../scripts/model_source.py) resolves the public Hugging Face repository by its permanent ID and selects the GGUF file at the pinned revision. To inspect the exact download URL, run `python3 scripts/model_source.py`.

[prepare_model.py](../scripts/prepare_model.py) verifies the input digest and updates the GGUF metadata, instructions and chat template. It preserves the tensor data and checks the resulting file against a second digest. The [notices](../Resources/licenses/NOTICE.txt) record the upstream revision and source digest. The original model is covered by the [Apache License 2.0](../Resources/licenses/model-apache-2.0.txt).

The C++ engine uses a 7,168-token context. The app selects up to 15 recent messages and drops older turns as needed to fit a 4,096-token input budget, including instructions. Replies can use up to 3,072 tokens. For long programs, send the relevant function and error message together.

## Orbit animation

The JavaScript and CSS source in `frontend/orbit` comes from the [React Bits Strands registry](https://reactbits.dev/r/Strands-JS-CSS.json). Saryu adds a clear-glass shader option for Orbit. The application ships the generated JavaScript and CSS under `Resources/web/lib`. To rebuild them with Node.js installed, run the following from the repository root.

```sh
cd frontend/orbit
npm ci
npm run build
```

## Native Orbit command engine

The visual Orbit screen animates Strands with microphone levels and hosts the voice-instruction controls. On macOS, the web bridge sends `orbitListen`, `orbitRun`, `orbitConfirm` and `orbitStop` messages to the app. `Voice.listen(command: true)` runs on-device recognition, and `Orbit.runRemote` executes the instruction through the native command engine while mirroring status and confirmation cards back to the widget. On Windows, the same messages use the existing Electron Orbit handlers. The native floating panel remains available for development tests and pointer-click launch animations.

The build pins the MIT-licensed [Freefall source](https://github.com/walidboulanouar/freefall/tree/67d375713405aab12cea4bc5eadab121d822af71), verifies the release archive digest, and builds its native FreefallClient and FreefallCore targets with SwiftPM. Both are linked into Saryu. The app does not start Freefall’s Python server or require another account. The upstream [license](../Resources/licenses/Freefall.txt) ships in the bundle.

The native Orbit command engine builds a numbered table of enabled controls using Freefall’s ElementReader. The local model receives names and roles. The command parser admits only numbered press, focus and text actions. Coordinates, hotkeys, arbitrary execution and unlisted IDs are rejected. Check the proposed action before confirming. ElementCheck revalidates the snapshot and process before the action. The next step uses a new table.

The coding path shares the serial inference queue with chat. It validates source in memory and writes a new, non-overwriting file using a fixed extension. Workspaces and generated code stay outside the repository. The app does not trust editor workspaces or execute generated shell commands.

## Where to make changes

| Path | Responsibility |
| --- | --- |
| [Sources/main.swift](../Sources/main.swift) | AppKit lifecycle, local state, prompt routing, streaming and the WebKit bridge |
| [Sources/Voice.swift](../Sources/Voice.swift) | AVAudioEngine recording, on-device recognition, silence timeout and speech synthesis |
| [Sources/Orbit.swift](../Sources/Orbit.swift) | Floating panel, Accessibility queries, highlights and action confirmation |
| [Sources/OrbitCommand.swift](../Sources/OrbitCommand.swift) | English, Hindi and Hinglish command parsing |
| [Sources/OrbitBrain.swift](../Sources/OrbitBrain.swift) | Local inference for plans, writing and repairs |
| [Sources/OrbitFreefall.swift](../Sources/OrbitFreefall.swift) | Freefall element discovery, decision filtering and target validation |
| [Sources/OrbitProject.swift](../Sources/OrbitProject.swift) | Project folders, generated files, JavaScript and HTML checks |
| [Sources/OrbitApps.swift](../Sources/OrbitApps.swift) | App discovery, spoken aliases and ambiguous names |
| [Sources/OrbitPointer.swift](../Sources/OrbitPointer.swift) | Pointer movement, display coordinates, interruption and the click-through blue arrow |
| [Resources/web/voice.js](../Resources/web/voice.js) | Dictation turn IDs, cancellation, opt-in sending and speech playback controls |
| [Sources/Engine.cpp](../Sources/Engine.cpp) | llama.cpp inference, tokenization, sampling and cancellation |
| [Sources/GamePreview.swift](../Sources/GamePreview.swift) | Separate WebKit window, sandboxed HTML frame, navigation controls and permissions |
| [Resources/web](../Resources/web) | Interface, styles, local fonts, math rendering and syntax highlighting |
| [scripts/python](../scripts/python/README.md) | MicroPython worker sources, checksum and bundle verification |
| [scripts/icon.sh](../scripts/icon.sh) | PNG master to macOS icon conversion |

The UI loads the [SVG mark](../Resources/web/saryu.svg) directly. When changing the mark, export the SVG at 1024 × 1024 with transparency as `Resources/web/saryu.png` before building. The bundled game uses [star-catch.html](../Resources/web/star-catch.html). To refresh its embedded copy after editing the HTML, run the following from the project root.

```sh
python3 - <<'PY'
import json
from pathlib import Path
web = Path('Resources/web')
game = (web / 'star-catch.html').read_text()
(web / 'starter.js').write_text('const exampleGame=' + json.dumps(game) + ';\\n')
PY
```

## Run the tests

Use a separate Python environment for the test tools. The tests automatically use Google Chrome from its normal Applications path on macOS. If you use another Chromium installation, set `SARYU_CHROME` to the executable path. If neither is available, run `python -m playwright install chromium` after installing the requirements.

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r tests/requirements.txt
python tests/test_ui.py
mkdir -p .build
xcrun swiftc Sources/OrbitCommand.swift tests/OrbitTests.swift -o .build/checkOrbit
.build/checkOrbit
xcrun swiftc Sources/OrbitApps.swift tests/OrbitAppsTests.swift -o .build/checkApps
.build/checkApps
./scripts/test-projects.sh
```

Run the project checks after building the app. The Swift checks cover command parsing, punctuation, unsupported input and app resolution. The app discovery test reads local app names without opening them. Browser tests simulate the Swift bridge and model replies, so they can run without the model. They cover dictation review, opt-in sending, stale events, permission errors, spoken replies and Orbit drafts. They exercise idle startup, unsent drafts, quizzes, hints, interruption and retry, chat deletion, the actual MicroPython worker and interactive HTML previews. To check the generated Python bundle, run `python scripts/python/bundle.py --check` with internet access or follow the [offline instructions](../scripts/python/README.md).

Before shipping a build, also check the native app. Launch it offline, wait without sending a message and confirm the conversation stays empty. Send a short maths problem, interrupt a longer answer and try again. Open **Code → Try Star Catch**, score a point, restart and stop. Quit and reopen the app to verify local history. These manual checks cover native behaviour that the browser tests simulate.

To check Orbit on the Mac or PC, open it from the toolbar and confirm that the globe appears beside the chat. Select the voice button beside the globe, grant microphone access and say `Study` or `Open Calculator`; check that the recognised words appear, the instruction runs and any confirmation card can be confirmed or stopped. Close Orbit while it is listening and verify that recognition stops. Press **Escape** and check that your draft is still there. Test dictation separately from the microphone in Study or Code. For native pointer testing, use the native Orbit panel in development tests with `Calculator kholo` and test an insertion in a disposable TextEdit document.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Developer tools missing | Run `xcode-select --install`. If you use Xcode, complete its first launch and verify both `xcrun` commands above. |
| Download failed | Check access to GitHub, Hugging Face and PyPI. Rerun the build. The completed downloads are cached. |
| Hash mismatch | Move only the named cached file out of `.build` and rebuild. If verification fails again, inspect the pinned source and digest before proceeding. |
| CMake reports a different source directory | If you moved the checkout, move `.build/llama-build` aside and rerun the script. |
| Model unavailable | Open the complete app bundle from `dist`. Verify its signature and rebuild if the model file is missing. |
| A response stops early | Shorten the input or ask for the next part. For a game, request one smaller, complete HTML file. |
| Python stops after five seconds | Check loop bounds and input lines. Use a local desktop Python environment for longer jobs or third-party modules. |

Keep credentials, personal examples, `chats.json`, local build products and weights out of commits and public bug reports.
