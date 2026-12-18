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
      ("Calculator kholo", .open("Calculator")), ("please open Spotify", .open("Spotify")),
      ("Orbit, WhatsApp khol do", .open("WhatsApp")), ("सफारी खोलो", .open("सफारी")),
      ("क्रोम खोल दो", .open("क्रोम")), ("Chrome ko open karo", .open("Chrome")),
      ("Click on the New Tab", .click("New Tab")), ("Reload pe click karo", .click("Reload")),
      ("Open Safari and show controls", .then("Safari", .inspect)),
      ("Open Safari and search for planets", .then("Safari", .search("planets", youtube: false))),
      ("Safari kholo aur YouTube kholo", .then("Safari", .open("YouTube"))),
      ("Open TextEdit and type Good morning", .then("TextEdit", .type("Good morning"))),
      ("neeche scroll karo", .scroll(true)), ("ऊपर स्क्रॉल करो", .scroll(false)),
      ("Type open Spotify and click play", .type("open Spotify and click play")),
      ("Google Chrome open kar do", .open("Google Chrome")),
      ("YouTube pe maths search karo", .search("maths", youtube: true)),
      ("search for algebra on YouTube", .search("algebra", youtube: true)),
      ("Open history", .history),
      ("ask Saryu why is the sky blue?", .ask("why is the sky blue?")),
      ("open Safari and delete everything", .unknown), ("stop listening", .stop),
      ("Open Spotify and confirm", .unknown), ("code kholo", .code),
      ("vs code me python calculator banao", .then("vs code", .task("python calculator banao"))),
      ("VSCode me ye code leekho", .then("VSCode", .task("ye code leekho"))),
      ("वी एस कोड में गेम बनाओ", .then("वी एस कोड", .task("गेम बनाओ"))),
      ("Open VS Code and write a Python clock", .then("VS Code", .task("write a Python clock"))),
      ("Write a calculator in VS Code", .then("VS Code", .task("Write a calculator"))),
      ("In Notes create a new note", .then("Notes", .task("create a new note"))),
      ("TextEdit mein poem likho", .then("TextEdit", .task("poem likho"))),
      ("In Google Chrome click Reload", .then("Google Chrome", .task("click Reload"))),
      ("Open Notes and create a new note", .then("Notes", .task("create a new note"))),
      ("Safari me gravity search karo", .then("Safari", .task("gravity search karo"))),
      ("Spotify me play music", .then("Spotify", .task("play music"))),
      ("type", .unknown), ("", .unknown), ("delete all", .unknown),
      ("type " + String(repeating: "x", count: 1501), .unknown),
    ]
    for (text, expected) in cases {
      precondition(OrbitCommand.parse(text) == expected, "Unexpected parse: " + text)
    }
    print("Passed \(cases.count) Orbit command checks.")
  }
}
