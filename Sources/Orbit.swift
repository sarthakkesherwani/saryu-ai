import ApplicationServices
import Cocoa
import UniformTypeIdentifiers

private final class OrbitPanel: NSPanel {
  override var canBecomeKey: Bool { true }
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
  private let status = NSTextField(wrappingLabelWithString: "")
  private let mic = NSButton()
  private let go = NSButton()
  private var hint: NSWindow?
  private var session = UUID()
  private var listening = false
  private var pending: (() -> Void)?
  private var expiry: Timer?
  private let pointer = OrbitPointer()
  private let destination = NSButton()
  private let handsFree = NSButton(checkboxWithTitle: "Keep listening", target: nil, action: nil)
  private let language = NSPopUpButton()
  private let micState = NSTextField(labelWithString: "Ready")
  private var launchAction: (() -> Void)?
  private var resume: Timer?
  private var continuous = false
  private var moving = false
  private let help =
    "Try “Calculator kholo”, “Open Spotify”, “Show controls”, “Click Reload”, “Type hello” or “Scroll down”. Move your mouse to interrupt."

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
    let options = NSStackView(views: [language, handsFree, spacer, micState, choose])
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

  func show(language code: String) {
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

  private func clearPending() {
    expiry?.invalidate()
    pending = nil
    go.title = "Run"
    pointer.cancel()
    moving = false
    destination.isHidden = true
    launchAction = nil
    hint?.orderOut(nil)
    hint = nil
  }

  @objc private func stop() {
    session = UUID()
    continuous = false
    resume?.invalidate()
    clearPending()
    voice.cancel()
    setListening(false)
    input.stringValue = ""
    status.stringValue = "Stopped. Type help for commands."
  }

  func controlTextDidChange(_ notification: Notification) {
    guard !listening else { return }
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
    guard continuous && !listening && !moving && panel.isVisible else { return }
    resume = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: false) { [weak self] _ in
      guard let self, self.continuous, !self.listening, !self.moving, self.panel.isVisible else {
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
    if moving { return }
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
    expiry = Timer.scheduledTimer(withTimeInterval: 18, repeats: false) { [weak self] _ in
      self?.clearPending()
      self?.status.stringValue = "Confirmation expired."
    }
  }

  @objc private func runButton() {
    if pending != nil && input.stringValue.isEmpty { input.stringValue = "Confirm" }
    run()
  }

  @objc private func run() {
    guard !listening, !moving else { return }
    guard !input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    voice.stopReading()
    let raw = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    input.stringValue = ""
    let command = OrbitCommand.parse(raw)
    session = UUID()
    defer { nextTurn() }
    if let action = pending, command == .confirm {
      clearPending()
      action()
      return
    }
    clearPending()
    if command == .unknown {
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
    case .then(let app, let next): launch(app, next: next)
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
    guard let target = dockItem(for: app.url), let rect = bounds(target) else {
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

  private func interact(_ command: OrbitCommand) {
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
    guard let window: AXUIElement = attribute(root, kAXFocusedWindowAttribute) else {
      status.stringValue = "No accessible window in " + name
      return
    }
    func sameWindow() -> Bool {
      guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
        let current: AXUIElement = attribute(root, kAXFocusedWindowAttribute)
      else { return false }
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
          self.status.stringValue =
            result == .success ? "Text inserted." : "The app declined the edit."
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
      let query: String
      switch command {
      case .click(let q), .highlight(let q): query = q
      default:
        status.stringValue =
          controls.isEmpty
          ? "No named controls found in " + name
          : name + "  ·  " + controls.prefix(12).map { $0.0 }.joined(separator: "  ·  ")
        return
      }
      var matches = controls.filter { $0.0.caseInsensitiveCompare(query) == .orderedSame }
      if matches.isEmpty {
        matches = controls.filter { $0.0.localizedCaseInsensitiveContains(query) }
      }
      guard matches.count == 1, let (title, target) = matches.first, sameWindow() else {
        status.stringValue =
          matches.count > 1
          ? "Several matches. Use a more specific name." : "No matching control. Try Show controls."
        return
      }
      outline(target)
      if case .click = command {
        propose("Click “" + title + "” in " + name + "?") { [weak self] in
          guard let self else { return }
          guard sameWindow(), label(target) == title, !isPrivate(target),
            let owner: AXUIElement = attribute(target, kAXWindowAttribute), CFEqual(owner, window),
            attribute(target, kAXEnabledAttribute) ?? false
          else {
            self.status.stringValue = "The control changed or is disabled. Ask again."
            return
          }
          guard let rect = bounds(target) else {
            self.status.stringValue = "The control is no longer visible."
            return
          }
          self.move(CGPoint(x: rect.midX, y: rect.midY), click: true) { [weak self] in
            guard let self else { return }
            guard sameWindow(), label(target) == title, bounds(target) == rect, !isPrivate(target),
              attribute(target, kAXEnabledAttribute) ?? false
            else {
              self.status.stringValue = "Target changed. Click cancelled."
              return
            }
            let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
            self.status.stringValue =
              result == .success ? "Pressed " + title : "This control does not accept clicks."
          }
        }
      } else {
        if let rect = bounds(target) { move(CGPoint(x: rect.midX, y: rect.midY)) }
        status.stringValue = "Highlighted " + title
      }
    default: break
    }
  }
}
