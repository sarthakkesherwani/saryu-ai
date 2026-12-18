import AppKit

@main
struct OrbitAppsTests {
  static func main() {
    let apps = [
      "Google Chrome", "WhatsApp", "Spotify", "TextEdit", "Adobe Photoshop 2026",
      "Visual Studio Code",
      "Notes", "Numbers Creator Studio", "Pages Creator Studio", "Saryu AI", "Safari", "Calculator",
      "ChatGPT",
      "Antigravity", "Antigravity IDE",
    ].map { OrbitApps.App(URL(fileURLWithPath: "/Applications/" + $0 + ".app"), display: $0) }
    let cases = [
      ("chrome", "Google Chrome"), ("Photoshop", "Adobe Photoshop 2026"),
      ("VS Code", "Visual Studio Code"),
      ("Chat GPT", "ChatGPT"), ("whats app", "WhatsApp"), ("Text Edit", "TextEdit"),
      ("Pages", "Pages Creator Studio"),
      ("Numbers", "Numbers Creator Studio"), ("कैलकुलेटर", "Calculator"), ("सफारी", "Safari"),
      ("Spotify", "Spotify"),
      ("Antigravity", "Antigravity"), ("Saryu", "Saryu AI"),
    ]
    for (phrase, expected) in cases {
      guard case .found(let app) = OrbitApps.resolve(phrase, in: apps), app.title == expected else {
        fatalError("Unmatched name: " + phrase)
      }
    }
    guard case .ambiguous = OrbitApps.resolve("anti", in: apps),
      case .missing = OrbitApps.resolve("made up name", in: apps),
      case .missing = OrbitApps.resolve("/bin/zsh", in: apps)
    else { fatalError("Unsafe match") }
    print("Passed \(cases.count + 3) app resolution checks.")
    let local = OrbitApps.installed()
    var failures = [String]()
    for app in local {
      switch OrbitApps.resolve(app.title, in: local) {
      case .found(let resolved) where resolved.url == app.url: break
      case .ambiguous: break
      default: failures.append(app.title)
      }
    }
    print("Checked \(local.count) installed apps. Unresolved names: \(failures)")
    precondition(failures.isEmpty)
  }
}
