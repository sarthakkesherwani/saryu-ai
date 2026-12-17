import Cocoa
import WebKit

/// HTML games get a fresh render process and data store, with no chat bridge.
/// The preview window is owned by the app controller. Closing it releases the game.
final class GamePreview: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
  private var window: NSWindow?
  private var game: WKWebView?
  private var source = ""
  private var initialPage = false
  private let stage = NSView()
  private let status = NSTextField(labelWithString: "")
  private let stopButton = NSButton(title: "Stop", target: nil, action: nil)
  private let restartButton = NSButton(title: "Restart", target: nil, action: nil)

  func show(_ html: String) {
    guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    source = html
    if window == nil { buildWindow() }
    window?.makeKeyAndOrderFront(nil)
    restart()
  }

  private func buildWindow() {
    let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1120, height: 800)
    let size = NSSize(width: min(screen.width - 48, 960), height: min(screen.height - 64, 740))
    let w = NSWindow(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.titled, .closable, .resizable, .miniaturizable],
      backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.title = "Game preview · Saryu AI"
    w.minSize = NSSize(width: 440, height: 320)
    w.delegate = self
    w.center()
    window = w
    guard let content = w.contentView else { return }
    let icon = NSImageView(
      image: NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: "Game")!)
    icon.contentTintColor = NSColor(srgbRed: 0.43, green: 0.34, blue: 0.87, alpha: 1)
    let label = NSTextField(labelWithString: "Offline preview")
    label.font = .systemFont(ofSize: 13, weight: .semibold)
    for button in [restartButton, stopButton] {
      button.bezelStyle = .rounded
      button.imagePosition = .imageLeading
      button.target = self
    }
    restartButton.action = #selector(restart)
    restartButton.image = NSImage(
      systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
    restartButton.keyEquivalent = "r"
    restartButton.toolTip = "Restart this game (⌘R)"
    stopButton.action = #selector(stop)
    stopButton.image = NSImage(systemSymbolName: "stop.fill", accessibilityDescription: nil)
    let bar = NSStackView(views: [icon, label, NSView(), restartButton, stopButton])
    bar.orientation = .horizontal
    bar.spacing = 9
    let separator = NSBox()
    separator.boxType = .separator
    status.textColor = .secondaryLabelColor
    status.font = .systemFont(ofSize: 15, weight: .medium)
    status.alignment = .center
    for view in [bar, separator, stage] {
      view.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(view)
    }
    status.translatesAutoresizingMaskIntoConstraints = false
    stage.addSubview(status)
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 23),
      icon.heightAnchor.constraint(equalToConstant: 20),
      bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
      bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
      bar.topAnchor.constraint(equalTo: content.topAnchor),
      bar.heightAnchor.constraint(equalToConstant: 47),
      separator.topAnchor.constraint(equalTo: bar.bottomAnchor),
      separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      stage.topAnchor.constraint(equalTo: separator.bottomAnchor),
      stage.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      stage.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      stage.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      status.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
      status.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
    ])
    content.layoutSubtreeIfNeeded()
  }

  private func unload(_ text: String) {
    game?.stopLoading()
    game?.navigationDelegate = nil
    game?.uiDelegate = nil
    game?.removeFromSuperview()
    game = nil
    status.stringValue = text
    stopButton.isEnabled = false
  }

  @objc private func stop() {
    unload("Game stopped. Choose Restart to play again.")
  }

  @objc private func restart() {
    unload("Starting game…")
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.allowsAirPlayForMediaPlayback = false
    config.preferences.javaScriptCanOpenWindowsAutomatically = false
    config.userContentController = WKUserContentController()
    // CSP covers fetch, resources and WebSockets. Disable peer connections too.
    config.userContentController.addUserScript(
      WKUserScript(
        source: """
          for (const p of ['RTCPeerConnection','webkitRTCPeerConnection','RTCIceGatherer']) {
             try { Object.defineProperty(globalThis,p,{value:undefined,configurable:false,writable:false}) } catch (_) {}
          }
          if (window !== window.top) {
              const report = (message) => {
                  const display = () => {
                      if (!document.body || document.getElementById("saryu-game-error")) return
                      const box = document.createElement("aside")
                      box.id = "saryu-game-error"
                      box.style.cssText = "position:fixed;bottom:16px;left:16px;right:16px;z-index:2147483647;background:#fff1f0;color:#761c31;font:14px/1.55 -apple-system,sans-serif;border:1px solid #ecbcc4;border-radius:12px;padding:13px 16px;box-shadow:0 2px 16px #0002;overflow-wrap:anywhere;text-align:left;user-select:text;-webkit-user-select:text"
                      const close = document.createElement("button")
                      close.style.cssText = "all:initial;float:right;cursor:pointer;padding:0 6px;color:inherit;font:17px -apple-system,sans-serif"
                      close.textContent = "×"
                      close.title = "Dismiss"
                      close.onclick = () => box.remove()
                      const title = document.createElement("strong")
                      title.textContent = "Game error"
                      box.append(close,title,document.createElement("br"),String(message).slice(0,320))
                      document.body.append(box)
                  }
                  if (document.readyState === "loading") window.addEventListener("DOMContentLoaded",display,{once:true})
                  else display()
              }
              window.addEventListener("error",e=>{
                  if (e.message) report(e.message + (e.lineno ? " (line " + e.lineno + ")" : ""))
              })
              window.addEventListener("unhandledrejection",e=>report(e.reason?.message || String(e.reason)))
          }
          """, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    let web = GameSurface(frame: stage.bounds, configuration: config)
    web.autoresizingMask = [.width, .height]
    web.navigationDelegate = self
    web.uiDelegate = self
    web.allowsLinkPreview = false
    game = web
    stage.addSubview(web)
    stopButton.isEnabled = true
    initialPage = true
    web.loadHTMLString(Self.page(source), baseURL: nil)
    window?.makeFirstResponder(web)
  }

  private static func page(_ html: String) -> String {
    // The iframe's origin is opaque. Markup stays inside the srcdoc attribute.
    let escaped = html.replacingOccurrences(of: "&", with: "&amp;")
      .replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "<", with: "&lt;")
      .replacingOccurrences(of: ">", with: "&gt;")
    return """
      <!doctype html><html><head><meta charset="utf-8">
      <meta http-equiv="x-dns-prefetch-control" content="off">
      <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; media-src data: blob:; font-src data:; connect-src 'none'; frame-src about:; object-src 'none'; worker-src 'none'; form-action 'none'; base-uri 'none'">
      <style>html,body,iframe{display:block;width:100%;height:100%;margin:0;border:0;overflow:hidden;background:white}</style></head>
      <body><iframe id="stage" title="Game" sandbox="allow-scripts" referrerpolicy="no-referrer"
          allow="camera 'none'; microphone 'none'; geolocation 'none'; payment 'none'; clipboard-read 'none'; clipboard-write 'none'"
          srcdoc="\(escaped)"></iframe></body></html>
      """
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard webView === game, let target = action.targetFrame, let url = action.request.url else {
      decisionHandler(.cancel)
      return
    }
    if target.isMainFrame && initialPage && url.absoluteString == "about:blank" {
      initialPage = false
      decisionHandler(.allow)
    } else if !target.isMainFrame && action.sourceFrame.isMainFrame
      && url.absoluteString == "about:srcdoc"
    {
      decisionHandler(.allow)
    } else {
      decisionHandler(.cancel)
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    guard webView === game else { return }
    window?.makeFirstResponder(webView)
    webView.evaluateJavaScript("document.getElementById('stage')?.focus()", completionHandler: nil)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    if webView === game { unload("Preview interrupted. Choose Restart to try again.") }
  }

  func webView(
    _ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
    initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void
  ) {
    completionHandler(nil)
  }

  func webView(
    _ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
    initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
    decisionHandler: @escaping (WKPermissionDecision) -> Void
  ) {
    decisionHandler(.deny)
  }

  func webView(
    _ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin,
    initiatedByFrame frame: WKFrameInfo, decisionHandler: @escaping (WKPermissionDecision) -> Void
  ) {
    decisionHandler(.deny)
  }

  func windowWillClose(_ notification: Notification) {
    unload("")
    source = ""
    // Reuse the native window and layout when the next game is opened.
  }
}

private final class GameSurface: WKWebView {
  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
    menu.removeAllItems()
  }
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { [] }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { false }
}
