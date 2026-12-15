import AppKit

/// A single-row panel anchored to the status item without a popover arrow.
@MainActor final class CompactPanel: NSObject, NSWindowDelegate {
  private final class Window: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
  }
  private let window = Window(
    contentRect: NSRect(x: 0, y: 0, width: 440, height: 34),
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private final class Surface: NSView {
    override var wantsUpdateLayer: Bool { true }
    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      // CALayer keeps concrete CGColors; resolve them again when system appearance changes.
      needsDisplay = true
    }
    override func updateLayer() {
      effectiveAppearance.performAsCurrentDrawingAppearance {
        layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.90).cgColor
        layer?.borderColor = NSColor.separatorColor.cgColor
      }
    }
  }
  private let surface = Surface()
  var contentViewController: NSViewController? {
    didSet {
      surface.subviews.forEach { $0.removeFromSuperview() }
      if let view = contentViewController?.view {
        view.frame = surface.bounds
        view.autoresizingMask = [.width, .height]
        surface.addSubview(view)
      }
    }
  }
  var contentSize = NSSize(width: 440, height: 34) {
    didSet {
      window.setContentSize(contentSize)
      if window.isVisible { positionAtAnchor() }
    }
  }
  var isShown: Bool { window.isVisible }
  override init() {
    super.init()
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.level = .popUpMenu
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.isReleasedWhenClosed = false
    window.delegate = self
    surface.wantsLayer = true
    surface.layer?.cornerRadius = 17
    surface.layer?.masksToBounds = true
    surface.layer?.borderWidth = 0.5
    window.contentView = surface
    window.setAccessibilityLabel("Whoosh")
  }
  private weak var anchorView: NSView?
  private var anchorObservers: [NSObjectProtocol] = []
  var frame: NSRect { window.frame }

  static func anchoredFrame(anchor: NSRect, size: NSSize, bounds: NSRect) -> NSRect {
    let x = min(max(anchor.midX - size.width / 2, bounds.minX + 6), bounds.maxX - size.width - 6)
    return NSRect(x: x, y: anchor.minY - size.height - 4, width: size.width, height: size.height)
  }

  private func positionAtAnchor() {
    guard let view = anchorView, let anchorWindow = view.window else { return }
    anchorWindow.contentView?.layoutSubtreeIfNeeded()
    let anchor = anchorWindow.convertToScreen(view.convert(view.bounds, to: nil))
    // The status window's cached screen can lag its first move. Use the actual screen coordinates.
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) })
        ?? anchorWindow.screen
    else { return }
    window.setFrame(
      Self.anchoredFrame(anchor: anchor, size: contentSize, bounds: screen.visibleFrame),
      display: false)
  }

  func show(relativeTo rect: NSRect, of view: NSView, preferredEdge: NSRectEdge) {
    guard let anchorWindow = view.window else { return }
    stopObservingAnchor()
    anchorView = view
    for name in [
      NSWindow.didMoveNotification, NSWindow.didResizeNotification,
      NSWindow.didChangeScreenNotification,
    ] {
      anchorObservers.append(
        NotificationCenter.default.addObserver(forName: name, object: anchorWindow, queue: .main) {
          [weak self] _ in
          MainActor.assumeIsolated { self?.positionAtAnchor() }
        })
    }
    // AppKit can finalize both windows' geometry during first presentation.
    // Keep that initial placement invisible until the next layout turn has completed.
    window.alphaValue = 0
    positionAtAnchor()
    window.makeKeyAndOrderFront(nil)
    DispatchQueue.main.async { [weak self] in
      guard let self, self.window.isVisible else { return }
      self.positionAtAnchor()
      self.window.alphaValue = 1
    }
  }
  private func stopObservingAnchor() {
    for observer in anchorObservers { NotificationCenter.default.removeObserver(observer) }
    anchorObservers.removeAll()
    anchorView = nil
  }
  func performClose(_ sender: Any?) {
    window.orderOut(sender)
    stopObservingAnchor()
  }
  func windowDidResignKey(_ notification: Notification) { performClose(nil) }
}
