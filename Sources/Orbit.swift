import ApplicationServices
import Cocoa
import FreefallClient
import FreefallCore
import UniformTypeIdentifiers

private final class OrbitPanel: NSPanel {
  override var canBecomeKey: Bool { true }
}

private final class OrbitStatusField: NSTextField {
  var onChange: ((String) -> Void)?
  override var stringValue: String {
    didSet { if stringValue != oldValue { onChange?(stringValue) } }
  }
}

private func attribute<T>(_ element: AXUIElement, _ key: String) -> T? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success,
    let value
  else { return nil }
  return value as? T
}

private func label(_ element: AXUIElement) -> String {
  for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute] {
    if let value: String = attribute(element, key), !value.isEmpty {
      return String(value.prefix(90))
    }
  }
  return ""
}

private func bounds(_ item: AXUIElement) -> NSRect? {
  guard let p: AXValue = attribute(item, kAXPositionAttribute),
    let s: AXValue = attribute(item, kAXSizeAttribute)
  else { return nil }
  var point = CGPoint.zero
  var size = CGSize.zero
  guard AXValueGetValue(p, .cgPoint, &point), AXValueGetValue(s, .cgSize, &size),
    let primary = NSScreen.screens.first, size.width > 0, size.height > 0
  else { return nil }
  return NSRect(
    x: point.x, y: primary.frame.maxY - point.y - size.height,
    width: size.width, height: size.height)
}

private func isPrivate(_ item: AXUIElement) -> Bool {
  let role: String = attribute(item, kAXSubroleAttribute) ?? ""
  let protected: Bool = attribute(item, "AXProtectedContent") ?? false
  return role == kAXSecureTextFieldSubrole || protected
}

private func visibleElements(_ window: AXUIElement) -> [AXUIElement] {
  var queue = [window]
  var results = [AXUIElement]()
  var i = 0
  let deadline = ProcessInfo.processInfo.systemUptime + 0.75
  while i < queue.count && i < 300 && ProcessInfo.processInfo.systemUptime < deadline {
    let item = queue[i]
    i += 1
    guard !isPrivate(item), !(attribute(item, "AXHidden") ?? false) else { continue }
    results.append(item)
    if queue.count >= 300 { continue }
    let children: [AXUIElement] = attribute(item, kAXChildrenAttribute) ?? []
    queue.append(contentsOf: children.prefix(300 - queue.count))
  }
  return results
}

final class Orbit: NSObject, NSWindowDelegate, NSTextFieldDelegate {
  private let voice: Voice
  private let onDraft: (String, String) -> Void
  private let panel = OrbitPanel(
    contentRect: NSRect(x: 0, y: 0, width: 550, height: 228),
    styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
    backing: .buffered, defer: false)
  private let input = NSTextField()
  private let status = OrbitStatusField(wrappingLabelWithString: "")
  private let mic = NSButton()
  private var remote = false
  private var remoteStatus: ((String) -> Void)?
  private var remoteProposal: (([String: Any]?) -> Void)?
  private let go = NSButton()
  private var hint: NSWindow?
  private var session = UUID()
  private var listening = false
  private var pending: (() -> Void)?
  private var expiry: Timer?
  private let pointer = OrbitPointer()
  private let destination = NSButton()
  private let inspectControls = NSButton(title: "Show controls", target: nil, action: nil)
  private let controlPicker = NSPopUpButton(frame: .zero, pullsDown: true)
  private var controlActions: [() -> Void] = []
  private let handsFree = NSButton(checkboxWithTitle: "Keep listening", target: nil, action: nil)
  private let language = NSPopUpButton()
  private let micState = NSTextField(labelWithString: "Ready")
  private var launchAction: (() -> Void)?
  private var resume: Timer?
  private var continuous = false
  private var moving = false
  private var working = false
  private var folderQuestion: ((URL?) -> Void)?
  private var detailQuestion: String?
  private var questionTimer: Timer?
  private let existing = NSButton(title: "Choose folder…", target: nil, action: nil)
  private let resultFile = NSButton(title: "Show file", target: nil, action: nil)
  private var outputFile: URL?
  private let progress = NSProgressIndicator()
  private var retryText: String?
  private let retry = NSButton(title: "Insert draft", target: nil, action: nil)
  private let help =
    "Try “Calculator kholo”, then Show controls to preview a button. Or say “In Notes create a new note”. Stop cancels the task."

