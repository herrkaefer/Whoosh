import AppKit
import Carbon
import XCTest

@testable import Whoosh

@MainActor final class ShortcutConfigurationTests: XCTestCase {
  private func config(_ first: Int, _ second: Int) -> ShortcutConfiguration {
    ShortcutConfiguration(
      open: HotKeyBinding(keyCode: UInt32(first), modifiers: HotKeyBinding.agentModifiers),
      stop: HotKeyBinding(keyCode: UInt32(second), modifiers: HotKeyBinding.agentModifiers),
      pause: HotKeyBinding(keyCode: UInt32(first), modifiers: UInt32(controlKey | shiftKey)))
  }
  func testDefaultsUseDistinctAgentLetterKeys() throws {
    let value = ShortcutConfiguration.agentDefault
    XCTAssertNotEqual(value.open, value.stop)
    XCTAssertEqual(value.open.displayName, "⌃⌥⇧⌘W")
    XCTAssertEqual(value.stop.displayName, "⌃⌥⇧⌘S")
    XCTAssertEqual(value.pause.displayName, "⌃⌥⇧⌘P")
    XCTAssertEqual(
      try JSONDecoder().decode(ShortcutConfiguration.self, from: JSONEncoder().encode(value)), value
    )
  }
  func testExistingTwoShortcutConfigurationKeepsCustomBindings() throws {
    let old = config(kVK_F18, kVK_F19)
    let data = try JSONSerialization.data(withJSONObject: [
      "open": ["keyCode": old.open.keyCode, "modifiers": old.open.modifiers],
      "stop": ["keyCode": old.stop.keyCode, "modifiers": old.stop.modifiers],
    ])
    let decoded = try JSONDecoder().decode(ShortcutConfiguration.self, from: data)
    XCTAssertEqual(decoded.open, old.open)
    XCTAssertEqual(decoded.stop, old.stop)
    XCTAssertEqual(decoded.pause, .pauseDefault)
    let collision = try JSONSerialization.data(withJSONObject: [
      "open": [
        "keyCode": HotKeyBinding.pauseDefault.keyCode,
        "modifiers": HotKeyBinding.pauseDefault.modifiers,
      ], "stop": ["keyCode": old.stop.keyCode, "modifiers": old.stop.modifiers],
    ])
    let migrated = try JSONDecoder().decode(ShortcutConfiguration.self, from: collision)
    XCTAssertEqual(migrated.open, .pauseDefault)
    XCTAssertEqual(migrated.stop, old.stop)
    XCTAssertNotEqual(migrated.pause, migrated.open)
    XCTAssertNotEqual(migrated.pause, migrated.stop)
  }
  func testConflictRollsBackAndSuccessfulConfigurationPersists() throws {
    let suite = "Whoosh.ShortcutTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let original = config(kVK_F18, kVK_F19)
    let occupied = config(kVK_F13, kVK_F14)
    let available = config(kVK_F11, kVK_F12)
    let first = GlobalShortcuts(configuration: original, defaults: defaults, open: {}, stop: {})
    let second = GlobalShortcuts(configuration: occupied, open: {}, stop: {})
    XCTAssertNil(first.error)
    XCTAssertNil(second.error)
    XCTAssertFalse(first.apply(occupied))
    XCTAssertEqual(first.configuration, original)
    XCTAssertEqual(first.registeredCount, 3)
    XCTAssertNotNil(first.error)
    var duplicate = available
    duplicate.stop = duplicate.open
    XCTAssertFalse(first.apply(duplicate))
    XCTAssertEqual(first.configuration, original)
    XCTAssertEqual(first.registeredCount, 3)
    duplicate = available
    duplicate.pause = duplicate.open
    XCTAssertFalse(first.apply(duplicate))
    XCTAssertEqual(first.configuration, original)
    XCTAssertEqual(first.registeredCount, 3)
    let partial = GlobalShortcuts(
      configuration: ShortcutConfiguration(
        open: available.open, stop: available.stop, pause: occupied.pause), open: {}, stop: {})
    XCTAssertEqual(partial.registeredCount, 2)
    XCTAssertNotNil(partial.error)
    partial.suspend()
    XCTAssertTrue(first.apply(available))
    XCTAssertEqual(first.configuration, available)
    XCTAssertNil(first.error)
    first.suspend()
    let restored = GlobalShortcuts(defaults: defaults, open: {}, stop: {})
    XCTAssertEqual(restored.configuration, available)
    XCTAssertEqual(restored.registeredCount, 3)
  }
  func testMovingBetweenRecordersCancelsPreviousCapture() throws {
    let shortcuts = GlobalShortcuts(configuration: config(kVK_F18, kVK_F19), open: {}, stop: {})
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 400, height: 34), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let first = ShortcutRecorder.Button(frame: NSRect(x: 0, y: 0, width: 168, height: 22))
    let second = ShortcutRecorder.Button(frame: NSRect(x: 180, y: 0, width: 168, height: 22))
    first.shortcuts = shortcuts
    second.shortcuts = shortcuts
    window.contentView?.addSubview(first)
    window.contentView?.addSubview(second)
    first.record()
    second.record()
    XCTAssertFalse(first.recording)
    XCTAssertTrue(second.recording)
    XCTAssertTrue(shortcuts.isSuspended)
    XCTAssertEqual(shortcuts.registeredCount, 0)
    second.cancelRecording()
    XCTAssertEqual(shortcuts.registeredCount, 3)
  }
  func testRecorderSuspendsShortcutsCapturesChordAndCancels() throws {
    let original = config(kVK_F18, kVK_F19)
    let shortcuts = GlobalShortcuts(configuration: original, open: {}, stop: {})
    XCTAssertNil(shortcuts.error)
    let button = ShortcutRecorder.Button()
    button.label = "Open"
    button.binding = original.open
    button.shortcuts = shortcuts
    button.save = { binding in
      var next = shortcuts.configuration
      next.open = binding
      XCTAssertTrue(shortcuts.apply(next))
    }
    button.record()
    XCTAssertTrue(shortcuts.isSuspended)
    XCTAssertEqual(shortcuts.registeredCount, 0)
    let event = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.command, .control, .option, .shift],
        timestamp: 0, windowNumber: 0, context: nil, characters: "",
        charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(kVK_F20)))
    button.keyDown(with: event)
    XCTAssertEqual(shortcuts.configuration.open.keyCode, UInt32(kVK_F20))
    XCTAssertFalse(button.recording)
    XCTAssertEqual(shortcuts.registeredCount, 3)
    button.record()
    button.cancelRecording()
    XCTAssertFalse(shortcuts.isSuspended)
    XCTAssertEqual(shortcuts.registeredCount, 3)
  }
}
