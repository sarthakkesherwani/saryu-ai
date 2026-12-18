import Foundation

@main
struct OrbitTests {
  static func main() {
    let cases: [(String, OrbitCommand)] = [
      ("Open Safari.", .open("Safari")), ("show controls", .inspect),
      ("What’s on screen?", .inspect), (" Scroll Down ", .scroll(true)),
      ("Scroll up", .scroll(false)), ("Type Good Morning!", .type("Good Morning!")),
      ("Click New Tab", .click("New Tab")), ("Highlight a button", .highlight("a button")),
      ("Read this", .read), ("Explain selection", .explain), ("Stop", .stop),
      ("Confirm", .confirm), ("Cancel", .cancel), ("Open editor", .editor),
      ("type", .unknown), ("", .unknown), ("delete all", .unknown),
      ("type " + String(repeating: "x", count: 1501), .unknown),
    ]
    for (text, expected) in cases {
      precondition(OrbitCommand.parse(text) == expected, "Unexpected parse: " + text)
    }
    print("Passed \(cases.count) Orbit command checks.")
  }
}