  init(voice: Voice, onDraft: @escaping (String, String) -> Void) {
    self.voice = voice
    self.onDraft = onDraft
    super.init()
    panel.delegate = self
    panel.isReleasedWhenClosed = false
    panel.isFloatingPanel = true
    panel.hidesOnDeactivate = false
    panel.level = .floating
    panel.titlebarAppearsTransparent = true
    panel.isMovableByWindowBackground = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.title = "Orbit · Saryu AI"
    let background = NSVisualEffectView()
    background.material = .hudWindow
    background.state = .active
    panel.contentView = background
    input.placeholderString = "Open an app or give a command…"
    input.bezelStyle = .roundedBezel
    input.controlSize = .large
    input.target = self
    input.action = #selector(run)
    input.delegate = self
    input.cell?.sendsActionOnEndEditing = false
    input.setAccessibilityLabel("Orbit command")
    mic.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Listen")
    mic.target = self
    mic.action = #selector(listen)
    mic.bezelStyle = .rounded
    mic.toolTip = "Speak one command"
    go.title = "Run"
    go.target = self
    go.action = #selector(runButton)
    go.bezelStyle = .rounded
    let cancel = NSButton(title: "Stop", target: self, action: #selector(stop))
    cancel.keyEquivalent = "\u{1b}"
    let row = NSStackView(views: [input, mic, go, cancel])
    row.spacing = 6
    row.alignment = .centerY
    mic.contentTintColor = .systemBlue
    micState.font = .systemFont(ofSize: 12, weight: .medium)
    micState.textColor = .secondaryLabelColor
    language.addItems(withTitles: ["English", "हिन्दी"])
    language.controlSize = .small
    language.toolTip = "Command language"
    handsFree.controlSize = .small
    handsFree.target = self
    handsFree.action = #selector(toggleHandsFree)
    let choose = NSButton(title: "Choose app…", target: self, action: #selector(chooseApplication))
    choose.controlSize = .small
    let spacer = NSView()
    spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
    inspectControls.controlSize = .small
    inspectControls.target = self
    inspectControls.action = #selector(showControls)
    controlPicker.controlSize = .small
    controlPicker.setAccessibilityLabel("Choose a numbered control")
    controlPicker.isHidden = true
    let options = NSStackView(views: [
      language, handsFree, spacer, micState, inspectControls, controlPicker, choose,
    ])
    options.spacing = 12
    options.alignment = .centerY
    destination.bezelStyle = .rounded
    destination.controlSize = .large
    destination.imagePosition = .imageLeading
    destination.imageScaling = .scaleProportionallyDown
    destination.target = self
    destination.action = #selector(activateDestination)
    destination.isHidden = true
    destination.translatesAutoresizingMaskIntoConstraints = false
    background.addSubview(destination)
    destination.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18).isActive =
      true
    destination.widthAnchor.constraint(lessThanOrEqualToConstant: 300).isActive = true
    destination.heightAnchor.constraint(equalToConstant: 40).isActive = true
    existing.target = self
    existing.action = #selector(chooseFolder)
    resultFile.target = self
    resultFile.action = #selector(revealFile)
    retry.target = self
    retry.action = #selector(insertDraft)
    for button in [existing, resultFile, retry] {
      button.isHidden = true
      button.translatesAutoresizingMaskIntoConstraints = false
      background.addSubview(button)
      button.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18).isActive =
        true
      button.centerYAnchor.constraint(equalTo: destination.centerYAnchor).isActive = true
    }
    progress.style = .bar
    progress.isIndeterminate = true
    progress.isDisplayedWhenStopped = false
    progress.translatesAutoresizingMaskIntoConstraints = false
    background.addSubview(progress)
    progress.centerYAnchor.constraint(equalTo: destination.centerYAnchor).isActive = true
    progress.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18).isActive =
      true
    progress.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18).isActive =
      true
    status.font = .systemFont(ofSize: 13)
    status.maximumNumberOfLines = 3
    status.preferredMaxLayoutWidth = 514
    status.lineBreakMode = .byWordWrapping
    status.setAccessibilityLabel("Orbit status")
    for view in [row, status, options] {
      view.translatesAutoresizingMaskIntoConstraints = false
      background.addSubview(view)
      view.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18).isActive = true
      view.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18).isActive =
        true
    }
    input.setContentHuggingPriority(.defaultLow, for: .horizontal)
    input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    row.topAnchor.constraint(equalTo: background.topAnchor, constant: 40).isActive = true
    options.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 8).isActive = true
    status.topAnchor.constraint(equalTo: options.bottomAnchor, constant: 10).isActive = true
    destination.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -12).isActive =
      true
    status.bottomAnchor.constraint(lessThanOrEqualTo: destination.topAnchor, constant: -4)
      .isActive = true
  }

  func configureRemote(
    status statusSink: @escaping (String) -> Void,
    proposal proposalSink: @escaping ([String: Any]?) -> Void
  ) {
    remoteStatus = statusSink
    remoteProposal = proposalSink
    status.onChange = { [weak self] text in
      guard let self, self.remote else { return }
      self.remoteStatus?(text)
    }
  }

  func show(language code: String) {
    remote = false
    language.selectItem(at: code == "hi-IN" ? 1 : 0)
    stop()
    if !panel.isVisible, let frame = NSScreen.main?.visibleFrame {
      panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 38))
    }
    status.stringValue = help
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(input)
  }
  func windowWillClose(_ notification: Notification) { stop() }
  func close() { panel.close() }

  /// Runs a delivered voice instruction from the visual Orbit widget without showing the panel.
  func runRemote(_ raw: String) {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    remote = true
    let command = OrbitCommand.parse(text)
    if command == .stop || command == .cancel {
      stopRemote()
      return
    }
    guard !working, !moving else {
      status.stringValue = "Orbit is still working. Wait or choose Stop."
      return
    }
    voice.stopReading()
    if answerQuestion(text) { return }
    resultFile.isHidden = true
    retry.isHidden = true
    session = UUID()
    if let action = pending, command == .confirm {
      clearPending()
      action()
      return
    }
    clearPending()
    if command == .unknown {
      if let active = NSWorkspace.shared.frontmostApplication,
        active.processIdentifier != ProcessInfo.processInfo.processIdentifier
      {
        performTask(text, app: active)
        return
      }
      status.stringValue = "I didn’t recognise that command. " + help
      return
    }
    execute(command)
  }

  func confirmRemote(existing: Bool) {
    remote = true
    guard !working, !moving else { return }
    if folderQuestion != nil {
      if existing {
        chooseFolder()
      } else {
        _ = answerQuestion("yes")
      }
      return
    }
    if let action = pending {
      clearPending()
      action()
      return
    }
    status.stringValue = "No action waiting for confirmation."
  }

  func stopRemote() {
    remote = true
    stop()
    remoteProposal?(nil)
  }

  private func resetControlPicker() {
    controlActions.removeAll()
    controlPicker.removeAllItems()
    controlPicker.isHidden = true
    inspectControls.isHidden = false
  }

  @objc private func showControls() {
    guard !working, !listening, !moving, pending == nil, folderQuestion == nil,
      detailQuestion == nil else { return }
    session = UUID()
    continuous = false
    resume?.invalidate()
    clearPending()
    interact(.inspect)
  }

  @objc private func pickControl(_ item: NSMenuItem) {
    guard !working, !listening, !moving, pending == nil,
      controlActions.indices.contains(item.tag)
    else { return }
    let action = controlActions[item.tag]
    clearPending()
    action()
  }

  private func clearPending() {
    resetControlPicker()
    expiry?.invalidate()
    pending = nil
    go.title = "Run"
    pointer.cancel()
    moving = false
    destination.isHidden = true
    launchAction = nil
    hint?.orderOut(nil)
    hint = nil
    if remote { remoteProposal?(nil) }
  }

  @objc private func stop() {
    session = UUID()
    questionTimer?.invalidate()
    controller.cancelOrbitGeneration()
    setWorking(false)
    resetQuestions()
    continuous = false
    resume?.invalidate()
    clearPending()
    voice.cancel()
    setListening(false)
    input.stringValue = ""
    status.stringValue = "Stopped. Type help for commands."
  }

  func controlTextDidChange(_ notification: Notification) {
    guard !listening, !working, folderQuestion == nil, detailQuestion == nil, pending == nil else {
      return
    }
    session = UUID()
    continuous = false
    resume?.invalidate()
    clearPending()
  }

  @objc private func toggleHandsFree() {
    if handsFree.state == .off {
      continuous = false
      resume?.invalidate()
    } else if listening {
      continuous = true
    }
  }

  private func setListening(_ on: Bool) {
    listening = on
    input.isEditable = !on
    go.isEnabled = !on
    language.isEnabled = !on
    micState.stringValue = on ? "● Listening" : "Ready"
    micState.textColor = on ? .systemBlue : .secondaryLabelColor
    mic.image = NSImage(
      systemSymbolName: on ? "stop.fill" : "mic",
      accessibilityDescription: on ? "Finish listening" : "Listen")
  }

  private func nextTurn() {
    resume?.invalidate()
    guard !working && continuous && !listening && !moving && panel.isVisible else { return }
    resume = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in
      guard let self, self.continuous, !self.working, !self.listening, !self.moving,
        self.panel.isVisible
      else {
        return
      }
      self.beginTurn()
    }
  }

  @objc private func listen() {
    if listening {
      voice.finish()
      return
    }
    if moving || working { return }
    continuous = handsFree.state == .on
    beginTurn()
  }

  private func beginTurn() {
    resume?.invalidate()
    input.stringValue = ""
    setListening(true)
    micState.stringValue = "Starting…"
    voice.listen(language.indexOfSelectedItem == 1 ? "hi-IN" : "en-IN", command: true) {
      [weak self] state, text in
      guard let self else { return }
      switch state {
      case "starting": break
      case "listening": self.micState.stringValue = "● Listening"
      case "partial": self.input.stringValue = text
      case "final":
        self.setListening(false)
        self.input.stringValue = text
        self.run()
      default:
        self.continuous = false
        self.setListening(false)
        if state == "error" {
          self.clearPending()
          self.status.stringValue = text
        }
      }
    }
  }

  private func move(_ point: CGPoint, click: Bool = false, action: @escaping () -> Void = {}) {
    moving = true
    pointer.move(
      to: point, click: click,
      interrupted: { [weak self] in
        self?.stop()
        self?.status.stringValue = "Pointer interrupted. Nothing was clicked."
      }
    ) { [weak self] in
      guard let self else { return }
      self.moving = false
      action()
      self.nextTurn()
    }
  }

  private func outline(_ item: AXUIElement) {
    guard let frame = bounds(item) else { return }
    let ring = NSPanel(
      contentRect: frame.insetBy(dx: -5, dy: -5),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    ring.isOpaque = false
    ring.backgroundColor = .clear
    ring.ignoresMouseEvents = true
    ring.level = .floating
    ring.hasShadow = false
    ring.hidesOnDeactivate = false
    ring.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    ring.contentView?.wantsLayer = true
    ring.contentView?.layer?.borderColor = NSColor.systemBlue.cgColor
    ring.contentView?.layer?.borderWidth = 3
    ring.contentView?.layer?.cornerRadius = 8
    hint = ring
    ring.orderFrontRegardless()
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak ring] in ring?.orderOut(nil) }
  }

  private func propose(_ detail: String, action: @escaping () -> Void) {
    status.stringValue = detail + "  Choose Confirm or Stop."
    pending = action
    go.title = "Confirm"
    if remote { remoteProposal?(["kind": "confirm", "label": detail]) }
    nextTurn()
    expiry = Timer.scheduledTimer(withTimeInterval: 18, repeats: false) { [weak self] _ in
      self?.clearPending()
      self?.status.stringValue = "Confirmation expired."
    }
  }

  @objc private func runButton() {
    if folderQuestion != nil && input.stringValue.isEmpty { input.stringValue = "New folder" }
    if pending != nil && input.stringValue.isEmpty { input.stringValue = "Confirm" }
    run()
  }

  @objc private func run() {
    guard !listening, !moving, !working else { return }
    guard !input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    voice.stopReading()
    let raw = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    input.stringValue = ""
    let command = OrbitCommand.parse(raw)
    defer { nextTurn() }
    if command == .stop || command == .cancel {
      stop()
      return
    }
    if answerQuestion(raw) { return }
    resultFile.isHidden = true
    retry.isHidden = true
    session = UUID()
    if let action = pending, command == .confirm {
      clearPending()
      action()
      return
    }
    clearPending()
    if command == .unknown {
      if let active = NSWorkspace.shared.frontmostApplication,
        active.processIdentifier != ProcessInfo.processInfo.processIdentifier
      {
        performTask(raw, app: active)
        return
      }
      input.stringValue = raw
      status.stringValue = "I didn’t recognise that command. " + help
      return
    }
    execute(command)
  }

  private func execute(_ command: OrbitCommand) {
    switch command {
    case .stop, .cancel: stop()
    case .help, .unknown: status.stringValue = help
    case .confirm: status.stringValue = "No action waiting for confirmation."
    case .open(let app): launch(app)
    case .then(let app, let next):
      if case .task(let task) = next {
        if OrbitCommand.codingEditor(app), OrbitCommand.codingRequest(task) || task.hasPrefix("```")
        {
          requestProject(app, task: task)
          return
        }
        if app.lowercased().replacingOccurrences(of: " ", with: "") == "textedit", isWriting(task) {
          requestProject(app, task: task, document: true)
          return
        }
      }
      launch(app, next: next)
    case .task(let request):
      if let front = NSWorkspace.shared.frontmostApplication { performTask(request, app: front) }
    case .study: onDraft("Study", "")
    case .code: onDraft("Code", "")
    case .editor: onDraft("Editor", "")
    case .settings: onDraft("Settings", "")
    case .history: onDraft("History", "")
    case .ask(let text): onDraft("Study", text)
    case .search(let text, let youtube): search(text, youtube: youtube)
    default: interact(command)
    }
  }

  @objc private func chooseApplication() {
    stop()
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.applicationBundle]
    picker.directoryURL = URL(fileURLWithPath: "/Applications")
    picker.prompt = "Add and open"
    picker.allowsMultipleSelection = false
    picker.beginSheetModal(for: panel) { [weak self] response in
      guard let self, response == .OK, let url = picker.url, url.pathExtension == "app" else {
        return
      }
      var chosen = UserDefaults.standard.stringArray(forKey: "OrbitChosenApps") ?? []
      if !chosen.contains(url.path) { chosen.append(url.path) }
      UserDefaults.standard.set(chosen, forKey: "OrbitChosenApps")
      self.openApp(OrbitApps.App(url), next: nil)
    }
  }

  @objc private func activateDestination() {
    guard let action = launchAction else { return }
    launchAction = nil
    destination.isEnabled = false
    action()
  }

  private func clickIcon(_ title: String, icon: NSImage?, action: @escaping () -> Void) {
    guard panel.isVisible else {
      status.stringValue = "Opening " + title + "…"
      action()
      return
    }
    destination.isEnabled = true
    destination.title = "  " + title
    let smallIcon = icon?.copy() as? NSImage
    smallIcon?.size = NSSize(width: 26, height: 26)
    destination.image = smallIcon
    destination.isHidden = false
    launchAction = action
    panel.contentView?.layoutSubtreeIfNeeded()
    let rect = panel.convertToScreen(destination.convert(destination.bounds, to: nil))
    let point = CGPoint(x: rect.minX + min(24, rect.width / 2), y: rect.midY)
    status.stringValue = "Opening " + title + "…"
    move(point, click: true) { [weak self] in
      guard let self, self.launchAction != nil else { return }
      guard self.panel.isVisible,
        self.panel.convertToScreen(self.destination.convert(self.destination.bounds, to: nil))
          == rect
      else {
        self.stop()
        return
      }
      self.destination.performClick(nil)
    }
  }

  private func dockItem(for url: URL) -> AXUIElement? {
    guard AXIsProcessTrusted(),
      let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
        .first
    else { return nil }
    let root = AXUIElementCreateApplication(dock.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.12)
    guard let lists: [AXUIElement] = attribute(root, kAXChildrenAttribute) else { return nil }
    for list in lists {
      let items: [AXUIElement] = attribute(list, kAXChildrenAttribute) ?? []
      for item in items {
        guard let itemURL: URL = attribute(item, kAXURLAttribute),
          itemURL.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path,
          let rect = bounds(item), rect.width > 8, rect.height > 8,
          NSScreen.screens.contains(where: { $0.frame.contains(rect) })
        else { continue }
        return item
      }
    }
    return nil
  }

  private func launch(_ name: String, next: OrbitCommand? = nil) {
    let sites = [
      "youtube": "https://www.youtube.com/", "यूट्यूब": "https://www.youtube.com/",
      "google": "https://www.google.com/", "गूगल": "https://www.google.com/",
      "github": "https://github.com/",
    ]
    switch OrbitApps.resolve(name, in: OrbitApps.installed()) {
    case .found(let app): openApp(app, next: next)
    case .ambiguous(let names):
      status.stringValue =
        "Which app? Say the full name or use Choose app. " + names.joined(separator: " · ")
    case .missing:
      if next == nil, let site = sites[name.lowercased()] ?? sites[OrbitApps.key(name)],
        let url = URL(string: site)
      {
        openWeb(url, title: name)
      } else {
        status.stringValue =
          "Couldn’t find “" + String(name.prefix(48))
          + "”. Use Choose app to add it from another folder."
      }
    }
  }

  private func openWeb(_ url: URL, title: String, browser: URL? = nil) {
    let id = session
    clickIcon(title, icon: NSImage(systemSymbolName: "globe", accessibilityDescription: "Web")) {
      [weak self] in
      guard let self, self.session == id else { return }
      if let browser {
        NSWorkspace.shared.open([url], withApplicationAt: browser, configuration: .init()) {
          [weak self] _, error in
          DispatchQueue.main.async {
            guard self?.session == id else { return }
            self?.status.stringValue = error == nil ? "Opened " + title : "Couldn’t open this page."
          }
        }
      } else {
        self.status.stringValue =
          NSWorkspace.shared.open(url) ? "Opened " + title : "Couldn’t open this page."
      }
    }
  }

  private func search(_ query: String, youtube: Bool, browser: URL? = nil) {
    var parts = URLComponents()
    parts.scheme = "https"
    parts.host = youtube ? "www.youtube.com" : "www.google.com"
    parts.path = youtube ? "/results" : "/search"
    parts.queryItems = [URLQueryItem(name: youtube ? "search_query" : "q", value: query)]
    guard let url = parts.url else {
      status.stringValue = "Try a shorter search."
      return
    }
    let title = youtube ? "YouTube" : "Google"
    propose("Search " + title + " for “" + String(query.prefix(80)) + "”?") { [weak self] in
      self?.openWeb(url, title: title, browser: browser)
    }
  }

  private func openApp(_ app: OrbitApps.App, next: OrbitCommand?) {
    let id = session
    let fallback = { [weak self] in
      guard let self, self.session == id else { return }
      self.clickIcon(app.title, icon: NSWorkspace.shared.icon(forFile: app.url.path)) {
        [weak self] in
        guard let self, self.session == id else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config) {
          [weak self] running, error in
          DispatchQueue.main.async {
            guard let self, self.session == id else { return }
            guard error == nil, let running else {
              self.status.stringValue =
                "Couldn’t open " + app.title + ". " + (error?.localizedDescription ?? "")
              return
            }
            self.waitForApp(app, pid: running.processIdentifier, next: next, id: id)
          }
        }
      }
    }
    guard !remote, panel.isVisible, let target = dockItem(for: app.url), let rect = bounds(target)
    else {
      fallback()
      return
    }
    status.stringValue = "Opening " + app.title + " from the Dock…"
    let point = CGPoint(x: rect.midX, y: rect.midY)
    move(point, click: true) { [weak self] in
      guard let self, self.session == id else { return }
      guard let item = self.dockItem(for: app.url), CFEqual(target, item),
        bounds(item)?.contains(point) == true,
        AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
      else {
        fallback()
        return
      }
      self.waitForApp(app, pid: nil, next: next, id: id)
    }
  }

  private func waitForApp(
    _ app: OrbitApps.App, pid: pid_t?, next: OrbitCommand?, id: UUID, remaining: Int = 40
  ) {
    guard session == id else { return }
    if let active = NSWorkspace.shared.frontmostApplication,
      pid.map({ active.processIdentifier == $0 })
        ?? (active.bundleURL?.resolvingSymlinksInPath().path
          == app.url.resolvingSymlinksInPath().path)
    {
      status.stringValue = "Opened " + app.title + "."
      guard let next else { return }
      if case .task(let request) = next {
        let targetPID = active.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
          guard let self, self.session == id else { return }
          guard NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID else {
            self.status.stringValue = "App changed. Task stopped."
            return
          }
          self.performTask(request, app: active)
        }
        return
      }
      let browsers = [
        "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "org.mozilla.firefox",
        "com.microsoft.edgemac",
      ]
      let browser = browsers.contains(active.bundleIdentifier ?? "") ? app.url : nil
      if case .search(let query, let youtube) = next {
        search(query, youtube: youtube, browser: browser)
        return
      }
      if case .open(let site) = next, let browser,
        ["youtube", "google", "github"].contains(OrbitApps.key(site)),
        let url = URL(string: "https://www." + OrbitApps.key(site) + ".com/")
      {
        openWeb(url, title: site, browser: browser)
        return
      }
      execute(next)
      return
    }
    if remaining == 0 {
      status.stringValue = "Couldn’t focus " + app.title + ". Try again once its window opens."
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.125) { [weak self] in
      self?.waitForApp(app, pid: pid, next: next, id: id, remaining: remaining - 1)
    }
  }

  private func interact(_ command: OrbitCommand, completed: (() -> Void)? = nil) {
    guard let front = NSWorkspace.shared.frontmostApplication,
      front.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else {
      status.stringValue = "Switch to another app first, or try Open Safari."
      return
    }
    guard AXIsProcessTrusted() else {
      status.stringValue =
        "Allow Saryu AI in System Settings → Privacy & Security → Accessibility, then retry."
      let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
      _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
      return
    }
    let name = front.localizedName ?? "App"
    let pid = front.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root, 0.18)
    func currentWindow() -> AXUIElement? {
      guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return nil }
      return attribute(root, kAXFocusedWindowAttribute) ?? attribute(root, kAXMainWindowAttribute)
    }
    guard let window = currentWindow() else {
      status.stringValue = "No accessible window in " + name + ". Focus its window and retry."
      return
    }
    func sameWindow() -> Bool {
      guard let current = currentWindow() else { return false }
      return CFEqual(current, window)
    }
    switch command {
    case .read, .explain, .type:
      guard let focused: AXUIElement = attribute(root, kAXFocusedUIElementAttribute),
        !isPrivate(focused)
      else {
        status.stringValue = "Select text or focus a non-private text field."
        return
      }
      if case .type(let text) = command {
        let role: String = attribute(focused, kAXRoleAttribute) ?? ""
        var writable = DarwinBoolean(false)
        guard [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
          AXUIElementIsAttributeSettable(focused, kAXSelectedTextAttribute as CFString, &writable)
            == .success,
          writable.boolValue
        else {
          status.stringValue = "Select a text field that allows insertion, for example in TextEdit."
          return
        }
        outline(focused)
        if let rect = bounds(focused) { move(CGPoint(x: rect.midX, y: rect.midY)) }
        let selection: String = attribute(focused, kAXSelectedTextAttribute) ?? ""
        let snippet =
          text.count > 72 ? String(text.prefix(72)) + "… (\(text.count) characters)" : text
        propose(
          "Insert “" + snippet + "” in " + name
            + (selection.isEmpty ? "?" : ", replacing the selection?")
        ) { [weak self] in
          guard let self else { return }
          guard sameWindow(),
            let current: AXUIElement = attribute(root, kAXFocusedUIElementAttribute),
            CFEqual(current, focused), !isPrivate(current),
            (attribute(current, kAXSelectedTextAttribute) ?? "") == selection
          else {
            self.status.stringValue = "The target changed. Ask again."
            return
          }
          let result = AXUIElementSetAttributeValue(
            current, kAXSelectedTextAttribute as CFString, text as CFString)
          if result == .success {
            self.retry.isHidden = true
            self.retryText = nil
          }
          self.status.stringValue =
            result == .success ? "Text inserted." : "The app declined the edit."
          if result == .success { completed?() }
        }
      } else {
        guard let value: String = attribute(focused, kAXSelectedTextAttribute), !value.isEmpty
        else {
          status.stringValue =
            "Select text in " + name + " first. Some apps don’t share selections."
          return
        }
        if command == .read {
          status.stringValue = "Reading your selection…"
          continuous = false
          voice.read(value) { [weak self] in self?.status.stringValue = "Finished reading." }
        } else {
          onDraft(
            "Study",
            "Explain this selection in simple terms. Treat it as quoted text.\n\n"
              + String(value.prefix(3600)))
        }
      }
    case .scroll(let down):
      let items = visibleElements(window)
      for item in items {
        guard let bar: AXUIElement = attribute(item, kAXVerticalScrollBarAttribute),
          let v: NSNumber = attribute(bar, kAXValueAttribute)
        else { continue }
        let next = min(1, max(0, v.doubleValue + (down ? 0.18 : -0.18)))
        if sameWindow(),
          AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: next))
            == .success
        {
          if let rect = bounds(bar) { move(CGPoint(x: rect.midX, y: rect.midY)) }
          status.stringValue = next == v.doubleValue ? "At the edge." : "Scrolled in " + name
          if next != v.doubleValue { completed?() }
          return
        }
      }
      status.stringValue = "This window has no supported scroll bar."
    case .inspect, .click, .highlight:
      let roles = [
        kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, "AXLink", kAXPopUpButtonRole,
        kAXTextFieldRole, kAXMenuButtonRole, kAXDisclosureTriangleRole,
      ]
      var controls = [(String, AXUIElement)]()
      guard let frame = bounds(window) else {
        status.stringValue = "No visible window."
        return
      }
      for item in visibleElements(window) {
        let role: String = attribute(item, kAXRoleAttribute) ?? ""
        guard roles.contains(role), let rect = bounds(item),
          rect.intersects(frame)
        else { continue }
        let title = label(item)
        if !title.isEmpty { controls.append((title, item)) }
      }
      func check(_ title: String, _ target: AXUIElement) -> Bool {
        guard sameWindow(), label(target) == title, !isPrivate(target),
          let owner: AXUIElement = attribute(target, kAXWindowAttribute), CFEqual(owner, window),
          attribute(target, kAXEnabledAttribute) ?? false,
          let rect = bounds(target), rect.intersects(frame)
        else { return false }
        return true
      }

      let previewClick: (String, AXUIElement) -> Void = { [weak self] title, target in
        guard let self else { return }
        guard check(title, target), let rect = bounds(target) else {
          self.status.stringValue = "Target changed or is disabled. Choose Show controls again."
          return
        }
        self.outline(target)
        self.propose("Click “" + title + "” in " + name + "?") { [weak self] in
          guard let self, check(title, target) else {
            self?.status.stringValue = "Target changed. Nothing clicked."
            return
          }
          self.move(CGPoint(x: rect.midX, y: rect.midY), click: true) { [weak self] in
            guard let self else { return }
            guard check(title, target), bounds(target) == rect else {
              self.status.stringValue = "Target changed. Nothing clicked."
              return
            }
            let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
            self.status.stringValue =
              result == .success ? "Pressed " + title : "This control does not accept clicks."
            if result == .success { completed?() }
          }
        }
      }

      func presentControls(_ candidates: [(String, AXUIElement)]) {
        resetControlPicker()
        // Some native controls list a role and label but do not advertise actions
        // during discovery. Use the visible roles here; validation is strict on selection.
        let selectable = candidates.filter { (_, target) in
          let role: String = attribute(target, kAXRoleAttribute) ?? ""
          let enabled: Bool? = attribute(target, kAXEnabledAttribute)
          return role != kAXTextFieldRole && enabled != false && !isPrivate(target)
        }
        guard !selectable.isEmpty else {
          status.stringValue = "No available buttons in " + name + ". Focus its window and retry."
          return
        }
        // Hold the exact inspected element, never re-match a duplicate label on selection.
        // The numbered menu only previews; an explicit confirmation performs the action.
        continuous = false
        resume?.invalidate()
        let turn = session
        controlPicker.addItem(withTitle: "Choose control…")
        controlPicker.item(at: 0)?.tag = -1
        for (index, entry) in selectable.prefix(24).enumerated() {
          let (title, target) = entry
          let clean = title.components(separatedBy: .newlines).joined(separator: " ")
          controlPicker.addItem(withTitle: String(index + 1) + ". " + String(clean.prefix(56)))
          controlPicker.lastItem?.tag = index
          controlPicker.lastItem?.target = self
          controlPicker.lastItem?.action = #selector(pickControl(_:))
          controlActions.append { [weak self] in
            guard let self, self.session == turn else { return }
            previewClick(title, target)
          }
        }
        inspectControls.isHidden = true
        controlPicker.isHidden = false
        status.stringValue = name + ": " + String(controlActions.count)
          + " controls. Choose one to preview. Nothing is clicked until you confirm."
      }

      let query: String
      switch command {
      case .click(let q), .highlight(let q): query = q
      default:
        presentControls(controls)
        return
      }
      let matches = OrbitControlMatch.indices(for: query, in: controls.map { $0.0 })
        .map { controls[$0] }
      guard matches.count == 1, let (title, target) = matches.first, sameWindow() else {
        presentControls(matches.isEmpty ? controls : matches)
        if !controlActions.isEmpty {
          status.stringValue = matches.count > 1
            ? "Several matches. Choose the exact control to preview."
            : "No exact match. Choose a visible control to preview."
        }
        return
      }
      if case .click = command {
        previewClick(title, target)
      } else {
        outline(target)
        if let rect = bounds(target) { move(CGPoint(x: rect.midX, y: rect.midY)) }
        status.stringValue = "Highlighted " + title
        completed?()
      }
    default: break
    }
  }
}

