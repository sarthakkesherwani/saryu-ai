import AppKit

/// Move the actual pointer in global display coordinates. The overlay is click-through.
/// Actions use a specific NSButton or AX element, never a blind click at a screen coordinate.
final class OrbitPointer {
  private let overlay: NSPanel
  private let ripple = CAShapeLayer()
  private var timer: Timer?
  private var generation = 0

  init() {
    overlay = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 104, height: 108),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    overlay.isOpaque = false
    overlay.backgroundColor = .clear
    overlay.hasShadow = false
    overlay.hidesOnDeactivate = false
    overlay.ignoresMouseEvents = true
    overlay.level = .popUpMenu
    overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    overlay.contentView?.wantsLayer = true
    guard let root = overlay.contentView?.layer else { return }
    let blue = NSColor(srgbRed: 0.025, green: 0.36, blue: 1, alpha: 1)
    ripple.bounds = CGRect(x: 0, y: 0, width: 52, height: 52)
    ripple.position = CGPoint(x: 44, y: 62)
    ripple.path = CGPath(ellipseIn: ripple.bounds.insetBy(dx: 2, dy: 2), transform: nil)
    ripple.strokeColor = blue.cgColor
    ripple.fillColor = blue.withAlphaComponent(0.16).cgColor
    ripple.lineWidth = 2.5
    ripple.opacity = 0
    root.addSublayer(ripple)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 44, y: 62))
    path.addLine(to: CGPoint(x: 76, y: 47))
    path.addQuadCurve(to: CGPoint(x: 76, y: 43), control: CGPoint(x: 80, y: 45))
    path.addLine(to: CGPoint(x: 63, y: 40))
    path.addLine(to: CGPoint(x: 57, y: 27))
    path.addQuadCurve(to: CGPoint(x: 53, y: 28), control: CGPoint(x: 54, y: 23))
    path.closeSubpath()
    let edge = CAShapeLayer()
    edge.path = path
    edge.fillColor = blue.cgColor
    edge.lineJoin = .round
    edge.strokeColor = NSColor.white.cgColor
    edge.lineWidth = 4
    edge.shadowPath = path
    edge.shadowOpacity = 0.32
    edge.shadowRadius = 4
    edge.shadowOffset = CGSize(width: 0, height: -2)
    root.addSublayer(edge)
    let gradient = CAGradientLayer()
    gradient.colors = [
      NSColor(srgbRed: 0.12, green: 0.68, blue: 1, alpha: 1).cgColor, blue.cgColor,
      NSColor(srgbRed: 0.09, green: 0.20, blue: 0.89, alpha: 1).cgColor,
    ]
    gradient.frame = root.bounds
    gradient.startPoint = CGPoint(x: 0.46, y: 0.6)
    gradient.endPoint = CGPoint(x: 0.64, y: 0.25)
    let mask = CAShapeLayer()
    mask.path = path
    gradient.mask = mask
    root.addSublayer(gradient)
  }

  func cancel() {
    generation += 1
    timer?.invalidate()
    timer = nil
    ripple.removeAllAnimations()
    overlay.orderOut(nil)
  }

  func move(
    to end: NSPoint, click: Bool = false, interrupted: @escaping () -> Void,
    arrive: @escaping () -> Void
  ) {
    cancel()
    let id = generation
    guard let display = NSScreen.screens.first,
      NSScreen.screens.contains(where: { $0.frame.contains(end) })
    else {
      interrupted()
      return
    }
    let start = NSEvent.mouseLocation
    let distance = hypot(end.x - start.x, end.y - start.y)
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let duration = reduced ? 0.01 : min(0.72, 0.32 + distance / 2600)
    let began = ProcessInfo.processInfo.systemUptime
    var last = start
    var moved = false
    func draw(_ pt: CGPoint) {
      overlay.setFrameOrigin(NSPoint(x: pt.x - 44, y: pt.y - 62))
    }
    draw(start)
    overlay.orderFrontRegardless()
    let flight = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
      guard let self, id == self.generation else {
        timer.invalidate()
        return
      }
      let now = NSEvent.mouseLocation
      if NSEvent.pressedMouseButtons != 0 || (moved && hypot(now.x - last.x, now.y - last.y) > 32) {
        self.cancel()
        interrupted()
        return
      }
      let t = min(1, (ProcessInfo.processInfo.systemUptime - began) / duration)
      let f = t * t * (3 - 2 * t)
      let arc = min(distance * 0.085, 65) * sin(f * .pi)
      let point = CGPoint(
        x: start.x + (end.x - start.x) * f, y: start.y + (end.y - start.y) * f + arc)
      if CGWarpMouseCursorPosition(CGPoint(x: point.x, y: display.frame.maxY - point.y)) == .success
      {
        let actual = NSEvent.mouseLocation
        moved = hypot(actual.x - point.x, actual.y - point.y) <= 4
        last = actual
      }
      draw(point)
      guard t >= 1 else { return }
      timer.invalidate()
      self.timer = nil
      self.pulse()
      DispatchQueue.main.asyncAfter(deadline: .now() + (click ? 0.095 : 0)) { [weak self] in
        guard let self, self.generation == id else { return }
        let mouse = NSEvent.mouseLocation
        guard NSEvent.pressedMouseButtons == 0,
          !moved || hypot(mouse.x - end.x, mouse.y - end.y) < 20
        else {
          self.cancel()
          interrupted()
          return
        }
        arrive()
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + (click ? 0.65 : 2.2)) { [weak self] in
        if self?.generation == id { self?.overlay.orderOut(nil) }
      }
    }
    timer = flight
    RunLoop.main.add(flight, forMode: .common)
  }

  private func pulse() {
    let animation = CABasicAnimation(keyPath: "transform.scale")
    animation.fromValue = 0.24
    animation.toValue = 1.15
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    let group = CAAnimationGroup()
    group.animations = [animation, fade]
    group.duration = 0.53
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    ripple.add(group, forKey: "press")
  }
}
