import Cocoa
import UniformTypeIdentifiers
import WebKit

let worker = DispatchQueue(label: "Saryu.inference", qos: .userInitiated)
var fragment = Data()
// Accessed only by the serial inference queue.
var quizTurn = false
var hintTurn = false
var reachedBoundary = false
var emitted = 0
func stream(_ bytes: UnsafePointer<CChar>?, _ n: Int32) {
  guard !reachedBoundary, let bytes, n > 0 else { return }
  fragment.append(UnsafeRawPointer(bytes).assumingMemoryBound(to: UInt8.self), count: Int(n))
  if let token = String(data: fragment, encoding: .utf8) {
    fragment.removeAll(keepingCapacity: true)
    var visible = token
    if quizTurn, let end = token.firstIndex(where: { "?？؟".contains($0) }) {
      visible = String(token[...end])
      reachedBoundary = true
    } else if hintTurn && emitted > 38, let end = token.firstIndex(where: { ".!?।\n".contains($0) })
    {
      visible = String(token[...end])
      reachedBoundary = true
    }
    if reachedBoundary { stop_reply() }
    emitted += visible.count
    let output = visible
    DispatchQueue.main.async { controller.send("token", output) }
  } else if fragment.count > 32 {
    fragment.removeAll()
  }
}
func generate(_ messages: [[String: String]], _ style: String, _ level: String) -> Int32 {
  var system = String(cString: system_prompt())
  switch level {
  case "Primary school":
    system += " Use simple everyday words and concrete examples for ages 8 to 11."
  case "Middle school": system += " Explain for a student aged 12 to 14."
  case "High school": system += " Explain at high school level, with precise terms."
  default: break
  }
  switch style {
  case "Hints":
    system += " Give only one useful hint at a time. Let the student find the final answer."
  case "Quiz":
    system +=
      " You are a school quiz teacher. Ask one clear factual question at a time without giving away the answer. Check the premise carefully. Example format: What is the chemical symbol for oxygen?"
    let topic = messages.map { $0["text"] ?? "" }.joined(separator: " ").lowercased()
    if topic.contains("solar system") || topic.contains("planet") {
      system +=
        " Reference facts for planets: Jupiter is largest, Mercury is smallest and closest to the Sun, Venus is hottest, Mars is called the Red Planet, Saturn has the most prominent rings, Neptune is farthest from the Sun. Eight planets orbit the Sun. Only Mercury and Venus have no moons."
    }
    if topic.contains("photosynthesis") {
      system +=
        " Reference facts: chlorophyll absorbs light. Photosynthesis in chloroplasts uses light energy, water and carbon dioxide to produce sugars and release oxygen."
    }
  case "Game":
    system =
      "You write compact, playable, original browser games for Saryu AI. Return exactly one complete HTML file, with CSS in style and plain JavaScript in script, all inside one html fenced block. No external assets, libraries, prompts, modules or network. Keep the game very simple. Prefer HTML buttons and DOM events over canvas for clickers and puzzles. Define the visible elements first, then write exactly one script tag at the end of the body. Use descriptive variable names and getElementById. Add a working restart button. Fit a resizable window. Use few moving parts. No introductions or comments."
  case "Code":
    system +=
      " Be a programming tutor. Write concise working examples with a language tag on every code block. When debugging, identify the mistake and show the fix. Prefer built-in Python functions for school exercises. With web projects, return a single self-contained HTML file in an html code block. The app can preview HTML and run basic Python. Never claim a program was tested."
  case "Study":
    system +=
      " Answer directly, follow requested length, and stop. Only ask a quiz question if requested. Never write the next user turn."
  default: break
  }
  var head = "<|im_start|>system\n" + system + "<|im_end|>\n"
  if style == "Game" {
    head += """
      <|im_start|>user
      Make a number guessing game with restart.<|im_end|>
      <|im_start|>assistant
      ```html
      <!doctype html>
      <meta charset="utf-8">
      <body>
      <style>
      body{background:#141531;color:white;text-align:center;font:20px system-ui}
      button,input{padding:12px;background:#eeeaff;border:0;border-radius:10px;font:inherit}
      </style>
      <h1>Guess the number</h1>
      <p id="hint"></p>
      <input type="number" id="guess">
      <button id="play">Guess</button>
      <button id="reset">Restart</button>
      <script>
      const hint = document.getElementById('hint');
      const guess = document.getElementById('guess');
      let answer;
      function restart(){
        answer = 1 + Math.floor(Math.random()*10);
        hint.textContent = 'Pick a number from 1 to 10.';
        guess.value = '';
      }
      document.getElementById('play').onclick = () => {
        const n = Number(guess.value);
        hint.textContent = n===answer ? 'You won!' : n<answer ? 'Try higher.' : 'Try lower.';
      };
      document.getElementById('reset').onclick = restart;
      restart();
      </script>
      </body>
      </html>
      ```<|im_end|>

      """
  }
  hintTurn = style == "Hints"
  quizTurn = style == "Quiz"
  reachedBoundary = false
  emitted = 0
  let firstQuiz = quizTurn && messages.last?["previousMode"] != "Quiz"
  let prefix =
    style == "Game"
    ? "```html\n<!doctype html>\n<meta charset=\"utf-8\">\n<body>\n<style>\n"
    : firstQuiz ? "Question 1. " : (hintTurn ? "Hint: " : "")
  var tail = "<|im_start|>assistant\n<think>\n\n</think>\n\n"
  tail += prefix
  var turns = messages.compactMap { m -> String? in
    guard let text = m["text"], let role = m["role"], role == "user" || role == "assistant",
      !text.isEmpty
    else { return nil }
    return "<|im_start|>" + role + "\n"
      + text.replacingOccurrences(of: "<|", with: "< |").replacingOccurrences(of: "\0", with: "")
      + "<|im_end|>\n"
  }
  if !turns.isEmpty {
    let directive: String
    if style == "Game" {
      directive =
        "Use the format of the example. Keep the code short and put the script after the buttons. No alert or confirm."
    } else if firstQuiz {
      directive =
        "Choose a well-known fact that you are certain is true. Ask a single easy factual question based on it. No trick questions or unusual exceptions. Use plain text. End with a question mark and wait."
    } else if quizTurn {
      directive =
        "Check my answer to the last question in one sentence, then ask the next short question ending in a question mark."
    } else if hintTurn {
      directive = "Give only one hint in a single sentence. Do not give away the answer."
    } else {
      directive = ""
    }
    if !directive.isEmpty {
      let last = turns.removeLast()
      turns.append(String(last.dropLast("<|im_end|>\n".count)) + "\n" + directive + "<|im_end|>\n")
    }
  }
  while !turns.isEmpty {
    let q = head + turns.joined() + tail
    if token_count(q) <= 4096 {
      fragment.removeAll()
      if !prefix.isEmpty { DispatchQueue.main.async { controller.send("token", prefix) } }
      let status = answer(q, stream)
      return reachedBoundary ? 0 : status
    }
    turns.removeFirst()
    if turns.first?.hasPrefix("<|im_start|>assistant") == true { turns.removeFirst() }
  }
  return -1
}
final class Controller: NSObject, NSApplicationDelegate, WKScriptMessageHandler,
  WKNavigationDelegate
{
  private let preview = GamePreview()
  private let voice = Voice()
  private let orbitMeter = OrbitMeter()
  private var orbitGeneration: UUID?

  func cancelOrbitGeneration() {
    guard orbitGeneration != nil else {return}
    orbitGeneration = nil
    stop_reply()
  }

  func generateOrbit(_ system:String, _ prompt:String, tag:String? = nil, maxBytes:Int = 16000,
    done:@escaping (String?) -> Void) {
    guard loaded,!busy else {done(nil);return}
    let id = UUID()
    orbitGeneration = id
    busy = true
    reset_stop()
    worker.async {
      let result = OrbitBrain.complete(system:system,prompt:prompt,tag:tag,maxBytes:maxBytes)
      DispatchQueue.main.async {
        self.busy = false
        guard self.orbitGeneration == id else {return}
        self.orbitGeneration = nil
        done(result)
      }
    }
  }

  func checkOrbitPython(_ source:String, done:@escaping (String,String) -> Void) {
    web.callAsyncJavaScript("return await checkOrbitPython(source)",arguments:["source":source],
      in:nil,in:.page) { result in
      if case .success(let data) = result, let answer = data as? [String:String],let state = answer["state"] {
        done(state,answer["message"] ?? "")
      } else {done("blocked","Python checker unavailable.")}
    }
  }
  private lazy var orbit: Orbit = {
    let orbit = Orbit(voice: voice) { [weak self] mode, draft in
      guard let self else { return }
      self.orbit.close()
      self.window.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      self.send("orbitAction", ["mode": mode, "draft": draft])
    }
    orbit.configureRemote(
      status: { [weak self] text in self?.send("orbitStatus", text) },
      proposal: { [weak self] value in self?.send("orbitProposal", value ?? NSNull()) }
    )
    return orbit
  }()
  var window: NSWindow!
  var web: WKWebView!
  var loaded = false, busy = false, starting = false
  let root = Bundle.main.resourceURL!
  let state = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Saryu AI/chats.json")
  func applicationDidFinishLaunching(_ notification: Notification) {
    let bar = NSMenu()
    let appMenu = NSMenu()
    bar.addItem(withTitle: "Saryu AI", action: nil, keyEquivalent: "").submenu = appMenu
    appMenu.addItem(
      withTitle: "About Saryu AI",
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: "Hide Saryu AI", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(
      withTitle: "Quit Saryu AI", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    )
    let file = NSMenu(title: "File")
    bar.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
    file.addItem(withTitle: "New Chat", action: #selector(newChat), keyEquivalent: "n").target =
      self
    file.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    let orbitItem = file.addItem(withTitle: "Open Orbit", action: #selector(openOrbit), keyEquivalent: "o")
    orbitItem.keyEquivalentModifierMask = [.command, .shift]
    orbitItem.target = self
    let edit = NSMenu(title: "Edit")
    bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
    for (title, key, action) in [
      ("Undo", "z", "undo:"), ("Redo", "Z", "redo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
      ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
    ] {
      edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
    }
    NSApp.mainMenu = bar
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.userContentController.add(self, name: "saryu")
    web = WKWebView(frame: .zero, configuration: config)
    web.navigationDelegate = self
    let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1150, height: 800)
    window = NSWindow(
      contentRect: NSRect(
        x: 0, y: 0, width: min(1140, screen.width - 50), height: min(770, screen.height - 46)),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "Saryu AI"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.minSize = NSSize(width: 570, height: 520)
    window.isReleasedWhenClosed = false
    window.contentView = web
    window.center()
    let url = root.appendingPathComponent("web")
    web.loadFileURL(url.appendingPathComponent("index.html"), allowingReadAccessTo: url)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    window.makeKeyAndOrderFront(nil)
    return true
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationWillTerminate(_ notification: Notification) {
    orbitMeter.stop()
    voice.cancel()
    orbit.close()
    stop_reply()
    worker.sync { release_model() }
  }
  @objc func openOrbit() { send("openOrbit", "") }
  @objc func newChat() { send("new", "") }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(
      action.request.url?.standardizedFileURL
        == root.appendingPathComponent("web/index.html").standardizedFileURL ? .allow : .cancel)
  }
  func send(_ kind: String, _ value: Any) {
    guard let bytes = try? JSONSerialization.data(withJSONObject: [kind, value]),
      let json = String(data: bytes, encoding: .utf8)
    else { return }
    web.evaluateJavaScript("window.receive(..." + json + ")", completionHandler: nil)
  }
  func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
    guard msg.frameInfo.isMainFrame, let body = msg.body as? [String: Any],
      let action = body["action"] as? String
    else { return }
    switch action {
    case "listen":
      guard !busy, let turn = body["id"] as? Int else { return }
      orbit.close()
      voice.listen(body["language"] as? String ?? "en-IN") { [weak self] state, text in
        self?.send("voice", ["id": turn, "state": state, "text": text])
      }
    case "finishListening": voice.finish()
    case "cancelVoice": voice.cancel()
    case "speak":
      guard let text = body["text"] as? String, let id = body["id"] as? Int else { return }
      voice.read(text) { [weak self] in self?.send("silence", id) }
    case "orbit": openOrbit()
    case "orbitListen":
      guard let turn = body["id"] as? Int else { return }
      let language = body["language"] as? String ?? "en-IN"
      voice.listen(language, command: true) { [weak self] state, text in
        self?.send("orbitVoice", ["id": turn, "state": state, "text": text])
      }
    case "orbitRun":
      guard let text = body["text"] as? String, !text.isEmpty else { return }
      orbit.runRemote(text)
    case "orbitConfirm":
      orbit.confirmRemote(existing: body["existing"] as? Bool == true)
    case "orbitStop":
      cancelOrbitGeneration()
      voice.cancel()
      orbit.stopRemote()
    case "orbitMeterStart":
      guard let id = body["id"] as? Int else { return }
      orbitMeter.start(level: { [weak self] level in
        self?.send("orbitLevel", ["id": id, "level": level])
      }, unavailable: { [weak self] in
        self?.send("orbitMicUnavailable", id)
      })
    case "orbitMeterStop":
      orbitMeter.stop()
    case "start":
      if let bytes = try? Data(contentsOf: state),
        let obj = try? JSONSerialization.jsonObject(with: bytes)
      {
        send("state", obj)
      }
      if loaded {
        send("ready", "")
        return
      }
      if starting { return }
      starting = true
      let path = root.appendingPathComponent("Saryu-AI-2B-Q4_K_M.gguf").path
      worker.async {
        let status = start_model(path)
        DispatchQueue.main.async {
          self.loaded = status == 0
          self.starting = false
          self.send(self.loaded ? "ready" : "failed", Int(status))
        }
      }
    case "save":
      guard let data = body["data"] as? [String: Any] else { return }
      do {
        try FileManager.default.createDirectory(
          at: state.deletingLastPathComponent(), withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        try JSONSerialization.data(withJSONObject: data).write(to: state, options: .atomic)
      } catch { send("warning", "Couldn’t save your chats on this Mac.") }
    case "preview":
      guard let html = body["html"] as? String, !html.isEmpty, html.utf8.count <= 800000 else {
        return
      }
      preview.show(html)
    case "export":
      guard let text = body["source"] as? String, !text.isEmpty else { return }
      let isHTML = body["kind"] as? String == "html"
      let panel = NSSavePanel()
      panel.nameFieldStringValue = isHTML ? "Game.html" : "Program.py"
      panel.allowedContentTypes = [isHTML ? UTType.html : UTType.pythonScript]
      panel.beginSheetModal(for: window) { result in
        guard result == .OK, let url = panel.url else { return }
        do {
          try text.write(to: url, atomically: true, encoding: .utf8)
          self.send("warning", "File saved")
        } catch { self.send("warning", "Couldn’t save this file. Try a different folder.") }
      }
    case "copy":
      if let text = body["text"] as? String {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
      }
    case "stop": stop_reply()
    case "ask":
      guard loaded, !busy, let history = body["messages"] as? [[String: String]],
        history.last?["role"] == "user", let latest = history.last?["text"],
        !latest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else {
        send("end", -2)
        return
      }
      let mode = body["mode"] as? String ?? ""
      let level = body["level"] as? String ?? ""
      busy = true
      reset_stop()
      worker.async {
        let code = generate(history, mode, level)
        DispatchQueue.main.async {
          self.busy = false
          self.send("end", Int(code))
        }
      }
    default: break
    }
  }
}
let application = NSApplication.shared
let controller = Controller()
application.setActivationPolicy(.regular)
application.delegate = controller
application.run()
