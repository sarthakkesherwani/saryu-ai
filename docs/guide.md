# Using Saryu AI

[Home](../README.md) · [Build and development](development.md)

## Study

Choose **Study** to ask a question. The suggested prompts fill the message box so you can change the topic before sending. Type in the language you want to use.

- **Explain a topic** starts an explanation. Include your class or choose a learning level in Settings.
- **Solve maths** gives you a place to enter your problem. Ask for the working if you want to check each step.
- **Get a hint** asks for one clue. You can ask for another without starting a new chat.
- **Quiz me** starts a question at a time. Type your answer and send it for feedback. Click **End quiz** to go back to a regular conversation.

Try “Quiz me on the water cycle” and then “Give me a hint.” The model may still get an answer wrong or reveal more than you wanted. Compare the result with your textbook.

## Voice assistance

1. Select English or Hindi under **Settings → Voice input**. The Mac needs an available on-device recogniser for that language. Check **System Settings → Keyboard → Dictation** if it is unavailable.
2. Tap the microphone beside **Send** and allow **Speech Recognition** and **Microphone** when prompted. You can change these later in **System Settings → Privacy & Security**.
3. Speak a question. Pause for about two seconds or tap the microphone again to finish. **Cancel** or **Escape** restores the previous draft. Listening ends after at most 45 seconds.
4. Review the words and choose **Send**. To skip review for a new voice question, choose **Settings → After dictation → Send after pause**. Dictating into an existing draft still requires Send.

Voice replies play aloud by default. Change **Read voice replies** in Settings to turn this off. Select **Read aloud** below a finished answer to hear it again. **Stop reading** ends playback. Saryu skips fenced code blocks and reads up to 6,000 characters. Installed system voices vary by Mac.

## Orbit

Select **Orbit** or press **⌘⇧O** on macOS or **Ctrl+Shift+O** on Windows. A small clear glass globe appears at the bottom of the chat. Speak near the microphone while Orbit is open to move the strands. Allow microphone access if prompted. Orbit uses the sound level for motion. Press **Escape** or select **Close Orbit** to hide the globe and stop its microphone. The microphone in Study or Code still dictates messages into the composer.

### Voice instructions

Select the globe itself, or the microphone button beside it, and say an instruction in English, Hindi or Hinglish. Orbit pauses the sound-reactive animation while it listens, shows the recognised words, and runs the instruction when you pause. Select the globe or microphone again to cancel listening; keyboard users can focus the globe and press **Enter** or **Space**. The globe's ring and label show when it is listening, working, waiting for confirmation or needs another try. Speech recognition depends on the installed device language; see [Voice assistance](#voice-assistance) for language setup.

Orbit can open apps and websites, switch Saryu workspaces, run searches, ask Saryu a question, and help with supported controls in another app. Some actions show a card with **Confirm** or **Stop** (and **Choose folder…** for projects) beside the globe. Review the target and choose **Confirm** or say “Confirm” to continue. Choose **Stop**, say “Stop” or “Ruk jao”, or press **Escape** to cancel. Search results and websites need an internet connection.

| Example instruction | What happens |
| --- | --- |
| `Study`, `Code mode kholo`, `Open editor` | Switch to a Saryu workspace and close Orbit. |
| `Open Calculator`, `Spotify kholo`, `सफारी खोलो` | Find and open the app. |
| `Open Safari and open YouTube` | Launch Safari and open YouTube in it. |
| `YouTube pe fractions search karo`, `Search for eclipses` | Preview the query before choosing Confirm. |
| `Ask Saryu why the sky is blue` | Put the question into an empty Study draft for review. |
| `VS Code me Python calculator banao` | Propose a new project folder, generate and check the file locally. |
| `Show controls`, `Highlight Reload`, `Click Reload` | Inspect or act on controls in the front window of another app. |
| `Type Hello`, `Scroll down`, `Read selection`, `Explain selection` | Work with text or supported controls in the active app. |

