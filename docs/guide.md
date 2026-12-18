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

Press **⌘⇧O** in Saryu and try `Calculator kholo`. Press Return to run a typed command. To speak, choose English or Hindi in the panel, tap the mic, wait for **Listening** and say “Open Calculator”. Orbit recognises English, Hindi and common Hinglish phrases. Speech recognition quality depends on the installed language.

**Keep listening** lets you give another command after the current one. Turn it on and tap the mic once. Watch for **Listening** before speaking again. Press **Stop**, say “Stop” or “Ruk jao”, or close the panel to end the session. Each command times out after 22 seconds. Speech errors stop the session.

The blue arrow moves with the pointer. Orbit clicks the matching Dock icon when accessible and visible. Otherwise it clicks the app’s icon in the Orbit panel. Move your mouse away during the approach or press **Stop** to cancel. If macOS limits pointer movement, check **System Settings → Privacy & Security → Accessibility**.

Orbit looks in the system and user Applications folders, their subfolders, and running apps. Say the full app name if multiple names match. Use **Choose app…** to add and open a Mac app stored elsewhere. Orbit stores its path locally for future commands.

| Command | What happens |
| --- | --- |
| `Study`, `Code`, `Open editor` | Return to a workspace in Saryu. |
| `Open Safari`, `Spotify kholo`, `कैलकुलेटर खोलो` | Move to the icon and launch or switch to that app. |
| `Open Safari and open YouTube` | Launch Safari and open YouTube in it. |
| `Open Safari and search for eclipses` | Preview the search and choose Confirm to send it to Google in Safari. |
| `YouTube pe fractions search karo` | Review the query before searching YouTube. Websites and searches use the internet. |
| `Open settings`, `Open history` | Open Saryu’s settings or chat history. |
| `Ask Saryu why the sky is blue` | Put a question into an empty Study draft. Review it before sending. |
| `Show controls` | List named controls in the front window of another app. |
| `Highlight Reload` | Outline a uniquely matching control in blue. Use the name the app reports. |
| `Click Reload`, `Reload pe click karo` | Propose pressing that control. Review the target before confirming. |
| `Type Hello` | Propose inserting text in the focused field. This can replace a selection. |
| `Scroll down`, `Scroll up`, `Neeche scroll karo` | Move a supported vertical scroll bar. |
| `Read selection` | Read selected text aloud. |
| `Explain selection` | Copy up to 3,600 selected characters into an empty Study draft for review. Choose Send to ask Saryu. |

To try a selection, open Orbit, switch to TextEdit and select a sentence. In the floating panel, enter `Explain selection`. For access to other apps, enable Saryu AI in **System Settings → Privacy & Security → Accessibility** and retry the command. You can use chat, dictation and workspace commands without this permission.

Orbit recognises common commands directly. For other tasks it can ask Saryu’s local model to pick actions from the front app’s accessible controls. It does not take screenshots. Avoid selecting private information. For named controls, typing and online searches, choose **Confirm** or say “Confirm” within 18 seconds. Choose **Stop** to cancel. The target must still be available when you confirm.

On Windows, press **Ctrl+Shift+O**. Try `Show controls in Calculator`, followed by `In Calculator click Seven` using the exact label Orbit reports. The Windows build currently handles one in-app action at a time.

## Projects and in-app tasks

### Start a coding project

1. Open **Orbit** and say or type `VS Code me Python calculator banao` or `In VS Code write a small HTML guessing game`. If you only say `VS Code me ye code likho`, Orbit asks what to build. Describe it or paste a small code sample.
2. Check the proposed filename. Say **Yes** or **Haan** or click **New folder** for a new project under `~/Saryu Projects/`. **Choose folder…** lets you select another folder. **Stop** cancels the question.
3. Orbit generates and checks the file locally. If the checker reports an error, Orbit asks the model to repair it up to twice and checks again. It then saves the result, opens the editor and reports the check status. Use **Show file** to find it. Existing names receive a numeric suffix.

Use Python, plain JavaScript or standalone HTML for these single-file projects. Python is the default. Python uses the isolated MicroPython runner with a five-second limit. Programs that need input or desktop packages need a manual test. The JavaScript checker parses syntax. HTML checks cover basic markup and inline script syntax. Test browser interactions and verify the behaviour yourself. A passing check can still miss logic errors. If a check still fails, the file is saved with a warning. Stop cancels work in progress and leaves any saved files in place.

### Give another app a task

- `In Notes create a new note` asks Orbit to find the relevant control. Review it and click **Confirm** or say “Confirm”. Orbit checks the target again before taking the action.
- On macOS, use **then** to chain up to five steps. Try `In Notes click New Note then type Revision for Friday`. Orbit waits for each action to succeed and checks the app again before advancing. Confirm the next control when asked.
- On macOS, `Spotify me [song name] search karo` searches Spotify after confirmation. For `Spotify me play [song name]`, Orbit asks before playing a uniquely matched result. If several versions match, choose the one you want in Spotify.
- `TextEdit mein poem likho` creates a text draft using the same folder choice. For another writing app, review the proposed destination. If there is no editable field, focus a supported text field and choose **Insert draft**.
- `Safari me gravity search karo` opens Safari and asks before sending the search. `In Calculator click 7` targets the named control directly.

For controls inside another app, enable **Saryu AI** in **System Settings → Privacy & Security → Accessibility**. A locally re-signed update may require you to enable the app again. Retry the command after granting permission. The permission belongs to Saryu AI. There is no separate Freefall app to authorise.

With an app in front, choose **Show controls** in Orbit (or type the command) to browse its available buttons. Choose a numbered control to highlight it, then **Confirm** to press it or **Stop** to cancel. Orbit offers this picker when a click command has no unique match, and checks that the original app, window and control are still current before pressing.

The integration uses Freefall’s native Mac libraries. The model sees a list of control roles and names from the active app. Screen video, microphone streaming to an outside service and cloud providers are disabled. Some games, custom canvases and protected fields expose no usable controls. If Orbit asks for a different target, try **Show controls**, name a specific button or take that step manually.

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
