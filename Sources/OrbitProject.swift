import Foundation
import JavaScriptCore

struct OrbitProject {
  enum Kind: String {
    case python, html, javascript, text
    var file: String {
      switch self {
      case .python: return "main.py"
      case .html: return "index.html"
      case .javascript: return "main.js"
      case .text: return "Draft.txt"
      }
    }
  }

  let request: String
  let kind: Kind
  let name: String

  init(_ task: String, document: Bool = false) {
    request = task
    let words = task.lowercased()
    if document {
      kind = .text
    } else if ["python", "पाइथन", "पायथन", "print(", "def "].contains(where: words.contains) {
      kind = .python
    } else if ["html", "web", "game", "browser", "css", "गेम", "वेबसाइट"].contains(
      where: words.contains)
    {
      kind = .html
    } else if ["javascript", "node.js", "console.log", " js "].contains(where: words.contains) {
      kind = .javascript
    } else {
      kind = .python
    }
    let excluded: Set<String> = [
      "please", "make", "create", "a", "in", "write", "the", "for", "of", "using", "ka", "ki", "ek",
      "code", "program", "me", "banao", "bnao", "likho", "leekho", "karo",
    ]
    let parts = words.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
      .filter { !excluded.contains($0) }
    let slug = parts.prefix(5).joined(separator: "-")
    name = slug.isEmpty ? "saryu-project" : String(slug.prefix(45))
  }

  var literal: String? {
    let value = request.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("```") { return Self.extract(value) }
    if [
      "print(", "def ", "from ", "import ", "<!doctype", "<html", "console.log(", "function ",
      "const ", "let ",
    ].contains(where: value.lowercased().hasPrefix) {
      return value
    }
    return nil
  }

  static func extract(_ raw: String) -> String {
    var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("```"), let line = value.firstIndex(of: "\n") {
      value = String(value[value.index(after: line)...])
    }
    if let end = value.range(of: "```") { value = String(value[..<end.lowerBound]) }
    return value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var system: String {
    switch kind {
    case .python:
      return
        "Write one short complete Python 3 program for the request. Use portable basic Python compatible with MicroPython. No packages, no operating system, no files. Include useful output. Keep it under 80 lines."
    case .javascript:
      return
        "Write one complete short JavaScript program for the request. Plain JavaScript, no packages, no imports, no files. Keep it under 80 lines."
    case .html:
      return
        "Write a complete standalone HTML page. Use inline CSS and plain JavaScript after the markup. Make requested controls work. No libraries, URLs, imports or external files. Keep it compact, under 120 lines."
    case .text:
      return
        "Write only the finished text the user requested, in their requested language. No explanations, no code fences. Do not invent private facts. Keep it concise."
    }
  }

  static func createFolder(in root: URL, name: String) throws -> URL {
    let fm = FileManager.default
    guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":") else {
      throw CocoaError(.fileWriteInvalidFileName)
    }
    try fm.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    for index in 1...999 {
      let target = root.appendingPathComponent(
        name + (index == 1 ? "" : "-\(index)"), isDirectory: true)
      do {
        try fm.createDirectory(
          at: target, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return target
      } catch CocoaError.fileWriteFileExists { continue }
    }
    throw CocoaError(.fileWriteFileExists)
  }

  func save(_ source: String, in folder: URL) throws -> URL {
    let base = folder.appendingPathComponent(kind.file)
    let ext = base.pathExtension
    for n in 1...999 {
      let file =
        n == 1
        ? base
        : folder.appendingPathComponent(
          base.deletingPathExtension().lastPathComponent + "-\(n)." + ext)
      do {
        try Data((source + "\n").utf8).write(to: file, options: .withoutOverwriting)
        return file
      } catch CocoaError.fileWriteFileExists { continue }
    }
    throw CocoaError(.fileWriteFileExists)
  }

  static func webError(_ code: String, html: Bool) -> String? {
    func matches(_ pattern: String) -> [String] {
      let regex = try! NSRegularExpression(
        pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators])
      return regex.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap {
        Range($0.range(at: 1), in: code).map { String(code[$0]) }
      }
    }
    var scripts = [code]
    if html {
      guard code.contains("<"), code.contains(">") else { return "Missing HTML markup." }
      scripts = matches(#"<script\b[^>]*>(.*?)</script\s*>"#)
      if matches(#"(<script\b)"#).count != scripts.count { return "Missing closing script tag." }
      if matches(#"(<style\b)"#).count != matches(#"(</style\s*>)"#).count {
        return "Unclosed style tag."
      }
      let ids = matches(#"\bid\s*=\s*['\"]([^'\"]+)['\"]"#)
      if Set(ids).count != ids.count { return "Duplicate HTML id." }
    }
    guard let ctx = JSGlobalContextCreate(nil) else { return "Cannot start JavaScript checker." }
    defer { JSGlobalContextRelease(ctx) }
    for body in scripts {
      let script = JSStringCreateWithUTF8CString(body)
      defer { JSStringRelease(script) }
      var error: JSValueRef?
      if !JSCheckScriptSyntax(ctx, script, nil, 1, &error) {
        guard let error, let value = JSValueToStringCopy(ctx, error, nil) else {
          return "Invalid JavaScript."
        }
        defer { JSStringRelease(value) }
        var bytes = [CChar](repeating: 0, count: JSStringGetMaximumUTF8CStringSize(value))
        JSStringGetUTF8CString(value, &bytes, bytes.count)
        return String(cString: bytes)
      }
    }
    return nil
  }
}