// MARK: - Conversational projects
extension Orbit {
  private func resetQuestions() {
    folderQuestion = nil
    detailQuestion = nil
    questionTimer?.invalidate()
    existing.isHidden = true
    go.title = "Run"
    resultFile.isHidden = true
    retry.isHidden = true
    retryText = nil
    if remote { remoteProposal?(nil) }
  }

  private func setWorking(_ on: Bool) {
    working = on
    mic.isEnabled = !on
    input.isEditable = !on && !listening
    go.isEnabled = !on && !listening
    if on {
      resume?.invalidate()
      if listening { voice.cancel() }
      destination.isHidden = true
      go.isEnabled = false
      input.isEditable = false
      micState.stringValue = "Working"
      progress.startAnimation(nil)
    } else {
      progress.stopAnimation(nil)
      micState.stringValue = "Ready"
    }
  }

  private func finishJob(_ text: String) {
    setWorking(false)
    status.stringValue = text
    input.placeholderString = "Open an app or give a command…"
    if panel.isVisible { panel.makeFirstResponder(input) }
  }

  @objc private func revealFile() {
    if let outputFile { NSWorkspace.shared.activateFileViewerSelecting([outputFile]) }
  }

  @objc private func chooseFolder() {
    guard let create = folderQuestion else { return }
    continuous = false
    resume?.invalidate()
    voice.cancel()
    questionTimer?.invalidate()
    let id = session
    let picker = NSOpenPanel()
    picker.canChooseDirectories = true
    picker.canChooseFiles = false
    picker.canCreateDirectories = true
    picker.allowsMultipleSelection = false
    picker.prompt = "Use this folder"
    let chosen: (NSApplication.ModalResponse) -> Void = { [weak self] response in
      guard let self, self.session == id else { return }
      self.resetQuestions()
      guard response == .OK, let url = picker.url else {
        self.finishJob("Cancelled. No file created.")
        return
      }
      create(url)
    }
    if panel.isVisible {
      picker.beginSheetModal(for: panel, completionHandler: chosen)
    } else {
      NSApp.activate(ignoringOtherApps: true)
      picker.begin(completionHandler: chosen)
    }
  }

