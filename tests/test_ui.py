"""Exercise the offline UI with a simulated Swift bridge and deterministic replies.

The MicroPython worker and the HTML games run for real. Native WebKit window
permissions and model quality need separate checks in the built Mac app.
"""

import os
import unittest
from pathlib import Path

from playwright.sync_api import expect, sync_playwright


HOME = Path(__file__).resolve().parents[1] / "Resources" / "web" / "index.html"
CHROME = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
BRIDGE = """
window.sent = []
window.webkit = {messageHandlers: {saryu: {
    postMessage(message) { window.sent.push(structuredClone(message)) }
}}}
"""


class SaryuUI(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        driver = sync_playwright().start()
        cls.addClassCleanup(driver.stop)
        binary = os.getenv("SARYU_CHROME") or (str(CHROME) if CHROME.is_file() else None)
        cls.browser = driver.chromium.launch(headless=True, executable_path=binary)
        cls.addClassCleanup(cls.browser.close)

    def setUp(self):
        self.page = self.browser.new_page(offline=True, reduced_motion="reduce")
        self.addCleanup(self.page.close)
        self.page.set_default_timeout(5000)
        self.errors = []
        self.page.on("pageerror", lambda err: self.errors.append(str(err)))
        self.page.add_init_script(BRIDGE)
        self.page.goto(HOME.as_uri())
        self.page.evaluate("receive('ready')")

    def tearDown(self):
        self.assertEqual(self.errors, [])

    def events(self, action="ask"):
        return self.page.evaluate("action => sent.filter(e => e.action === action)", action)

    def answer(self, text, status=0):
        self.page.evaluate(
            "([text, status]) => { receive('token', text); receive('end', status) }",
            [text, status],
        )

    def ask(self, prompt, mode):
        before = len(self.events())
        self.page.fill("#question", prompt)
        self.page.press("#question", "Enter")
        requests = self.events()
        self.assertEqual(len(requests), before + 1)
        self.assertEqual(requests[-1]["mode"], mode)
        self.assertEqual(requests[-1]["messages"][-1]["text"], prompt)
        return requests[-1]

    def test_voice_requires_review_and_reads_only_after_send(self):
        page = self.page
        self.assertEqual(self.events("listen"), [])
        page.click("#mic")
        turn = self.events("listen")[-1]["id"]
        def transcript(kind, words):
            page.evaluate("v => receive('voice', v)", {"state": kind, "text": words, "id": turn})
        transcript("listening", "Listening…")
        transcript("partial", "Explain")
        page.press("#question", "Enter")
        expect(page.locator("#send")).to_be_disabled()
        transcript("final", "Explain gravity")
        expect(page.locator("#question")).to_have_value("Explain gravity")
        self.assertEqual(self.events(), [])
        page.click("#send")
        self.assertEqual(self.events()[0]["messages"][-1]["text"], "Explain gravity")
        self.answer("Gravity pulls objects together.")
        self.assertEqual(self.events("speak")[-1]["text"], "Gravity pulls objects together.")
        page.click(".readAnswer")
        self.assertEqual(len(self.events("cancelVoice")), 1)
        self.ask("Explain in more detail", "Study")
        self.answer("More information")
        self.assertEqual(len(self.events("speak")), 1)
        page.locator(".readAnswer").last.click()
        self.assertEqual(len(self.events("speak")), 2)

    def test_voice_auto_send_opt_in_only_for_fresh_drafts(self):
        page = self.page
        page.evaluate("receive('state',{voiceSend:'auto',voiceReplies:'off'})")
        page.click("#mic")
        page.evaluate("receive('voice',{id:1,state:'partial',text:'Hello'})")
        self.assertEqual(self.events(), [])
        for _ in range(2):
            page.evaluate("receive('voice',{id:1,state:'final',text:'Hello there'})")
        self.assertEqual(len(self.events()), 1)
        self.assertEqual(self.events()[0]["messages"][-1]["text"], "Hello there")
        self.answer("Hi")
        page.fill("#question", "Keep my draft")
        page.click("#mic")
        page.evaluate("receive('voice',{id:2,state:'final',text:'and these words'})")
        expect(page.locator("#question")).to_have_value("Keep my draft and these words")
        self.assertEqual(len(self.events()), 1)

    def test_cancelled_voice_and_permission_error(self):
        page = self.page
        page.fill("#question", "Keep my words")
        page.click("#mic")
        page.evaluate("receive('voice',{id:1,state:'partial',text:'new words'})")
        page.click("#cancelVoice")
        page.evaluate("receive('voice',{id:1,state:'final',text:'stale words'})")
        expect(page.locator("#question")).to_have_value("Keep my words")
        page.click("#mic")
        page.evaluate("receive('voice',{id:2,state:'error',text:'Microphone unavailable'})")
        expect(page.locator("#toast")).to_have_text("Microphone unavailable")
        expect(page.locator("#question")).to_be_editable()
        expect(page.locator("#question")).to_have_value("Keep my words")
        self.assertEqual(self.events(), [])

    def test_small_orbit_keeps_chat_and_dictation_available(self):
        page = self.page
        page.set_viewport_size({"width": 570, "height": 520})
        page.fill("#question", "Keep my draft")
        page.click("#orbit")
        expect(page.locator("#orbit-view")).to_be_visible()
        expect(page.locator("#orbit-strands .strands-container")).to_be_attached()
        expect(page.locator("#composer")).to_be_visible()
        expect(page.locator("#toolbar")).to_be_visible()
        expect(page.locator("#orbit")).to_have_attribute("aria-expanded", "true")
        widget = page.locator("#orbit-view").bounding_box()
        composer = page.locator("#composer").bounding_box()
        self.assertLessEqual(widget["width"], 110)
        self.assertGreater(widget["y"], 360)
        self.assertGreater(widget["y"], composer["y"] + composer["height"])
        page.fill("#question", "Keep my draft")
        self.assertEqual(self.events("orbit"), [])
        self.assertEqual(self.events("listen"), [])
        self.assertEqual(self.events("orbitView")[-1]["visible"], True)
        turn = self.events("orbitMeterStart")[-1]["id"]
        page.click("#mic")
        self.assertEqual(len(self.events("orbitMeterStop")), 1)
        expect(page.locator("#orbit-view")).to_be_visible()
        listen = self.events("listen")[-1]["id"]
        page.evaluate("id => receive('voice', {id, state:'final', text:'from my voice'})", listen)
        expect(page.locator("#question")).to_have_value("Keep my draft from my voice")
        next_turn = self.events("orbitMeterStart")[-1]["id"]
        self.assertNotEqual(turn, next_turn)
        page.evaluate("() => { window.levels = []; window.setOrbitStrandsLevel = value => levels.push(value) }")
        page.evaluate("id => receive('orbitLevel', {id, level: 1})", turn)
        page.evaluate("id => receive('orbitLevel', {id, level: 0.86})", next_turn)
        self.assertEqual(page.evaluate("levels"), [0.86])
        page.keyboard.press("Escape")
        self.assertEqual(len(self.events("orbitMeterStop")), 2)
        page.evaluate("id => receive('orbitLevel', {id, level: 1})", next_turn)
        self.assertEqual(page.evaluate("levels"), [0.86, 0])
        self.assertEqual(self.events("orbitView")[-1]["visible"], False)
        expect(page.locator("#orbit-view")).to_be_hidden()
        expect(page.locator("#orbit-strands .strands-container")).not_to_be_attached()
        expect(page.locator("#question")).to_have_value("Keep my draft from my voice")
        expect(page.locator("#question")).to_be_focused()
        expect(page.locator("#orbit")).to_have_attribute("aria-expanded", "false")
        page.evaluate("receive('openOrbit')")
        expect(page.locator("#orbit-view")).to_be_visible()
        page.click("#orbit-back")
        expect(page.locator("#orbit-view")).to_be_hidden()
        self.assertEqual(self.events("orbitStop"), [])

    def test_orbit_globe_is_a_voice_control(self):
        page = self.page
        page.set_viewport_size({"width": 570, "height": 520})
        page.click("#orbit")
        expect(page.locator("#orbit-view")).to_be_visible()
        globe = page.locator("#orbit-globe")
        expect(globe).to_be_visible()
        expect(page.locator("#orbit-view")).to_have_attribute("data-orbit-state", "idle")
        expect(page.locator("#orbit-globe-hint")).to_have_text("Speak")
        self.assertLessEqual(globe.bounding_box()["width"], 110)
        meter_stops = len(self.events("orbitMeterStop"))
        globe.click()
        self.assertEqual(len(self.events("orbitMeterStop")), meter_stops + 1)
        self.assertEqual(len(self.events("orbitListen")), 1)
        expect(globe).to_have_attribute("aria-pressed", "true")
        expect(page.locator("#orbit-view")).to_have_attribute("data-orbit-state", "listening")
        expect(page.locator("#orbit-globe-hint")).to_have_text("Listening")
        expect(page.locator("#orbit-command")).to_be_visible()
        globe.click()
        self.assertEqual(len(self.events("cancelVoice")), 1)
        expect(globe).to_have_attribute("aria-pressed", "false")
        expect(page.locator("#orbit-view")).to_have_attribute("data-orbit-state", "idle")
        expect(page.locator("#orbit-command")).to_be_hidden()
        self.assertEqual(self.events("orbitStop"), [])
        # Keyboard users get the same control from the globe button.
        page.focus("#orbit-globe")
        page.keyboard.press("Enter")
        self.assertEqual(len(self.events("orbitListen")), 2)
        listen = self.events("orbitListen")[-1]
        page.evaluate(
            "v => receive('orbitVoice', v)",
            {"id": listen["id"], "state": "final", "text": "Open Calculator"},
        )
        self.assertEqual(self.events("orbitRun")[-1]["text"], "Open Calculator")
        expect(page.locator("#orbit-view")).to_have_attribute("data-orbit-state", "working")
        page.evaluate("receive('orbitStatus', 'Asked macOS to open Calculator.')")
        expect(page.locator("#orbit-command-status")).to_have_text("Asked macOS to open Calculator.")
        expect(page.locator("#orbit-view")).to_have_attribute("data-orbit-state", "idle")
        page.click("#orbit-back")
        expect(page.locator("#orbit-view")).to_be_hidden()

    def test_orbit_voice_instructions_run_confirm_and_cancel(self):
        page = self.page
        page.set_viewport_size({"width": 570, "height": 520})
        page.click("#orbit")
        expect(page.locator("#orbit-view")).to_be_visible()
        expect(page.locator("#orbit-voice")).to_be_visible()
        expect(page.locator("#orbit-command")).to_be_hidden()
        meter_stops = len(self.events("orbitMeterStop"))
        page.click("#orbit-voice")
        self.assertEqual(len(self.events("orbitMeterStop")), meter_stops + 1)
        listen = self.events("orbitListen")[-1]
        self.assertEqual(listen["language"], "en-IN")
        expect(page.locator("#orbit-voice")).to_have_attribute("aria-pressed", "true")
        expect(page.locator("#orbit-command")).to_be_visible()
        page.evaluate("v => receive('orbitVoice', v)", {"id": listen["id"], "state": "partial", "text": "open calculator"})
        expect(page.locator("#orbit-command-status")).to_contain_text("open calculator")
        page.evaluate("v => receive('orbitVoice', v)", {"id": listen["id"], "state": "final", "text": "open calculator"})
        self.assertEqual(self.events("orbitRun")[-1], {"action": "orbitRun", "text": "open calculator"})
        expect(page.locator("#orbit-voice")).to_have_attribute("aria-pressed", "false")
        expect(page.locator("#orbit-command-status")).to_contain_text("open calculator")
        # Late events from the finished turn are ignored.
        page.evaluate("v => receive('orbitVoice', v)", {"id": listen["id"], "state": "error", "text": "late error"})
        self.assertEqual(len(self.events("orbitRun")), 1)
        page.evaluate("receive('orbitStatus', 'Opening Calculator…')")
        expect(page.locator("#orbit-command-status")).to_have_text("Opening Calculator…")
        page.evaluate("receive('orbitProposal', {kind:'search', label:'Search for “fractions”?'})")
        expect(page.locator("#orbit-confirm")).to_have_text("Search")
        expect(page.locator("#orbit-choose-folder")).to_be_hidden()
        page.click("#orbit-confirm")
        self.assertEqual(self.events("orbitConfirm")[-1], {"action": "orbitConfirm", "existing": False})
        page.evaluate("receive('orbitProposal', {kind:'project', label:'Create main.py?'})")
        expect(page.locator("#orbit-confirm")).to_have_text("New folder")
        expect(page.locator("#orbit-choose-folder")).to_be_visible()
        page.click("#orbit-choose-folder")
        self.assertEqual(self.events("orbitConfirm")[-1], {"action": "orbitConfirm", "existing": True})
        page.evaluate("receive('orbitProposal', {kind:'confirm', label:'Click “Seven”?'})")
        expect(page.locator("#orbit-command-cancel")).to_be_visible()
        page.click("#orbit-command-cancel")
        self.assertEqual(len(self.events("orbitStop")), 1)
        expect(page.locator("#orbit-command-actions")).to_be_hidden()
        page.evaluate("receive('orbitProposal', null)")
        # A speech error keeps Orbit open and resumes sound-reactive motion.
        page.click("#orbit-voice")
        listen = self.events("orbitListen")[-1]
        page.evaluate("v => receive('orbitVoice', v)", {"id": listen["id"], "state": "error", "text": "No speech recognised."})
        expect(page.locator("#orbit-command-status")).to_have_text("No speech recognised.")
        expect(page.locator("#orbit-voice")).to_have_attribute("aria-pressed", "false")
        self.assertEqual(len(self.events("orbitRun")), 1)
        # Closing Orbit cancels an in-flight voice command and clears the console.
        page.click("#orbit-voice")
        cancels = len(self.events("cancelVoice"))
        page.click("#orbit-back")
        expect(page.locator("#orbit-view")).to_be_hidden()
        self.assertEqual(len(self.events("cancelVoice")), cancels + 1)
        self.assertEqual(len(self.events("orbitStop")), 2)
        page.evaluate("receive('openOrbit')")
        expect(page.locator("#orbit-command")).to_be_hidden()
        expect(page.locator("#orbit-voice")).to_have_attribute("aria-pressed", "false")

    def test_orbit_voice_meter_mutual_exclusion_and_host_close(self):
        page = self.page
        page.click("#orbit")
        first = self.events("orbitMeterStart")[-1]["id"]
        page.click("#orbit-voice")
        listen = self.events("orbitListen")[-1]["id"]
        page.evaluate("v => receive('orbitVoice', v)", {"id": listen, "state": "final", "text": "open calculator"})
        second = self.events("orbitMeterStart")[-1]["id"]
        self.assertNotEqual(first, second)
        expect(page.locator("#orbit-command-status")).to_contain_text("open calculator")
        # A host-driven workspace action closes Orbit without echoing Stop back.
        page.click("#orbit-voice")
        cancels = len(self.events("cancelVoice"))
        page.evaluate("receive('orbitAction', {mode:'Code', draft:''})")
        expect(page.locator("#orbit-view")).to_be_hidden()
        self.assertEqual(len(self.events("cancelVoice")), cancels + 1)
        self.assertEqual(self.events("orbitStop"), [])
        expect(page.locator("#codeTab")).to_have_attribute("aria-pressed", "true")
        # Starting composer dictation cancels Orbit listening and keeps the meter off.
        page.click("#orbit")
        page.click("#orbit-voice")
        starts = len(self.events("orbitMeterStart"))
        cancels = len(self.events("cancelVoice"))
        stops = len(self.events("orbitStop"))
        page.click("#mic")
        self.assertEqual(len(self.events("cancelVoice")), cancels)
        self.assertEqual(len(self.events("orbitStop")), stops + 1)
        self.assertEqual(len(self.events("orbitMeterStart")), starts)
        expect(page.locator("#orbit-command")).to_be_hidden()
        expect(page.locator("#orbit-voice")).to_have_attribute("aria-pressed", "false")
        expect(page.locator("#voiceStatus")).to_be_visible()
        # Finishing dictation resumes the globe meter with a fresh turn.
        listen = self.events("listen")[-1]["id"]
        page.evaluate("id => receive('voice', {id, state:'final', text:'Hello'})", listen)
        expect(page.locator("#question")).to_have_value("Hello")
        expect(page.locator("#orbit-view")).to_be_visible()
        self.assertEqual(len(self.events("orbitMeterStart")), starts + 1)
        self.assertNotEqual(self.events("orbitMeterStart")[-1]["id"], second)

    def test_orbit_bridge_and_small_window(self):
        page = self.page
        page.set_viewport_size({"width": 570, "height": 520})
        page.evaluate("receive('state',{voiceLanguage:'hi-IN',voiceReplies:'off'})")
        page.evaluate("receive('orbitAction',{mode:'Code',draft:''})")
        expect(page.locator("#codeTab")).to_have_attribute("aria-pressed", "true")
        page.evaluate("receive('orbitAction',{mode:'Study',draft:'Explain this text'})")
        expect(page.locator("#question")).to_have_value("Explain this text")
        self.assertEqual(self.events(), [])
        page.click("#send")
        self.answer("Okay.")
        self.assertTrue(page.evaluate("document.querySelector('#send').getBoundingClientRect().right <= innerWidth"))
        page.click("#mic")
        self.assertEqual(self.events("listen")[-1]["language"], "hi-IN")
        page.evaluate("receive('voice',{id:1,state:'final',text:'One more example'})")
        page.click("#send")
        self.answer("An example.")
        self.assertEqual(self.events("speak"), [])

    def test_orbit_settings_history_and_draft_protection(self):
        page = self.page
        page.fill("#question", "Keep my question")
        page.evaluate("receive('orbitAction',{mode:'Study', draft:'A different question'})")
        expect(page.locator("#question")).to_have_value("Keep my question")
        page.evaluate("receive('orbitAction',{mode:'History'})")
        expect(page.locator("aside")).to_be_visible()
        page.evaluate("receive('orbitAction',{mode:'Settings'})")
        expect(page.locator("#prefs")).to_be_visible()
        self.assertEqual(self.events(), [])

    def test_orbit_real_isolated_python_diagnostics(self):
        for source, expected in [
            ("print(2+3", "error"), ("print(2+3)", "passed"),
            ("print(1/0)", "error"), ("input('Age')", "input"),
            ("print(unknown_name)", "error"),
        ]:
            result = self.page.evaluate("s => checkOrbitPython(s)", source)
            self.assertEqual(result["state"], expected, result)
        self.assertEqual(self.events(), [])

    def test_startup_and_drafts_never_submit(self):
        page = self.page
        page.clock.install()
        page.reload()
        self.assertEqual(self.events("start"), [{"action": "start"}])
        page.evaluate("receive('state', {chats: []})")
        page.fill("#question", "Typed while loading")
        page.press("#question", "Enter")
        page.evaluate("receive('ready')")
        page.clock.fast_forward(10000)
        expect(page.locator("#question")).to_have_value("Typed while loading")
        page.fill("#question", "")
        page.evaluate("receive('token', 'Late reply'); receive('end', 0)")
        page.press("#question", "Enter")
        page.fill("#question", "   ")
        page.press("#question", "Enter")
        expect(page.locator("#send")).to_be_disabled()
        page.locator("#examples").get_by_text("Quiz me", exact=True).click()
        quiz = page.input_value("#question")
        self.assertTrue(quiz.startswith("Quiz me"))
        page.evaluate("document.getElementById('send').click()")
        page.click("#codeTab")
        expect(page.locator("#question")).to_have_value("")
        page.fill("#question", "An unsent program")
        page.click("#studyTab")
        expect(page.locator("#question")).to_have_value(quiz)
        page.press("#question", "Shift+Enter")
        page.click("#codeTab")
        expect(page.locator("#question")).to_have_value("An unsent program")
        self.assertEqual(self.events(), [])
        expect(page.locator("#messages")).to_be_empty()

    def test_interrupted_chat_only_resumes_on_retry(self):
        page = self.page
        prompt = "What's an isotope?"
        chat = {
            "mode": "Study",
            "messages": [
                {"role": "user", "text": prompt},
                {"role": "assistant", "mode": "Study", "text": ""},
            ],
        }
        page.evaluate("chat => receive('state', {chats: [chat]})", chat)
        page.click("#toggle")
        page.locator(".chat button").first.click()
        expect(page.locator(".note")).to_contain_text("interrupted")
        self.assertEqual(self.events(), [])
        page.click(".retry")
        self.assertEqual(len(self.events()), 1)
        self.assertEqual(self.events()[0]["messages"][-1]["text"], prompt)

    def test_study_quiz_hint_and_return_to_study(self):
        page = self.page
        self.ask("Explain the solar system.", "Study")
        self.answer("The planets orbit the Sun.")
        page.click("#quiz")
        self.assertEqual(len(self.events()), 1)
        page.click("#send")
        self.assertEqual(self.events()[-1]["mode"], "Quiz")
        self.answer("Which planet is the largest?")
        page.click("#hint")
        self.assertEqual(len(self.events()), 2)
        page.click("#send")
        self.assertEqual(self.events()[-1]["mode"], "Hints")
        self.answer("It has a Great Red Spot.")
        request = self.ask("Jupiter", "Quiz")
        self.assertEqual(request["messages"][-1]["previousMode"], "Quiz")
        self.answer("Correct. Which planet is smallest?")
        page.click("#quizEnd")
        self.ask("Solve x + 5 = 7.", "Study")
        self.answer("Subtract five. $x=2$")
        expect(page.locator(".katex")).to_have_count(1)

    def test_stop_retry_and_delete_history(self):
        page = self.page
        first = self.ask("What is gravity?", "Study")
        page.press("#question", "Enter")
        page.keyboard.press("Escape")
        self.assertEqual(len(self.events()), 1)
        self.assertEqual(len(self.events("stop")), 1)
        self.answer("Gravity", status=1)
        page.click(".retry")
        self.assertEqual(self.events(), [first, first])
        self.answer("Gravity pulls objects together.")
        page.click("#new")
        page.click("#toggle")
        page.fill("#filter", "gravity")
        page.locator(".chat button").first.click()
        expect(page.locator(".assistant")).to_have_count(1)
        expect(page.locator(".assistant")).to_contain_text("Gravity pulls")
        page.click("#settings")
        page.select_option("#level", "High school")
        self.assertEqual(self.events("save")[-1]["data"]["level"], "High school")
        page.click("#clear")
        page.click("#remove")
        self.assertEqual(self.events("save")[-1]["data"]["chats"], [])
        self.assertEqual(len(self.events()), 2)

    def test_python_input_stop_and_generated_code(self):
        page = self.page
        page.click("#codeTab")
        page.click("#openEditor")
        page.fill("#source", "print(int(input()) + int(input()))")
        page.fill("#input", "8\n13")
        page.click("#doRun")
        expect(page.locator("#result")).to_have_text("21")
        page.fill("#source", "while True:\n    pass")
        page.click("#doRun")
        page.click("#doRun")
        expect(page.locator("#result")).to_have_text("Stopped.")
        page.click("#lab .close")
        self.assertEqual(self.events(), [])
        self.ask("Write Python to print 6 times 7.", "Code")
        self.answer("```python\nprint(6 * 7)\n```")
        page.click(".launch")
        expect(page.locator("#result")).to_have_text("42")
        page.click("#lab .close")
        page.click("#openEditor")
        expect(page.locator("#source")).to_have_value("while True:\n    pass")

    def preview(self):
        """Open trusted test fixtures in an isolated frame without the chat bridge."""
        game = self.browser.new_page(offline=True, reduced_motion="reduce")
        self.addCleanup(game.close)
        game.set_default_timeout(5000)
        game.on("pageerror", lambda err: self.errors.append(str(err)))
        game.goto('data:text/html,<iframe width="440" height="250" sandbox="allow-scripts"></iframe>')
        game.locator("iframe").evaluate(
            "(frame, html) => frame.srcdoc = html", self.events("preview")[-1]["html"]
        )
        return game.frame_locator("iframe")

    def test_starter_game_and_editor_preview(self):
        page = self.page
        page.click("#codeTab")
        page.get_by_text("Try Star Catch", exact=True).click()
        game = self.preview()
        game.locator("#star").click()
        expect(game.locator("#points")).to_have_text("1")
        game.locator("#reset").click()
        expect(game.locator("#points")).to_have_text("0")
        page.click("#openEditor")
        page.select_option("#language", "html")
        page.fill("#source", "<h1>My game</h1>")
        page.click("#doRun")
        self.assertEqual(self.events("preview")[-1]["html"], "<h1>My game</h1>")
        self.assertEqual(self.events(), [])

    def test_game_reply_waits_for_preview_and_combines_code_blocks(self):
        page = self.page
        page.click("#codeTab")
        self.ask("Build a clicker game.", "Game")
        self.answer(
            '```html\n<button id="points">0</button>\n```\n'
            "```css\nbutton { color: blue }\n```\n"
            "```js\nconst b = document.querySelector('button');\n"
            "b.onclick = () => b.textContent = Number(b.textContent) + 1;\n```"
        )
        self.assertEqual(self.events("preview"), [])
        page.click(".launch")
        button = self.preview().get_by_role("button")
        expect(button).to_have_css("color", "rgb(0, 0, 255)")
        button.click()
        expect(button).to_have_text("1")
        self.ask("Move the button each time.", "Game")


if __name__ == "__main__":
    unittest.main(verbosity=2)
