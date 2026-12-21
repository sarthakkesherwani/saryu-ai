import Foundation

/// Commands come from the panel or microphone, never from generated answers or screen content.
enum OrbitCommand: Equatable {
  case help, inspect, read, explain, stop, confirm, cancel, study, code, editor, settings, history
  case scroll(Bool)
  case open(String)
  case highlight(String)
  case click(String)
  case type(String)
  case ask(String)
  case search(String, youtube: Bool)
  indirect case then(String, OrbitCommand)
  case task(String)
  case unknown

  static func parse(_ input: String) -> OrbitCommand {
    let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty, raw.count <= 1600 else { return .unknown }
    let polite =
      #"(?i)^(?:(?:hey orbit|orbit|ऑर्बिट|please|pls|can you|could you|would you|mujhe|mere liye|प्लीज|कृपया)[, ]+)+"#
    let phrase = raw.replacingOccurrences(of: polite, with: "", options: .regularExpression)
    let clean = phrase.trimmingCharacters(in: CharacterSet(charactersIn: " .!?।,"))
    guard !clean.isEmpty else { return .unknown }
    if let task = appRequest(phrase) { return task }
    // The remainder of dictation is literal, even when it contains words like "and click".
    if let text = match(
      #"^(?:type|insert|write|likho|लिखो|टाइप)(?: karo| kar do| करो)? +(.+)$"#, phrase),
      text.count <= 1500
    {
      return .type(text)
    }
    if let text = match(#"^(?:ask saryu|ask|saryu se pucho|सरयू से पूछो) +(.+)$"#, phrase) {
      return .ask(text)
    }
    let words = clean.lowercased()
    switch words {
    case "help", "commands", "madad", "मदद": return .help
    case "what's on screen", "what’s on screen", "what is on screen", "show controls",
      "list controls", "show buttons", "buttons dikhao", "controls dikhao", "बटन दिखाओ",
      "क्या दिख रहा है", "कंट्रोल्स दिखाओ":
      return .inspect
    case "read selection", "read this", "read aloud", "read it", "isko padho", "ye padho", "इसे पढ़ो",
      "ये पढ़ो":
      return .read
    case "explain selection", "explain this", "explain selected text", "isko samjhao", "ye samjhao",
      "इसे समझाओ", "ये समझाओ":
      return .explain
    case "scroll up", "page up", "go up", "upar jao", "upar karo", "upar scroll karo", "ऊपर जाओ",
      "ऊपर स्क्रॉल करो", "स्क्रॉल अप":
      return .scroll(false)
    case "scroll down", "page down", "go down", "neeche jao", "niche jao", "niche karo",
      "neeche karo", "niche scroll karo", "neeche scroll karo", "नीचे जाओ", "नीचे स्क्रॉल करो", "स्क्रॉल डाउन":
      return .scroll(true)
    case "cancel", "never mind", "cancel karo", "no", "nope", "nahi", "nahin", "कैंसिल", "नहीं",
      "रद्द करो":
      return .cancel
    case "confirm", "confirm karo", "yes", "yes please", "ok", "okay", "ha", "haan", "हाँ", "हां",
      "कन्फर्म", "कंफर्म", "कन्फर्म करो", "पुष्टि करो":
      return .confirm
    case "stop", "close orbit", "stop listening", "ruk jao", "ruko", "रुको", "बंद करो", "स्टॉप":
      return .stop
    case "study", "study mode", "स्टडी": return .study
    case "code", "code mode", "कोड": return .code
    case "editor", "code editor", "एडिटर": return .editor
    default: break
    }
    if let split = clean.range(
      of: #"(?i),? +(?:and then|and|then|aur phir|aur|phir|और फिर|और|फिर) +"#,
      options: .regularExpression),
      let first = opening(String(clean[..<split.lowerBound]))
    {
      let detail = String(clean[split.upperBound...])
      let next = parseSingle(detail)
      if (codingEditor(first) && codingRequest(detail)) ||
        (!detail.lowercased().hasPrefix("type ") && detail.range(of: #"(?i)\s+(?:and then|then|and|aur phir|aur|phir|और फिर|और|फिर)\s+(?:click|press|type|select|scroll|highlight|choose|create)\s"#,
          options: .regularExpression) != nil) {
        return .then(first, .task(detail))
      }
      switch next {
      case .scroll, .highlight, .inspect, .click, .type, .search, .open:
        return .then(first, next)
      default:
        if detail.range(
          of:
            #"(?i)^(confirm|cancel|stop|delete|erase|remove|wipe|format disk|send|pay|purchase|buy)\b"#,
          options: .regularExpression) != nil
        {
          return .unknown
        }
        return .then(first, .task(detail))
      }
    }
    return parseSingle(clean)
  }

  static func codingEditor(_ app: String) -> Bool {
    [
      "vscode", "visualstudiocode", "visualstudiocodeinsiders", "cursor", "xcode", "sublimetext",
      "pycharm", "antigravity", "antigravityide", "वीएसकोड", "वीएसकोडमें",
    ].contains(app.lowercased().filter { !$0.isWhitespace && $0 != "." })
  }

  static func codingRequest(_ text: String) -> Bool {
    let terms =
      #"(?i)\b(?:code|coding|python|html|javascript|game|website|webpage|program|project|calculator|build|create|make|write|implement|print|banao|bnao|likho|leekho|लिखो|बनाओ|कोड|पाइथन|गेम)\b|print\(|<html|<!doctype"#
    return text.range(of: terms, options: .regularExpression) != nil
  }

  private static func appRequest(_ raw: String) -> OrbitCommand? {
    let phrase = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let patterns = [
      #"^(.{1,55}?) +(?:mein|mai|me|main|में|मे) +(.+)$"#,
      #"^(?:in|inside|on) +(.{1,55}?)(?:, | +)(?=(?:write|create|make|build|open|find|type|click|draft|compose|search|show|start|play|calculate|add|set|draw|turn|go|move|print|save|select|change|scroll|new|format|insert|press)\b)(.+)$"#,
      #"^(.+) +(?:in|inside|using|on) +((?:vs ?code|visual studio code|cursor|xcode|text ?edit|notes|pages|mail|safari|chrome|calculator|finder|spotify|reminders|calendar|numbers|photos|messages|whatsapp|pycharm|antigravity))$"#,
    ]
    for (i, pattern) in patterns.enumerated() {
      guard
        let re = try? NSRegularExpression(
          pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
        let m = re.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)),
        let a = Range(m.range(at: i == 2 ? 2 : 1), in: phrase),
        let b = Range(m.range(at: i == 2 ? 1 : 2), in: phrase)
      else { continue }
      let name = String(phrase[a]).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?।"))
      let task = String(phrase[b]).trimmingCharacters(in: .whitespacesAndNewlines)
      guard !name.isEmpty, !task.isEmpty,
        ![
          "type", "ask", "show", "write", "explain", "tell", "help", "find", "search", "read",
          "give", "open", "click", "insert", "teach",
        ].contains(name.lowercased().split(separator: " ").first.map(String.init) ?? "")
      else { continue }
      return .then(name, .task(task))
    }
    return nil
  }

