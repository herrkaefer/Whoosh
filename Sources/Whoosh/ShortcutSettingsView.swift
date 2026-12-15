import AppKit
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
  let label: String
  let identifier: String
  let binding: HotKeyBinding
  let shortcuts: GlobalShortcuts
  let save: (HotKeyBinding) -> Void
  @MainActor final class Button: NSButton {
    var recording = false
    var label = ""
    var binding = ShortcutConfiguration.agentDefault.open
    var shortcuts: GlobalShortcuts?
    var save: ((HotKeyBinding) -> Void)?
    private var observer: NSObjectProtocol?
    override var acceptsFirstResponder: Bool { true }
    func render() {
      title = recording ? label + " …" : label + "  " + binding.displayName
      setAccessibilityValue(recording ? "Recording shortcut" : binding.displayName)
    }
    @objc func record() {
      if recording {
        cancelRecording()
        return
      }
      window?.makeFirstResponder(self)
      shortcuts?.suspend()
      recording = true
      render()
      observer = NotificationCenter.default.addObserver(
        forName: NSWindow.didResignKeyNotification, object: window, queue: .main
      ) { [weak self] _ in MainActor.assumeIsolated { self?.cancelRecording() } }
    }
    func cancelRecording() {
      recording = false
      if let observer {
        NotificationCenter.default.removeObserver(observer)
        self.observer = nil
      }
      shortcuts?.resume()
      render()
    }
    override func resignFirstResponder() -> Bool {
      if recording { cancelRecording() }
      return super.resignFirstResponder()
    }
    override func keyDown(with event: NSEvent) {
      guard recording else {
        super.keyDown(with: event)
        return
      }
      let value = HotKeyBinding(
        keyCode: UInt32(event.keyCode),
        modifiers: HotKeyBinding.carbonModifiers(event.modifierFlags))
      if event.keyCode == 53 && value.modifiers == 0 {
        cancelRecording()
        return
      }
      recording = false
      if let observer {
        NotificationCenter.default.removeObserver(observer)
        self.observer = nil
      }
      save?(value)
      render()
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
      if newWindow == nil && recording { cancelRecording() }
      super.viewWillMove(toWindow: newWindow)
    }
  }
  func makeNSView(context: Context) -> Button {
    let button = Button()
    button.target = button
    button.action = #selector(Button.record)
    button.cell?.lineBreakMode = .byTruncatingTail
    button.isBordered = false
    button.font = .systemFont(ofSize: 12)
    return button
  }
  func updateNSView(_ button: Button, context: Context) {
    button.label = label
    button.binding = binding
    button.shortcuts = shortcuts
    button.save = save
    button.setAccessibilityLabel(label + " shortcut")
    button.setAccessibilityIdentifier(identifier)
    button.toolTip = "Click to record a shortcut. Escape cancels."
    button.render()
  }
}
struct ShortcutSettingsView: View {
  @ObservedObject var shortcuts: GlobalShortcuts
  let back: () -> Void
  var body: some View {
    HStack(spacing: 8) {
      Button(action: back) { Image(systemName: "chevron.left") }.frame(width: 22, height: 22)
        .accessibilityLabel("Back to settings")
      ShortcutRecorder(
        label: "Open", identifier: "whoosh.shortcut.open", binding: shortcuts.configuration.open,
        shortcuts: shortcuts
      ) { binding in
        var next = shortcuts.configuration
        next.open = binding
        shortcuts.apply(next)
      }.frame(width: 168, height: 22)
      ShortcutRecorder(
        label: "Stop", identifier: "whoosh.shortcut.stop", binding: shortcuts.configuration.stop,
        shortcuts: shortcuts
      ) { binding in
        var next = shortcuts.configuration
        next.stop = binding
        shortcuts.apply(next)
      }.frame(width: 168, height: 22)
      ShortcutRecorder(
        label: "Pause/Resume", identifier: "whoosh.shortcut.pause",
        binding: shortcuts.configuration.pause,
        shortcuts: shortcuts
      ) { binding in
        var next = shortcuts.configuration
        next.pause = binding
        shortcuts.apply(next)
      }.frame(width: 168, height: 22)
      Spacer(minLength: 20)
      Button {
        NSApp.keyWindow?.makeFirstResponder(nil)
        shortcuts.apply(.agentDefault)
      } label: {
        Image(systemName: "arrow.counterclockwise")
      }.frame(width: 22, height: 22).accessibilityLabel("Restore default shortcuts")
        .accessibilityIdentifier("whoosh.shortcut.reset")
      Group {
        if let error = shortcuts.error {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(error)
            .accessibilityLabel(error)
        } else {
          Color.clear.accessibilityHidden(true)
        }
      }.frame(width: 18, height: 22)
    }.buttonStyle(.borderless).controlSize(.small).padding(.horizontal, 10).frame(
      width: SettingsView.width, height: 34)
  }
}
