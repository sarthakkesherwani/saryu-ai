import Foundation
import FreefallCore

@main
struct OrbitProjectTests {
  static func main() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let p = OrbitProject("make a python calculator")
    precondition(p.kind == .python)
    let folder = try OrbitProject.createFolder(in: temp, name: p.name)
    let folder2 = try OrbitProject.createFolder(in: temp, name: p.name)
    precondition(folder != folder2)
    let file = try p.save("print(1)", in: folder)
    let second = try p.save("print(2)", in: folder)
    precondition(file != second)
    let first = try String(contentsOf: file, encoding: .utf8)
    precondition(first == "print(1)\n")
    precondition(OrbitProject("html game").kind == .html)
    precondition(OrbitProject("write javascript").kind == .javascript)
    precondition(OrbitProject.webError("let x = 1;", html: false) == nil)
    precondition(OrbitProject.webError("let x = ;", html: false) != nil)
    precondition(OrbitProject.webError("<script>console.log(</script>", html: true) != nil)
    precondition(
      OrbitProject.webError("<h1>Test</h1><script>let x = 1</script>", html: true) == nil)
    precondition(OrbitFreefall.decision("click #4", valid: [4]) == .press(4))
    precondition(OrbitFreefall.decision("type #3 \"Hi\"", valid: [3]) == .insert(3, "Hi"))
    precondition(OrbitFreefall.decision("click #9", valid: [4]) == .blocked)
    precondition(OrbitFreefall.decision("click 123 234", valid: [4]) == .blocked)
    precondition(OrbitFreefall.decision("press cmd+q", valid: [4]) == .blocked)
    precondition(OrbitFreefall.decision("open \"Safari\"", valid: [4]) == .blocked)
    precondition(
      OrbitFreefall.match("create a new note", controls: [(1, "Share"), (3, "New Note")])
        == .press(3))
    precondition(
      OrbitFreefall.match("display the history panel", controls: [(2, "Show History")]) == .press(2)
    )
    precondition(
      OrbitFreefall.match("show history", controls: [(1, "History"), (2, "History")]) == .blocked)
    precondition(
      OrbitFreefall.steps("create a new note and type Good morning") == [
        "create a new note", "type Good morning",
      ])
    precondition(OrbitFreefall.steps("type read and click next") == ["type read and click next"])
    precondition(OrbitFreefall.decision("#3", valid: [3]) == .press(3))
    precondition(
      OrbitFreefall.steps("click New Note then click Body then type Here and now")
        == ["click New Note", "click Body", "type Here and now"])
    print("Passed 23 project and Freefall checks.")
  }
}