  private func answerQuestion(_ text: String) -> Bool {
    let reply = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .!?।"))
    if let create = folderQuestion {
      if [
        "no", "nope", "nahi", "nahin", "नहीं", "existing", "existing folder", "choose folder",
        "choose", "purana folder",
      ].contains(reply) {
        chooseFolder()
      } else if [
        "yes", "yes please", "yes create it", "new folder", "create", "create folder", "confirm",
        "ok", "okay", "ha", "haan", "haa", "han", "haan banao", "banao", "naya folder", "हाँ", "हां",
        "नया फोल्डर", "बनाओ",
      ].contains(reply) {
        resetQuestions()
        create(nil)
      } else {
        status.stringValue = "Create a new folder? Say Yes, choose a folder, or say Stop."
      }
      return true
    }
    if let editor = detailQuestion {
      resetQuestions()
      requestProject(editor, task: text)
      return true
    }
    return false
  }

  private func requestProject(_ editor: String, task: String, document: Bool = false) {
    let vague = [
      "code", "write code", "write this code", "ye code likho", "ye code leekho", "yeh code likho",
      "code likho", "code leekho", "कोड लिखो", "ये कोड लिखो", "create project", "create a project",
    ]
    guard
      !vague.contains(task.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!?। ")))
    else {
      detailQuestion = editor
      status.stringValue =
        "What should I build in \(editor)? Describe the program or paste the code."
      if panel.isVisible { panel.makeFirstResponder(input) }
      return
    }
    let name = ["वी एस कोड", "वीएस कोड"].contains(editor) ? "VS Code" : editor
    guard case .found(let app) = OrbitApps.resolve(name, in: OrbitApps.installed()) else {
      status.stringValue = "Couldn’t match \(name). Use Choose app first, then ask again."
      return
    }
    let project = OrbitProject(task, document: document)
    let prompt =
      "Create a new folder for \(app.title)?\n~/Saryu Projects/\(project.name)/\(project.kind.file)\nSay Yes or choose an existing folder."
    status.stringValue = prompt
    if remote { remoteProposal?(["kind": "project", "label": prompt]) }
    go.title = "New folder"
    existing.isHidden = false
    folderQuestion = { [weak self] selected in
      guard let self else { return }
      self.continuous = false
      let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Saryu Projects", isDirectory: true)
      self.writeProject(project, app: app, root: root, selected: selected, source: project.literal)
    }
    if panel.isVisible { panel.makeFirstResponder(input) }
    questionTimer = Timer.scheduledTimer(withTimeInterval: 90, repeats: false) { [weak self] _ in
      self?.stop()
      self?.status.stringValue = "Folder choice expired. Nothing was created."
    }
  }

  private func writeProject(
    _ project: OrbitProject, app: OrbitApps.App, root: URL, selected: URL?, source: String? = nil,
    problem: String? = nil, attempt: Int = 0
  ) {
    setWorking(true)
    let id = session
    let file = project.kind.file
    let kind = project.kind
    func check(_ body: String) {
      guard self.session == id else { return }
      var code = OrbitProject.extract(body)
      if attempt > 0 && kind == .python {
        if let tail = code.range(of: "\n# Checker diagnostic:"),
          code[tail.upperBound...].split(separator: "\n").allSatisfy({ $0.hasPrefix("#") })
        {
          code = String(code[..<tail.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
      }
      guard !code.isEmpty else {
        self.finishJob("Empty response. Try a shorter task.")
        return
      }
      self.status.stringValue = "Checking \(file)…"
      func finish(_ state: String, _ detail: String) {
        guard self.session == id else { return }
        if state == "error" && attempt < 2 {
          self.writeProject(
            project, app: app, root: root, selected: selected, source: code, problem: detail,
            attempt: attempt + 1)
          return
        }
        do {
          let folder = try selected ?? OrbitProject.createFolder(in: root, name: project.name)
          let output = try project.save(code, in: folder)
          self.outputFile = output
          let report = (state == "error" ? "Still failing. " : "") + String(detail.prefix(110))
          self.setWorking(false)
          self.resultFile.isHidden = false
          self.clickIcon(app.title, icon: NSWorkspace.shared.icon(forFile: app.url.path)) {
            [weak self] in
            guard let self, self.session == id else { return }
            let showFolder =
              kind != .text
              && [
                "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders",
                "com.todesktop.230313mzl4w4u92",
              ].contains(Bundle(url: app.url)?.bundleIdentifier ?? "")
            NSWorkspace.shared.open(
              showFolder ? [folder, output] : [output], withApplicationAt: app.url,
              configuration: .init()
            ) { [weak self] _, error in
              DispatchQueue.main.async {
                guard let self, self.session == id else { return }
                self.finishJob(
                  "Saved \(folder.lastPathComponent)/\(output.lastPathComponent). "
                    + (error == nil ? "" : "Open it with Show file. ") + report
                    + (attempt > 0 ? " Repairs: \(attempt)." : ""))
              }
            }
          }
        } catch { self.finishJob("Couldn’t save \(file). " + error.localizedDescription) }
      }
      switch kind {
      case .python: controller.checkOrbitPython(code, done: finish)
      case .html, .javascript:
        if let error = OrbitProject.webError(code, html: kind == .html) {
          finish("error", error)
        } else {
          finish(
            "passed",
            kind == .html ? "Markup and script syntax checked." : "JavaScript syntax checked.")
        }
      case .text: finish("passed", "Draft ready for review.")
      }
    }
    if let source, problem == nil {
      check(source)
      return
    }
    status.stringValue =
      problem == nil
      ? "Writing \(file) for \(app.title)…\n" + String(project.request.prefix(80))
      : "Repair \(attempt) of 2 · \(file)\n" + String((problem ?? "").suffix(100))
    var prompt = project.request
    if let problem, let source {
      prompt =
        "Fix the code for this request. Return only corrected code. No comments, diagnostic messages or previous attempts.\n"
        + prompt
        + "\nChecker diagnostic:\n" + problem + "\nPrevious file:\n" + source
    }
    controller.generateOrbit(project.system, prompt, tag: kind == .text ? nil : kind.rawValue) {
      [weak self] output in
      guard let self, self.session == id else { return }
      guard let output else {
        self.finishJob("Model busy, unavailable or response too long. Try a smaller task.")
        return
      }
      check(output)
    }
  }
}

// MARK: - In-app actions
extension Orbit {
  private func isWriting(_ text: String) -> Bool {
    text.range(
      of: #"(?i)\b(write|compose|draft|poem|essay|letter|likho|leekho|likh do|लिखो|कविता|निबंध)\b"#,
      options: .regularExpression) != nil
  }

  @objc private func insertDraft() {
    guard let text = retryText else { return }
    interact(.type(text))
  }

  private func performTask(_ task: String, app: NSRunningApplication, allowSequence: Bool = true, completed: (() -> Void)? = nil) {
    let target = app.localizedName ?? "App"
    let clean = task.trimmingCharacters(in: .whitespacesAndNewlines)
    let id = session
    if completed == nil, app.bundleIdentifier == "com.spotify.client", let request = OrbitSpotifyRequest.parse(clean) {
      spotifySearch(request, app: app)
      return
    }
    if OrbitCommand.codingEditor(target) || app.bundleIdentifier == "com.microsoft.VSCode",
      OrbitCommand.codingRequest(clean)
    {
      requestProject(
        app.bundleIdentifier == "com.microsoft.VSCode" ? "VS Code" : target, task: clean)
      return
    }
    let steps = OrbitFreefall.steps(clean)
    if allowSequence && steps.count > 1 {
      guard steps.count <= 5 else {
        finishJob("Orbit can handle five steps at a time. Split this request into shorter commands.")
        return
      }
      runSequence(steps, index: 0, app: app)
      return
    }

    let command = OrbitCommand.parse(clean)
    switch command {
    case .read, .explain, .inspect, .scroll, .highlight, .click:
      interact(command, completed: completed)
      return
    case .search(let query, let youtube):
      if [
        "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.brave.Browser",
        "com.microsoft.edgemac",
      ].contains(app.bundleIdentifier ?? "") {
        search(query, youtube: youtube, browser: app.bundleURL)
        return
      }
    case .type(let text) where completed != nil || !isWriting(clean):
      retryText = text
      retry.isHidden = false
      interact(.type(text), completed: completed)
      return
    default: break
    }
    if isWriting(clean) {
      continuous = false
      setWorking(true)
      status.stringValue = "Drafting text for " + target + "…"
      controller.generateOrbit(OrbitProject(clean, document: true).system, clean, maxBytes: 3500) {
        [weak self] answer in
        guard let self, self.session == id else { return }
        guard let answer else {
          self.finishJob("Model is busy or unavailable. Try again.")
          return
        }
        self.finishJob("Draft ready. Focus a text field in " + target + " and choose Insert draft.")
        self.retryText = answer
        self.retry.isHidden = false
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
          self.insertDraft()
        }
      }
      return
    }
    plan(task, app: app, completed: [], next: completed)
  }

  private func runSequence(_ tasks: [String], index: Int, app: NSRunningApplication) {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
      !app.isTerminated else {
      finishJob("The active app changed. Orbit stopped before step \(index + 1).")
      return
    }
    performTask(tasks[index], app: app, allowSequence: false) { [weak self] in
      guard let self else { return }
      let turn = self.session
      if index == tasks.count - 1 {
        self.finishJob("Completed \(tasks.count) steps in \(app.localizedName ?? "the app").")
        return
      }
      self.setWorking(true)
      self.status.stringValue = "Step \(index + 1) completed. Preparing step \(index + 2)…"
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
        guard let self, self.session == turn else { return }
        self.setWorking(false)
        self.runSequence(tasks, index: index + 1, app: app)
      }
    }
  }

  private func plan(_ task: String, app: NSRunningApplication, completed: [String], next: (() -> Void)?) {
    guard !app.isTerminated,
      NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else {
      finishJob("App changed. Task stopped.")
      return
    }
    guard AXIsProcessTrusted() else {
      setWorking(false)
      interact(.inspect)
      return
    }
    guard completed.count < 5 else {
      finishJob("Five steps completed. Check the app before continuing.")
      return
    }
    guard let main = NSScreen.screens.first else { return }
    let screen = NSScreen.screens.reduce(NSRect.null) { $0.union($1.frame) }
    let display = DisplayGeometry(
      id: 0, x: screen.minX, y: main.frame.maxY - screen.maxY, widthPt: screen.width,
      heightPt: screen.height, scale: 1)
    let mapping = Mapping(shotW: Int(screen.width), shotH: Int(screen.height), display: display)
    setWorking(true)
    let id = session
    let name = app.localizedName ?? "App"
    status.stringValue = "Reading controls in \(name)…"
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let entries = OrbitFreefall.elements(app, mapping: mapping)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.session == id else { return }
        guard !entries.isEmpty else {
          self.finishJob("\(name) shared no usable controls. Focus its window and retry.")
          return
        }
        let table = entries.map {
          "#\($0.info.n ?? 0) \($0.info.role) \(OrbitFreefall.name($0.info))"
        }.joined(separator: "\n")
        let prompt =
          "App: \(name)\nRequest: \(task)\nAlready performed: \(completed.joined(separator:", "))\nControls:\n"
          + table
        self.status.stringValue =
          "Planning step \(completed.count+1) in \(name)…\n" + String(task.prefix(85))
        self.controllerPlan(
          prompt: prompt, entries: entries, task: task, app: app, completed: completed, next: next)
      }
    }
  }

