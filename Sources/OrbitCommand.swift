import Foundation

/// Only explicit user commands enter this parser. Screen contents and model replies never do.
enum OrbitCommand: Equatable {
  case help, inspect, read, explain, stop, confirm, cancel, study, code, editor
  case scroll(Bool)
  case open(String)
  case highlight(String)
  case click(String)
  case type(String)
  case unknown

  static func parse(_ input: String) -> OrbitCommand {
    let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let clean = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".!?।"))
    switch clean.lowercased() {
    case "help", "commands": return .help
    case "what's on screen", "what’s on screen", "what is on screen", "show controls",
      "list controls":
      return .inspect
    case "read selection", "read this", "read aloud": return .read
    case "explain selection", "explain this", "explain selected text": return .explain
    case "scroll up", "page up": return .scroll(false)
    case "scroll down", "page down": return .scroll(true)
    case "cancel", "never mind": return .cancel
    case "confirm": return .confirm
    case "stop", "close orbit": return .stop
    case "study", "study mode", "open study": return .study
    case "code", "code mode", "open code": return .code
    case "open editor", "code editor": return .editor
    default: break
    }
    guard let space = raw.firstIndex(of: " ") else { return .unknown }
    let argument = String(raw[raw.index(after: space)...]).trimmingCharacters(in: .whitespaces)
    let name = argument.trimmingCharacters(in: CharacterSet(charactersIn: ".!?।"))
    guard !name.isEmpty, argument.count <= 1500 else { return .unknown }
    switch raw[..<space].lowercased() {
    case "type", "insert": return .type(argument)
    case "open", "launch": return .open(name)
    case "click", "press": return .click(name)
    case "highlight", "find", "show": return .highlight(name)
    default: return .unknown
    }
  }
}
