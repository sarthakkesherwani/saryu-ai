import AppKit

/// Resolve application bundles by display name, filename and common speech variants.
/// The command is never treated as a path, shell argument or arbitrary URL.
struct OrbitApps {
  struct App {
    let url: URL
    let title: String
    let names: Set<String>
    init(_ url: URL, display: String? = nil) {
      self.url = url
      let file = url.deletingPathExtension().lastPathComponent
      let title =
        display
        ?? FileManager.default.displayName(atPath: url.path).replacingOccurrences(
          of: #"(?i)\.app$"#, with: "", options: .regularExpression)
      self.title = title
      names = Set([file, title].map(OrbitApps.key))
    }
  }

  enum Match {
    case found(App)
    case ambiguous([String])
    case missing
  }

  static func key(_ name: String) -> String {
    name.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")
    )
    .lowercased().filter { $0.isLetter || $0.isNumber }
  }

  static let aliases = [
    "chrome": "Google Chrome", "vs code": "Visual Studio Code", "vscode": "Visual Studio Code",
    "visual studio": "Visual Studio Code", "brave": "Brave Browser", "apple music": "Music",
    "preferences": "System Settings", "system preferences": "System Settings",
    "photoshop": "Adobe Photoshop", "saryu": "Saryu AI", "safari browser": "Safari",
    "whats up": "WhatsApp", "what's app": "WhatsApp", "chat gpt app": "ChatGPT",
    "सफारी": "Safari", "सफ़ारी": "Safari", "क्रोम": "Google Chrome", "गूगल क्रोम": "Google Chrome",
    "कैलकुलेटर": "Calculator", "नोट्स": "Notes", "व्हाट्सएप": "WhatsApp", "वाट्सएप": "WhatsApp",
    "व्हाट्सऐप": "WhatsApp", "फाइंडर": "Finder", "फाइंडर ऐप": "Finder", "चैट जीपीटी": "ChatGPT",
    "स्पॉटिफाई": "Spotify", "सिस्टम सेटिंग्स": "System Settings", "टेक्स्ट एडिट": "TextEdit",
    "फोटो": "Photos", "मैप्स": "Maps", "कैलेंडर": "Calendar", "मेल": "Mail", "एक्सकोड": "Xcode",
  ]

  static func installed() -> [App] {
    let fm = FileManager.default
    var seen = Set<String>()
    var apps = [App]()
    func add(_ url: URL, _ title: String? = nil) {
      guard url.pathExtension.lowercased() == "app",
        seen.insert(url.resolvingSymlinksInPath().path).inserted
      else { return }
      apps.append(App(url, display: title))
    }
    let roots = [
      "/Applications", "/System/Applications", "/System/Library/CoreServices/Applications",
      fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path,
    ]
    for path in roots {
      guard
        let contents = fm.enumerator(
          at: URL(fileURLWithPath: path),
          includingPropertiesForKeys: [.isDirectoryKey],
          options: [.skipsHiddenFiles, .skipsPackageDescendants])
      else { continue }
      for case let url as URL in contents {
        if url.pathExtension.lowercased() == "app" {
          add(url)
          contents.skipDescendants()
        } else if contents.level >= 4 {
          contents.skipDescendants()
        }
      }
    }
    add(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
      if let url = app.bundleURL { add(url, app.localizedName) }
    }
    for path in UserDefaults.standard.stringArray(forKey: "OrbitChosenApps") ?? []
    where fm.fileExists(atPath: path) {
      add(URL(fileURLWithPath: path))
    }
    return apps
  }

  static func resolve(_ input: String, in apps: [App]) -> Match {
    let raw = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let term =
      aliases[raw]
      ?? raw.replacingOccurrences(
        of: #" (?:app|application|ऐप)$"#, with: "", options: .regularExpression)
    let needle = key(aliases[term] ?? term)
    guard !needle.isEmpty else { return .missing }
    for exact in [true, false] {
      let hits = apps.filter { app in
        app.names.contains { exact ? $0 == needle : needle.count >= 3 && $0.hasPrefix(needle) }
      }
      if hits.count == 1 { return .found(hits[0]) }
      if hits.count > 1 { return .ambiguous(hits.prefix(4).map(\.title)) }
    }
    return .missing
  }
}