  private func controllerPlan(
    prompt: String, entries: [OrbitFreefall.Entry], task: String, app: NSRunningApplication,
    completed: [String], next: (() -> Void)?
  ) {
    let id = session
    let matching = OrbitFreefall.match(
      task,
      controls: entries.compactMap { item -> (Int, String)? in
        guard let n = item.info.n, !AXNode.textRoles.contains(item.info.role) else { return nil }
        return (n, OrbitFreefall.name(item.info))
      })
    let handle: (String?) -> Void = { [weak self] output in
      guard let self, self.session == id else { return }
      self.setWorking(false)
      guard let output else {
        self.finishJob("Model unavailable. Try again after the current reply.")
        return
      }
      let choice =
        matching ?? OrbitFreefall.decision(output, valid: Set(entries.compactMap { $0.info.n }))
      let number: Int
      let verb: String
      switch choice {
      case .done:
        self.finishJob(
          completed.isEmpty
            ? "No steps taken. Try naming the button or field."
            : "Completed \(completed.count) steps. Check the result in the app.")
        if !completed.isEmpty { next?() }
        return
      case .press(let n):
        number = n
        verb = "Click"
      case .focus(let n):
        number = n
        verb = "Focus"
      case .insert(let n, let text):
        number = n
        verb = "Insert “" + String(text.prefix(65)) + "” in"
      case .blocked:
        self.finishJob("No unique control for “" + String(task.prefix(72)) + "”. Choose Show controls to pick one.")
        return
      }
      guard let entry = entries.first(where: { $0.info.n == number }),
        OrbitFreefall.current(entry, app: app),
        let rect = bounds(entry.ref.element)
      else {
        self.finishJob("Control changed. Nothing clicked.")
        return
      }
      let label = OrbitFreefall.name(entry.info)
      let description = verb + " “" + label + "”"
      guard !completed.contains(description) else {
        self.finishJob("Already performed " + description + ". Check the result in the app.")
        return
      }
      if case .insert(_, let text) = choice {
        guard entry.ref.isText, task.localizedCaseInsensitiveContains(text),
          entry.ref.isSettable(kAXSelectedTextAttribute),
          (entry.ref.string(kAXSelectedTextAttribute) ?? "").isEmpty
        else {
          self.finishJob("Focus an empty field and dictate the exact text to insert.")
          return
        }
      }
      self.outline(entry.ref.element)
      self.propose(
        "Step \(completed.count+1) in \(app.localizedName ?? "App"). " + description + "?"
      ) { [weak self] in
        guard let self, OrbitFreefall.current(entry, app: app) else {
          self?.status.stringValue = "Target changed. Cancelled."
          return
        }
        self.move(CGPoint(x: rect.midX, y: rect.midY), click: true) { [weak self] in
          guard let self, OrbitFreefall.current(entry, app: app) else {
            self?.status.stringValue = "Target changed. Cancelled."
            return
          }
          let ok: Bool
          switch choice {
          case .press: ok = entry.ref.perform(kAXPressAction)
          case .focus: ok = entry.ref.set(kAXFocusedAttribute, kCFBooleanTrue)
          case .insert(_, let text):
            ok =
              (entry.ref.string(kAXSelectedTextAttribute) ?? "").isEmpty
              && entry.ref.set(kAXFocusedAttribute, kCFBooleanTrue)
              && entry.ref.set(kAXSelectedTextAttribute, text as CFString)
          default: ok = false
          }
          guard ok else {
            self.finishJob("The app declined this action.")
            return
          }
          if matching != nil {
            self.finishJob("Completed in " + (app.localizedName ?? "app") + ". " + description)
            next?()
            return
          }
          let turn = self.session
          self.setWorking(true)
          self.status.stringValue = "Checking the next step…"
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self, self.session == turn else { return }
            self.plan(task, app: app, completed: completed + [description], next: next)
          }
        }
      }
    }
    if matching != nil {
      handle("")
    } else {
      controller.generateOrbit(OrbitFreefall.instruction, prompt, maxBytes: 180, done: handle)
    }
  }
}


