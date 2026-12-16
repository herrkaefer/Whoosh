import AppKit
import WhooshCore

/// Only the menu bar image changes; the native button keeps its hit target and accessibility.
@MainActor final class WindAnimator: NSObject {
  private weak var button: NSStatusBarButton?
  private var timer: Timer?
  private var phase: SpeechPhase = .idle
  private var startedAt = ProcessInfo.processInfo.systemUptime
  private let reduceMotion: () -> Bool
  private(set) var isAnimating = false
  private let framesPerSecond = 30.0
  private lazy var frames = (0..<40).map { Self.image(progress: Double($0) / 40) }
  private lazy var still = Self.image()

  init(button: NSStatusBarButton, reduceMotion: @escaping () -> Bool = {
    NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
  }) {
    self.button = button
    self.reduceMotion = reduceMotion
    super.init()
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(accessibilityChanged),
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
  }

  deinit {
    timer?.invalidate()
    NSWorkspace.shared.notificationCenter.removeObserver(self)
  }

  func update(_ phase: SpeechPhase) {
    self.phase = phase
    let animate = phase == .speaking && !reduceMotion()
    if animate {
      guard !isAnimating else { return }
      _ = frames
      isAnimating = true
      startedAt = ProcessInfo.processInfo.systemUptime
      tick()
      // The run loop retains the timer; the closure must not retain its owner.
      let repeating = Timer(timeInterval: 1.0 / framesPerSecond, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick() }
      }
      self.timer = repeating
      RunLoop.main.add(repeating, forMode: .common)
    } else {
      stop()
      button?.image = phase == .speaking || phase == .idle ? still :
        phase.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: phase.rawValue) }
    }
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    isAnimating = false
    button?.image = still
  }

  @objc private func accessibilityChanged() { update(phase) }

  @objc private func tick() {
    let elapsed = ProcessInfo.processInfo.systemUptime - startedAt
    button?.image = frames[Int(elapsed * framesPerSecond) % frames.count]
  }

  private static func image(progress: Double? = nil) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      WindMark.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18),
        color: .black, progress: progress)
      return true
    }
    image.isTemplate = true
    return image
  }
}
