import AVFoundation

/// Converts live microphone input to a normalized level for the animation.
final class OrbitMeter {
  private var engine: AVAudioEngine?
  private var session = UUID()

  func start(level: @escaping (Double) -> Void, unavailable: @escaping () -> Void) {
    stop()
    let id = session
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
      DispatchQueue.main.async {
        guard let self, self.session == id else { return }
        guard granted else { unavailable(); return }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { unavailable(); return }

        // Updated only by this tap. Push at most 25 levels per second to the renderer.
        var lastSent = 0.0
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
          let now = ProcessInfo.processInfo.systemUptime
          guard now - lastSent >= 0.04, let samples = buffer.floatChannelData?[0],
            buffer.frameLength > 0 else { return }
          lastSent = now
          let count = Int(buffer.frameLength)
          let stride = buffer.stride
          var power: Double = 0
          for index in 0..<count {
            let sample = Double(samples[index * stride])
            power += sample * sample
          }
          let decibels = 10 * log10(max(power / Double(count), 1e-10))
          let normalized = min(1, max(0, (decibels + 51) / 38))
          DispatchQueue.main.async { [weak self] in
            guard self?.session == id else { return }
            level(normalized)
          }
        }

        do {
          engine.prepare()
          try engine.start()
          self.engine = engine
        } catch {
          input.removeTap(onBus: 0)
          unavailable()
        }
      }
    }
  }

  func stop() {
    session = UUID()
    guard let engine else { return }
    engine.stop()
    engine.inputNode.removeTap(onBus: 0)
    self.engine = nil
  }
}