  private static func opening(_ text: String) -> String? {
    match(
      #"^(?:open|launch|start|go to|switch to|ओपन) +(?:the app |the application |app )?(.+?)(?: please)?$"#,
      text)
      ?? match(
        #"^(.+?)(?: ko| को)? +(?:kholo|khol do|kholna|open karo|open kar do|chalao|खोलो|खोल दो|ओपन करो)$"#,
        text)
  }

  private static func parseSingle(_ clean: String) -> OrbitCommand {
    switch clean.lowercased() {
    case "show controls", "show buttons", "buttons dikhao", "बटन दिखाओ": return .inspect
    case "scroll down", "neeche jao", "niche jao", "नीचे जाओ": return .scroll(true)
    case "scroll up", "upar jao", "ऊपर जाओ": return .scroll(false)
    default: break
    }
    if let text = match(#"^(?:type|write|likho|लिखो|टाइप)(?: karo| करो)? +(.+)$"#, clean) {
      return .type(text)
    }
    if let app = opening(clean) {
      switch app.lowercased() {
      case "study", "study mode", "स्टडी": return .study
      case "code", "code mode", "कोड": return .code
      case "editor", "code editor", "एडिटर": return .editor
      case "settings", "saryu settings", "सेटिंग्स": return .settings
      case "history", "chat history", "हिस्ट्री": return .history
      default: return .open(app)
      }
    }
    if let target = match(#"^(?:click|press|tap|क्लिक)(?: on the| on| the)? +(.+)$"#, clean)
      ?? match(#"^(.+?)(?: par| pe| पर| पे)? +(?:click karo|click kar do|dabao|क्लिक करो|दबाओ)$"#, clean)
    {
      return .click(target)
    }
    if let target = match(#"^(?:highlight|find|show|point to|point at|हाइलाइट) +(.+)$"#, clean)
      ?? match(#"^(.+?) +(?:dikhao|highlight karo|दिखाओ|हाइलाइट करो)$"#, clean)
    {
      return .highlight(target)
    }
    if let text = match(#"^(.+) +(?:likho|type karo|लिखो|टाइप करो)$"#, clean) { return .type(text) }
    if let query = match(
      #"^(?:youtube|you tube|यूट्यूब)(?: par| pe| पर| पे)? +(?:search for |search )?(.+?)(?: search karo| सर्च करो)?$"#,
      clean)
      ?? match(#"^search (?:for )?(.+?) on (?:youtube|you tube)$"#, clean)
    {
      return .search(query, youtube: true)
    }
    if let query = match(#"^(?:search(?: google| the web)?(?: for)?|google|सर्च) +(.+)$"#, clean)
      ?? match(#"^(.+?) +(?:search karo|सर्च करो)$"#, clean)
    {
      return .search(query, youtube: false)
    }
    return .unknown
  }

  private static func match(_ pattern: String, _ input: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
      let result = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
      let range = Range(result.range(at: 1), in: input)
    else { return nil }
    let value = input[range].trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty || value.count > 1500 ? nil : value
  }
}

/// Prefer the label as written, then allow a descriptive trailing “button”.
/// Return every candidate at the winning tier so the caller can reject ambiguity.
enum OrbitControlMatch {
  static func indices(for query: String, in labels: [String]) -> [Int] {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return [] }

    func exact(_ name: String) -> [Int] {
      labels.indices.filter { labels[$0].caseInsensitiveCompare(name) == .orderedSame }
    }

    let literal = exact(query)
    if !literal.isEmpty { return literal }

    for suffix in [" button", " बटन"] where query.lowercased().hasSuffix(suffix) {
      let name = query.dropLast(suffix.count).trimmingCharacters(in: .whitespacesAndNewlines)
      if !name.isEmpty {
        let named = exact(name)
        if !named.isEmpty { return named }
      }
    }
    return labels.indices.filter { labels[$0].localizedCaseInsensitiveContains(query) }
  }
}


struct OrbitSpotifyRequest: Equatable {
  let query: String
  let play: Bool

  static func key(_ text: String) -> String {
    text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
      .joined(separator: " ")
  }

  static func isPlayLabel(_ label: String, for query: String) -> Bool {
    key(label) == "play " + key(query)
  }

  // This parser is only called for commands explicitly addressed to Spotify.
  static func parse(_ task: String) -> Self? {
    let rules: [(String, Bool)] = [
      (#"(?i)^search(?: for)? +(.+?) +(?:and then|and|aur phir|aur) +play(?: it)?$"#, true),
      (#"(?i)^play +(.+?)(?: +(?:please|karo|kar do))?$"#, true),
      (#"(?i)^(.+?) +(?:play karo|play kar do|chalao)$"#, true),
      (#"(?i)^search(?: for)? +(.+)$"#, false),
      (#"(?i)^(.+?) +(?:search karo|search kar do)$"#, false),
    ]
    let task = task.trimmingCharacters(in: .whitespacesAndNewlines)
    for (pattern, play) in rules {
      guard let re = try? NSRegularExpression(pattern: pattern),
        let m = re.firstMatch(in: task, range: NSRange(task.startIndex..., in: task)),
        let r = Range(m.range(at: 1), in: task)
      else { continue }
      let query = String(task[r]).trimmingCharacters(in: .whitespacesAndNewlines)
      let lookup = key(query)
      guard !lookup.isEmpty, query.count <= 120,
        !["music", "song", "a song", "something", "it", "anything", "pause", "resume"].contains(lookup)
      else { return nil }
      return Self(query: query, play: play)
    }
    return nil
  }
}
