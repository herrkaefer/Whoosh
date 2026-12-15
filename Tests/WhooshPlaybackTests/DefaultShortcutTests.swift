import AppKit
import Carbon
import XCTest

@testable import Whoosh

@MainActor final class DefaultShortcutTests: XCTestCase {
  func testMacOSAcceptsAgentDefaultChordsAndDispatchesThem() throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_DEFAULT_SHORTCUT_TEST"] == "1" else {
      throw XCTSkip("Opt in with Whoosh stopped so default shortcuts are available")
    }
    _ = NSApplication.shared
    var opened = false
    var stopped = false
    var paused = false
    let shortcuts = GlobalShortcuts(
      open: { opened = true }, stop: { stopped = true }, pause: { paused.toggle() })
    XCTAssertNil(shortcuts.error)
    XCTAssertEqual(shortcuts.registeredCount, 3)
    for number in [UInt32(1), UInt32(2), UInt32(3)] {
      var reference: EventRef?
      XCTAssertEqual(
        CreateEvent(
          nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), GetCurrentEventTime(), 0,
          &reference), noErr)
      let event = try XCTUnwrap(reference)
      defer { ReleaseEvent(event) }
      var id = EventHotKeyID(signature: 0x5768_6F73, id: number)
      XCTAssertEqual(
        SetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
          MemoryLayout<EventHotKeyID>.size, &id), noErr)
      XCTAssertEqual(SendEventToEventTarget(event, GetEventDispatcherTarget()), noErr)
    }
    XCTAssertTrue(opened)
    XCTAssertTrue(stopped)
    XCTAssertTrue(paused)
    shortcuts.handle(3)
    XCTAssertFalse(paused)
  }
}