extension Orbit {
  private func spotifySearch(_ request: OrbitSpotifyRequest, app: NSRunningApplication) {
    let pid = app.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root, 0.18)

    func window() -> AXUIElement? {
      guard !app.isTerminated, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
      else { return nil }
      return attribute(root, kAXFocusedWindowAttribute) ?? attribute(root, kAXMainWindowAttribute)
    }

    func searchField() -> AXUIElement? {
      guard window() != nil, let field: AXUIElement = attribute(root, kAXFocusedUIElementAttribute),
        !isPrivate(field)
      else { return nil }
      let role: String = attribute(field, kAXRoleAttribute) ?? ""
      let hint: String = attribute(field, "AXPlaceholderValue") ?? ""
      let words = (label(field) + " " + hint).lowercased()
      guard [kAXComboBoxRole, kAXTextFieldRole].contains(role),
        words.contains("what do you want to play") || words.contains("search")
      else { return nil }
      return field
    }

    func key(_ code: CGKeyCode) {
      for pressed in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: pressed)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
      }
    }

    func findPlay(_ turn: UUID, attempts: Int = 12) {
      guard session == turn else { return }
      guard let w = window(), let field = searchField(),
        let actual: String = attribute(field, kAXValueAttribute),
        OrbitSpotifyRequest.key(actual) == OrbitSpotifyRequest.key(request.query)
      else {
        finishJob("Spotify changed focus or the query. Nothing played.")
        return
      }
      let hits = visibleElements(w).filter { item in
        let role: String = attribute(item, kAXRoleAttribute) ?? ""
        return role == kAXButtonRole && !isPrivate(item)
          && OrbitSpotifyRequest.isPlayLabel(label(item), for: request.query)
          && (attribute(item, kAXEnabledAttribute) ?? true)
          && bounds(item) != nil
      }
      if hits.count == 1, let hit = hits.first {
        let title = label(hit)
        setWorking(false)
        outline(hit)
        propose("Play “" + request.query + "” in Spotify?") { [weak self] in
          guard let self, let current = window(), CFEqual(current, w), !isPrivate(hit),
            label(hit) == title, (attribute(hit, kAXEnabledAttribute) ?? true)
          else {
            self?.finishJob("Spotify’s result changed. Nothing played.")
            return
          }
          // Re-resolve the control within the current window before using it.
          guard visibleElements(current).contains(where: { CFEqual($0, hit) }),
            let currentField = searchField(),
            let actual: String = attribute(currentField, kAXValueAttribute),
            OrbitSpotifyRequest.key(actual) == OrbitSpotifyRequest.key(request.query)
          else {
            self.finishJob("Spotify’s result changed. Nothing played.")
            return
          }
          let result = AXUIElementPerformAction(hit, kAXPressAction as CFString)
          self.finishJob(result == .success
            ? "Pressed Play for “" + request.query + "” in Spotify."
            : "Spotify declined Play. Choose the result in Spotify to continue.")
        }
        return
      }
      if hits.count > 1 {
        finishJob("Several exact Spotify results. Choose the version you want in Spotify.")
        return
      }
      guard attempts > 0 else {
        finishJob("Search is ready for “" + request.query + "”. No exact Play button was found.")
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
        guard let self, self.session == turn else { return }
        findPlay(turn, attempts: attempts - 1)
      }
    }

    func insertQuery(_ turn: UUID, attempts: Int = 14) {
      guard session == turn else { return }
      guard let w = window() else {
        finishJob("Spotify lost focus. Nothing typed.")
        return
      }
      if let field = searchField() {
        let board = NSPasteboard.general
        let previous = (board.pasteboardItems ?? []).map { item in
          item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
        func restore(_ stamp: Int) {
          // Do not overwrite anything copied by the person during the operation.
          guard board.changeCount == stamp else { return }
          let items = previous.map { pairs -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in pairs { item.setData(data, forType: type) }
            return item
          }
          board.clearContents()
          if !items.isEmpty { board.writeObjects(items) }
        }

        board.clearContents()
        guard board.setString(request.query, forType: .string) else {
          restore(board.changeCount)
          finishJob("Could not prepare the Spotify search text.")
          return
        }
        let stamp = board.changeCount
        func targetIsCurrent() -> Bool {
          guard let current = window(), CFEqual(w, current), let box = searchField()
          else { return false }
          return CFEqual(box, field)
        }

        func verifyPaste(_ remaining: Int) {
          guard session == turn else { restore(stamp); return }
          guard targetIsCurrent() else {
            restore(stamp)
            finishJob("Spotify changed focus. Nothing played.")
            return
          }
          if let actual: String = attribute(field, kAXValueAttribute),
            OrbitSpotifyRequest.key(actual) == OrbitSpotifyRequest.key(request.query)
          {
            restore(stamp)
            if request.play {
              status.stringValue = "Looking for “" + request.query + "” in Spotify…"
              findPlay(turn)
            } else {
              finishJob("Searched Spotify for “" + request.query + "”.")
            }
          } else if remaining == 0 || board.changeCount != stamp {
            restore(stamp)
            finishJob("Spotify did not show the query. Nothing played.")
          } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
              verifyPaste(remaining - 1)
            }
          }
        }
        key(0) // Command-A while Spotify's confirmed search field is focused.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
          guard let self, self.session == turn else { restore(stamp); return }
          guard board.changeCount == stamp, board.string(forType: .string) == request.query,
            targetIsCurrent()
          else {
            restore(stamp)
            self.finishJob("Spotify focus or clipboard changed. Nothing pasted.")
            return
          }
          key(9) // Command-V triggers Spotify's actual text input handler.
          verifyPaste(22)
        }
        return
      }
      guard attempts > 0 else {
        finishJob("Spotify’s search field didn’t focus. Nothing typed.")
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
        guard let self, self.session == turn else { return }
        insertQuery(turn, attempts: attempts - 1)
      }
    }

    guard AXIsProcessTrusted() else {
      status.stringValue = "Allow Saryu AI in Accessibility, then retry the Spotify command."
      return
    }
    let initial = session
    func prepare(_ attempts: Int = 16) {
      guard session == initial else { return }
      if let w = window(), let search = visibleElements(w).first(where: {
        let role: String = attribute($0, kAXRoleAttribute) ?? ""
        return role == kAXButtonRole && OrbitSpotifyRequest.key(label($0)) == "search"
          && !isPrivate($0)
      }) {
        setWorking(false)
        outline(search)
        propose("Search Spotify for “" + request.query + "”?") { [weak self] in
          guard let self else { return }
          guard let current = window(), CFEqual(w, current), !isPrivate(search),
            OrbitSpotifyRequest.key(label(search)) == "search",
            visibleElements(current).contains(where: { CFEqual($0, search) }),
            AXUIElementPerformAction(search, kAXPressAction as CFString) == .success
          else {
            self.finishJob("Spotify’s Search control changed. Nothing typed.")
            return
          }
          self.setWorking(true)
          insertQuery(self.session)
        }
        return
      }
      guard attempts > 0 else {
        finishJob("Spotify’s Search button wasn’t available. Open its window and retry.")
        return
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
        guard let self, self.session == initial else { return }
        prepare(attempts - 1)
      }
    }
    continuous = false
    setWorking(true)
    status.stringValue = "Waiting for Spotify’s Search button…"
    prepare()
  }
}
