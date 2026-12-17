# Using Saryu AI

[Home](../README.md) · [Build and development](development.md)

## Study

Choose **Study** to ask a question. The suggested prompts fill the message box so you can change the topic before sending. Type in the language you want to use.

- **Explain a topic** starts an explanation. Include your class or choose a learning level in Settings.
- **Solve maths** gives you a place to enter your problem. Ask for the working if you want to check each step.
- **Get a hint** asks for one clue. You can ask for another without starting a new chat.
- **Quiz me** starts a question at a time. Type your answer and send it for feedback. Click **End quiz** to go back to a regular conversation.

Try “Quiz me on the water cycle” and then “Give me a hint.” The model may still get an answer wrong or reveal more than you wanted. Compare the result with your textbook.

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
| ⌘N | New chat |
| ⌘⇧H | Toggle chat history |
| ⌘Return | Run Python or preview HTML in the editor |
| ⌘R | Restart the focused game preview |
| ⌘Q | Quit Saryu |
