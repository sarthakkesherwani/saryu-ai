import AVFoundation
import Speech

/// One explicitly started utterance at a time. A cancelled turn cannot deliver late results.
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
  private var engine: AVAudioEngine?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var recognizer: SFSpeechRecognizer?
  private var timer: Timer?
  private var deadline: Timer?
  private var turn = UUID()
  private var result = ""
  private var output: ((String, String) -> Void)?
  private let speaker = AVSpeechSynthesizer()
  private var spoken: AVSpeechUtterance?
  private var onSilence: (() -> Void)?

  func listen(_ language: String, command: Bool = false, update: @escaping (String, String) -> Void)
  {
    cancel()
    output = update
    let id = turn
    update("starting", "Preparing microphone…")
    SFSpeechRecognizer.requestAuthorization { [weak self] status in
      DispatchQueue.main.async {
        guard let self, id == self.turn else { return }
        guard status == .authorized else {
          self.end("error", "Allow Speech Recognition in System Settings → Privacy & Security.")
          return
        }
        AVCaptureDevice.requestAccess(for: .audio) { allowed in
          DispatchQueue.main.async {
            guard self.turn == id else { return }
            guard allowed else {
              self.end("error", "Allow Microphone in System Settings → Privacy & Security.")
              return
            }
            self.start(language, id, command)
          }
        }
      }
    }
  }

  private func start(_ language: String, _ id: UUID, _ command: Bool) {
    let locales = language == "hi-IN" ? ["hi-IN"] : ["en-IN", "en-US", "en-GB"]
    guard
      let listener = locales.compactMap({ SFSpeechRecognizer(locale: Locale(identifier: $0)) })
        .first(where: { $0.supportsOnDeviceRecognition && $0.isAvailable })
    else {
      end(
        "error",
        "Offline speech unavailable. Install this Dictation language in Keyboard settings or try English."
      )
      return
    }
    let audio = AVAudioEngine()
    let node = audio.inputNode
    let format = node.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      end("error", "Choose a working input in Sound settings.")
      return
    }
    let buffer = SFSpeechAudioBufferRecognitionRequest()
    if command {
      buffer.taskHint = .dictation
      buffer.contextualStrings = [
        "Orbit", "open", "kholo", "scroll", "click", "confirm", "cancel", "new folder",
        "show controls", "highlight", "read selection", "explain selection", "type", "search",
        "ruk jao", "ऑर्बिट", "खोलो", "क्लिक करो", "स्क्रॉल", "पुष्टि करो", "रद्द करो",
        "YouTube", "Google", "Spotify", "WhatsApp", "ChatGPT", "Safari", "TextEdit", "Chrome",
        "VS Code", "Notes", "Calculator", "Settings", "Study", "Code", "Editor", "History",
      ]
    }
    buffer.requiresOnDeviceRecognition = true
    buffer.shouldReportPartialResults = true
    recognizer = listener
    request = buffer
    engine = audio
    node.installTap(onBus: 0, bufferSize: 1024, format: format) { samples, _ in
      buffer.append(samples)
    }
    audio.prepare()
    do { try audio.start() } catch {
      end("error", "Couldn’t start the microphone. Check your input device.")
      return
    }
    output?("listening", "Listening…")
    deadline = Timer.scheduledTimer(withTimeInterval: command ? 22 : 45, repeats: false) {
      [weak self] _ in
      guard self?.turn == id else { return }
      self?.finish()
    }
    task = listener.recognitionTask(with: buffer) { [weak self] recognition, error in
      DispatchQueue.main.async {
        guard let self, self.turn == id else { return }
        if let text = recognition?.bestTranscription.formattedString, !text.isEmpty,
          text != self.result
        {
          self.result = text
          self.output?("partial", text)
          self.timer?.invalidate()
          self.timer = Timer.scheduledTimer(withTimeInterval: command ? 1.25 : 1.8, repeats: false)
          {
            [weak self] _ in
            guard self?.turn == id else { return }
            self?.finish()
          }
        }
        if error != nil {
          self.end(
            "error", "No speech recognised. Check your microphone and offline Dictation language.")
        } else if recognition?.isFinal == true {
          self.finish()
        }
      }
    }
  }

  func finish() {
    if result.isEmpty { end("error", "No words heard. Try again.") } else { end("final", result) }
  }

  private func end(_ state: String, _ text: String) {
    turn = UUID()
    timer?.invalidate()
    deadline?.invalidate()
    engine?.stop()
    engine?.inputNode.removeTap(onBus: 0)
    request?.endAudio()
    task?.cancel()
    engine = nil
    request = nil
    recognizer = nil
    task = nil
    result = ""
    let notify = output
    output = nil
    notify?(state, text)
  }

  func cancel() {
    end("cancelled", "")
    stopReading()
  }

  func stopReading() {
    spoken = nil
    speaker.stopSpeaking(at: .immediate)
    let done = onSilence
    onSilence = nil
    done?()
  }

  func read(_ text: String, done: @escaping () -> Void) {
    cancel()
    let clean = String(text.prefix(6000)).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !clean.isEmpty else {
      done()
      return
    }
    let speech = AVSpeechUtterance(string: clean)
    let hindi = clean.range(of: "[ऀ-ॿ]", options: .regularExpression) != nil
    speech.voice =
      AVSpeechSynthesisVoice(language: hindi ? "hi-IN" : "en-IN")
      ?? AVSpeechSynthesisVoice(language: hindi ? "hi-IN" : "en-US")
    speech.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
    speaker.delegate = self
    spoken = speech
    onSilence = done
    speaker.speak(speech)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance)
  {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.spoken === utterance else { return }
      self.spoken = nil
      let done = self.onSilence
      self.onSilence = nil
      done?()
    }
  }
}
