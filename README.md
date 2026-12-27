<p align="center"><img src="Resources/web/saryu.png" width="84" height="84" alt="Saryu AI waterfall"></p>

<h1 align="center">Saryu AI</h1>
<p align="center">An offline study and coding assistant for macOS and Windows.</p>

Ask a question by voice or text, listen to explanations, practise with quizzes and hints, run Python, and preview HTML games. Open **Orbit** for the Strands animation and give voice instructions to open apps, switch workspaces and create small projects. Saryu waits for you to send your question by default.

![The Saryu study screen with one prompt box, Study and Code tabs, and four study shortcuts](docs/saryu.png)

## Run on Windows

Use an x64 Windows 11 PC. Open the latest successful **Saryu Windows** build in GitHub Actions and download **Saryu-AI-Windows-x64** from Artifacts. Extract both ZIP layers, then run **Saryu AI.exe** from the extracted folder. Keep the whole folder together. The first launch offers a verified model download of about 1.3 GB. Game Preview and the Python editor work before the model is installed. The package is unsigned. [Windows builds](https://github.com/sarthakkesherwani/saryu-ai/actions/workflows/windows.yml)

Windows includes Study, quizzes, hints, the Code workspace, Python, game previews and Orbit with voice instructions for apps, searches, controls and small code projects. Voice uses installed Windows speech components. Use **Ctrl+Shift+O** for Orbit. [User guide](docs/guide.md)

To build the same Windows ZIP locally, install Node.js 24 and Python 3, then run these commands from Git Bash.

```sh
bash scripts/get-windows-runtime.sh
cd windows
npm ci
npm test
npm run package:win
```

## Build and open the Mac app

Use an Apple silicon Mac running macOS 14 or later with about 8 GB of free disk space, Python 3.9 or later, and current Xcode developer tools. The first build needs internet access. After that, you can use the app offline without an account or API key.

1. Open Terminal. If you don't have the developer tools yet, run `xcode-select --install` and finish the installation.
2. Quit any open copy of Saryu AI. Clone the project and build the app.

   ```sh
   git clone --branch main https://github.com/sarthakkesherwani/saryu-ai.git saryu-ai-current
   cd saryu-ai-current
   ./scripts/build.sh
   open -n "$PWD/dist/Saryu AI.app"
   ```

Orbit shows a small glass globe and a microphone button for voice instructions. The final command opens the app from this build folder.

3. To keep Saryu in Applications, quit it and drag **Saryu AI.app** from `dist` to **Applications** in Finder.

The build verifies the model, inference source and Freefall source downloads, compiles the native app and signs it locally. The largest download is about 1.3 GB. The app bundle and weights stay out of Git. See the [build guide](docs/development.md) for troubleshooting, updates and tests.

## Try it

| What you want to do | Where to start |
| --- | --- |
| Talk to Saryu | Tap the microphone, ask your question, review it and choose **Send**. Choose **Read aloud** on any completed answer. |
| Open Orbit | Select **Orbit** to see Strands. Select the microphone beside the globe and say “Open Calculator” or “Study” to give a voice instruction. Press **Escape** to close Orbit. |
| Create a code project | With Orbit open, say “VS Code me Python calculator banao”. Choose **New folder** or **Choose folder…** and follow the check result. |
| Work inside an app | With Orbit open, say “In Notes create a new note”. Orbit reads available controls and asks you to confirm the next action. |
| Understand a topic | In **Study**, ask “Why does the moon look different each night?” |
| Get unstuck | Type “Give me one hint for solving 5x − 4 = 21.” |
| Practise | Ask “Quiz me on photosynthesis.” Send one answer at a time. Use **End quiz** when you're done. |
| Write Python | Choose **Code → Open editor → Python**. Run the example or paste in your own program. |
| Play a game | Choose **Code → Try Star Catch**. Click the star to start a 20-second round. |
| Build a game | In **Code**, ask for a small HTML game with a score and a restart button. Review the code and choose **Preview**. |

[Read the user guide](docs/guide.md) for shortcuts, saving files, customising the app and managing chat history.

## iPhone and Android

The native mobile app is in [`mobile/`](mobile/README.md). It brings the Study, Quiz, Hints and separate Code workspaces to phones, with local HTML game previews. The small Saryu model downloads once to private phone storage, then answers offline. iOS uses native liquid glass on supported versions; Android uses a matching frosted glass treatment.

## How it works

Saryu runs a compact, pretrained 2B language model on your Mac through llama.cpp and Metal. The build adapts the model metadata, instructions and chat template. The original weights are unchanged. The model can make mistakes and has no live web access. Check important answers and review generated code before running it.

Orbit renders the [Strands component](https://reactbits.dev/animations/strands) from a local React bundle. Voice instructions use [FreefallCore and FreefallClient](https://github.com/walidboulanouar/freefall/tree/67d375713405aab12cea4bc5eadab121d822af71/app) with Saryu’s local model on macOS, and the bundled Electron handlers on Windows. See [voice instructions and projects](docs/guide.md#orbit) for supported commands and limits.

The Python editor uses MicroPython in a worker. Self-contained HTML games run in a separate WebKit preview. [Development notes](docs/development.md) cover the architecture, model provenance, bundled libraries and limitations.

## Privacy

Voice input starts only when you tap a microphone button. It requires an available on-device English or Hindi language and macOS Microphone and Speech Recognition permissions. Orbit understands supported English, Hindi and Hinglish voice instructions. Working with controls in other apps requires Accessibility permission on macOS. Opening websites and confirmed searches use your browser and an internet connection. See [voice and Orbit setup](docs/guide.md#voice-assistance).

Chats, editor drafts and preferences are stored locally in `~/Library/Application Support/Saryu AI/chats.json`. This is a plain-text file. Avoid entering passwords or other secrets. **Settings → Delete all chats** clears conversation history and keeps your preferences and editor drafts.

## Credits and licenses

The [third-party notices](Resources/licenses/NOTICE.txt) identify the base model revision, quantization and bundled dependencies. Their license texts are in [Resources/licenses](Resources/licenses/). No project-wide license has been selected for the original Saryu AI code or artwork.
