import ApplicationServices
import Cocoa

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
    contentRect: NSRect(x: 0, y: 0, width: 510, height: 174),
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
  private let help =
    "Try “Open Safari”, “Show controls”, “Highlight Reload”, “Click Reload”, “Scroll down”, “Type hello”, “Read selection” or “Explain selection”."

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
    input.placeholderString = "Speak or type in English"
    input.bezelStyle = .roundedBezel
    input.controlSize = .large
    input.target = self
    input.action = #selector(run)
    input.delegate = self
    input.setAccessibilityLabel("Orbit command")
    mic.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Listen")
    mic.target = self
    mic.action = #selector(listen)
    mic.bezelStyle = .rounded
    mic.toolTip = "Speak one command"
    go.title = "Run"
    go.target = self
    go.action = #selector(run)
    go.bezelStyle = .rounded
    let cancel = NSButton(title: "Stop", target: self, action: #selector(stop))
    cancel.keyEquivalent = "\u{1b}"
    let row = NSStackView(views: [input, mic, go, cancel])
    row.spacing = 6
    row.alignment = .centerY
    status.font = .systemFont(ofSize: 13)
    status.maximumNumberOfLines = 4
    status.preferredMaxLayoutWidth = 474
    status.lineBreakMode = .byWordWrapping
    status.setAccessibilityLabel("Orbit status")
    for view in [row, status] {
      view.translatesAutoresizingMaskIntoConstraints = false
      background.addSubview(view)
      view.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18).isActive = true
      view.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18).isActive =
        true
    }
    input.setContentHuggingPriority(.defaultLow, for: .horizontal)
    input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    row.topAnchor.constraint(equalTo: background.topAnchor, constant: 40).isActive = true
    status.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 12).isActive = true
    status.bottomAnchor.constraint(lessThanOrEqualTo: background.bottomAnchor, constant: -12)
      .isActive = true
  }

  func show() {
    stop()
    if !panel.isVisible, let frame = NSScreen.main?.visibleFrame {
      panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 38))
    }
    status.stringValue = "Switch to the app you want to use. " + help
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(input)
  }
  func windowWillClose(_ notification: Notification) { stop() }
  func close() { panel.close() }

  private func clearPending() {
    expiry?.invalidate()
    pending = nil
    go.title = "Run"
    hint?.orderOut(nil)
    hint = nil
  }

  @objc private func stop() {
    session = UUID()
    clearPending()
    voice.cancel()
    setListening(false)
    input.stringValue = ""
    status.stringValue = "Stopped. Type help for commands."
  }

  func controlTextDidChange(_ notification: Notification) { clearPending() }

  private func setListening(_ on: Bool) {
    listening = on
    input.isEditable = !on
    go.isEnabled = !on
    mic.image = NSImage(
      systemSymbolName: on ? "stop.fill" : "mic",
      accessibilityDescription: on ? "Finish listening" : "Listen")
  }

  @objc private func listen() {
    if listening {
      voice.finish()
      return
    }
    input.stringValue = ""
    setListening(true)
    voice.listen("en-IN") { [weak self] state, text in
      guard let self else { return }
      switch state {
      case "starting", "listening": self.status.stringValue = text
      case "partial": self.input.stringValue = text
      case "final":
        self.setListening(false)
        self.input.stringValue = text
        self.run()
      default:
        self.setListening(false)
        if state == "error" { self.status.stringValue = text }
      }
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

  @objc private func run() {
    guard !listening else { return }
    voice.stopReading()
    let raw = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    input.stringValue = ""
    let command = OrbitCommand.parse(raw)
    if let action = pending, raw.isEmpty || command == .confirm {
      clearPending()
      action()
      return
    }
    clearPending()
    switch command {
    case .stop, .cancel: stop()
    case .help, .unknown: status.stringValue = help
    case .confirm: status.stringValue = "No action waiting for confirmation."
    case .open(let app): launch(app)
    case .study: onDraft("Study", "")
    case .code: onDraft("Code", "")
    case .editor: onDraft("Editor", "")
    default: interact(command)
    }
  }

  private func launch(_ name: String) {
    let apps = [
      "safari": "com.apple.Safari", "notes": "com.apple.Notes", "finder": "com.apple.finder",
      "calculator": "com.apple.calculator", "textedit": "com.apple.TextEdit",
      "calendar": "com.apple.iCal",
      "pages": "com.apple.iWork.Pages", "music": "com.apple.Music", "chrome": "com.google.Chrome",
    ]
    if let running = NSWorkspace.shared.runningApplications.first(where: {
      $0.activationPolicy == .regular
        && $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
    }) {
      running.activate(options: [])
      status.stringValue = "Switched to " + name
      return
    }
    guard let id = apps[name.lowercased()],
      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    else {
      status.stringValue = "Open that app first, then switch to it by name."
      return
    }
    let idNow = session
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] _, error in
      DispatchQueue.main.async {
        guard self?.session == idNow else { return }
        self?.status.stringValue = error == nil ? "Opened " + name : "Couldn’t open " + name
      }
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
      for item in visibleElements(window) {
        let role: String = attribute(item, kAXRoleAttribute) ?? ""
        guard roles.contains(role), let rect = bounds(item), let frame = bounds(window),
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
          let result = AXUIElementPerformAction(target, kAXPressAction as CFString)
          self.status.stringValue =
            result == .success ? "Pressed " + title : "This control does not accept clicks."
        }
      } else {
        status.stringValue = "Highlighted " + title
      }
    default: break
    }
  }
}