For commands that use Accessibility in another app, enable **Saryu AI** in **System Settings → Privacy & Security → Accessibility** on macOS. On Windows, Orbit handles one in-app action at a time; try `Show controls in Calculator`, then `In Calculator click Seven`. Some games, custom canvases and protected fields expose no usable controls, so name a specific control or take that step manually. See [Projects and in-app tasks](#projects-and-in-app-tasks) for project details.

## Projects and in-app tasks

### Start a coding project

Orbit can build a small single-file project when you ask it inside an editor such as VS Code. Use `VS Code me Python calculator banao`, `In VS Code write a small HTML guessing game`, or speak after saying `VS Code me code likho`. Orbit asks what to build when the request is vague.

Check the proposed filename and choose **New folder** (or say “Yes” or “Haan”) for a new project under `~/Saryu Projects/` on macOS or `Documents → Saryu Projects` on Windows. Choose **Choose folder…** to pick another folder. Orbit generates the file locally, checks it, repairs up to two errors, opens the editor and reports the result. Existing names receive a numeric suffix.

Use Python, plain JavaScript or standalone HTML for these single-file projects. Python is the default and runs in the isolated MicroPython checker with a five-second limit; programs that need input or desktop packages need a manual test. The JavaScript checker parses syntax. HTML checks cover basic markup and inline script syntax. Test browser interactions and verify the behaviour yourself. A passing check can still miss logic errors. If a check still fails, the file is saved with a warning. Stop cancels work in progress and leaves any saved files in place.

### Give another app a task

- `In Notes create a new note` asks Orbit to find the relevant control. Review the card and choose **Confirm** or say “Confirm”. Orbit checks the target again before taking the action.
- On macOS, use **then** to chain up to five steps. Try `In Notes click New Note then type Revision for Friday`. Orbit waits for each action to succeed and checks the app again before advancing. Confirm the next control when asked.
- On macOS, `Spotify me [song name] search karo` searches Spotify after confirmation. For `Spotify me play [song name]`, Orbit asks before playing a uniquely matched result. If several versions match, choose the one you want in Spotify.
- `TextEdit mein poem likho` creates a text draft using the project folder flow. For another writing app, review the proposed destination. If there is no editable field, focus a supported text field before confirming the insertion.
- `Safari me gravity search karo` opens Safari and asks before sending the search. `In Calculator click 7` targets the named control directly.

For controls inside another app on macOS, enable **Saryu AI** in **System Settings → Privacy & Security → Accessibility**. A locally re-signed update may require you to enable the app again. Retry the command after granting permission. The permission belongs to Saryu AI. There is no separate Freefall app to authorise.

With another app in front, say `Show controls` to list its available buttons. Name a numbered or specific control to preview it, then confirm to press it or stop to cancel. Orbit offers the control list when a click command has no unique match, and checks that the original app, window and control are still current before pressing.

The integration uses Freefall’s native Mac libraries. The model sees a list of control roles and names from the active app. Screen video, microphone streaming to an outside service and cloud providers are disabled. Some games, custom canvases and protected fields expose no usable controls. If Orbit asks for a different target, try `Show controls`, name a specific button or take that step manually.

## Write and run Python

1. Choose **Code → Open editor** and select **Python**.
2. Enter a program. For example, try this one.

   ```python
   marks = int(input())
   total = int(input())
   print(marks / total * 100)
   ```

3. In **Input**, enter `18` on the first line and `20` on the second.
4. Choose **Run**. The output should be `90.0`. Choose **Stop** to interrupt a run.
5. Choose **Save** to keep a separate `.py` file. **Ask Saryu** puts your code and a short error excerpt, when available, in a draft for you to review and send.

![A Python example calculating a percentage in the Saryu editor](python.png)

The runner uses MicroPython and starts fresh on each run. It supports small exercises with loops, functions, lists and arithmetic. Each run has five seconds, a 4 MiB interpreter heap and up to 48 KiB of combined output and errors. Desktop packages, pip installs and local file access are outside this editor's scope.

## Make and preview a game

To see a working example, choose **Code → Try Star Catch**. Click the star as many times as you can in 20 seconds.

![Star Catch showing the score, timer, restart button and first star](star-catch.png)

For your own game, send a prompt such as “Make a single HTML game where I click a balloon to score points. Add a restart button. Use only inline CSS and JavaScript.”

- Choose **Preview** under the finished HTML block to play in a separate window. **Restart** reloads the game. **Stop** unloads it.
- Choose **Edit** to make changes, then **Preview** again. You can also paste a complete document into **Code → Open editor → HTML game / page**.
- Choose **Save** to export an HTML file. Edits opened from a chat response are temporary until you save a copy.
- Use a single document under 800,000 UTF-8 bytes. External libraries, network requests, file pickers and device access are restricted. Keep CSS, scripts and assets inside the file. Exported files opened outside Saryu use the other application's permissions.

If the preview is blank, check that the response finished and includes the script, HTML elements and closing tags. Ask Saryu for a smaller complete example or use the editor to fix it.

## Personalise and manage chats

Open the gear to choose **Day**, **Night** or **Follow Mac**, select a plain or river background, set a learning level, or add a name for the greeting.

Use **Chat history** to search your conversations. Reopening one does not automatically generate an answer. Use **Try again** on the latest reply if it was interrupted.

Deleting history leaves your editor drafts and settings in place. For a full reset, first export any programs you need. Quit Saryu, use **Finder → Go → Go to Folder** to open `~/Library/Application Support/Saryu AI/`, then move `chats.json` to a private backup location. Start Saryu again. To restore your saved state, quit and put the backup back in the same folder.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| Return | Send a message |
| Shift + Return | Insert a line break |
| Escape | Stop a reply when no dialog is open |
| ⌘⇧O | Open Orbit |
| ⌘N | New chat |
| ⌘⇧H | Toggle chat history |
| ⌘Return | Run Python or preview HTML in the editor |
| ⌘R | Restart the focused game preview |
| ⌘Q | Quit Saryu |
