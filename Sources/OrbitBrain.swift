import Foundation

// The inference engine invokes this C callback synchronously on the serial model queue.
private var response = Data()
private var limit = 0
private var reachedLimit = false
private var fenced = false
private func collectOrbit(_ bytes: UnsafePointer<CChar>?, _ count: Int32) {
  guard let bytes, count > 0 else { return }
  response.append(UnsafeRawPointer(bytes).assumingMemoryBound(to: UInt8.self), count: Int(count))
  if (fenced && response.suffix(16).contains(Data("```".utf8))) || response.count >= limit {
    reachedLimit = true
    stop_reply()
  }
}

enum OrbitBrain {
  static func complete(system: String, prompt: String, tag: String? = nil, maxBytes: Int = 16000)
    -> String?
  {
    let instruction =
      system
      + (tag == nil
        ? "" : " Output only the file inside one code fence. Close the fence when done.")
    let prefix = "<|im_start|>system\n" + instruction + "<|im_end|>\n<|im_start|>user\n"
    let suffix =
      "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
      + (tag.map { "```" + $0 + "\n" } ?? "")
    var clean = prompt.replacingOccurrences(of: "<|", with: "< |").replacingOccurrences(
      of: "\0", with: "")
    while token_count(prefix + clean + suffix) > 4096 && clean.count > 1200 {
      clean = String(clean.prefix(clean.count * 4 / 5))
    }
    response.removeAll(keepingCapacity: true)
    limit = maxBytes
    reachedLimit = false
    fenced = tag != nil
    let status = answer(prefix + clean + suffix, collectOrbit)
    guard status == 0 || reachedLimit else { return nil }
    let output = String(decoding: response, as: UTF8.self).trimmingCharacters(
      in: .whitespacesAndNewlines)
    return output.isEmpty ? nil : output
  }
}
