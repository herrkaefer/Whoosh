import AppKit
import Carbon
import XCTest

@testable import Whoosh

@MainActor final class ExperienceTests: XCTestCase {
  enum Failure: Error { case offline }
  private func makeModel(stream: @escaping Model.StreamOperation) -> Model {
    Model(defaults: UserDefaults(suiteName: "Whoosh.ExperienceTests.\(UUID())")!, stream: stream)
  }
  func testAcceptedSubmissionClearsInputButNewDraftSurvivesFailure() async {
    let model = makeModel(stream: { _, _, _ in throw Failure.offline })
    let app = AppDelegate(model: model)
    let failure = expectation(description: "Current request failed")
    model.changed = { if model.state == .failed { failure.fulfill() } }
    app.input.string = "Submitted speech"
    app.submit()
    XCTAssertEqual(app.input.string, "")
    XCTAssertEqual(model.state, .preparing)
    app.input.string = "Unsubmitted draft"
    // This verifies draft/failure handling, not a latency limit. First audio-service
    // initialization can take longer when the Intel bundle starts under Rosetta.
    await fulfillment(of: [failure], timeout: 5)
    XCTAssertEqual(app.input.string, "Unsubmitted draft")
    XCTAssertEqual(model.lastSubmittedText, "Submitted speech")
    XCTAssertEqual(model.state, .failed)
    XCTAssertEqual(model.state.symbol, "exclamationmark.triangle.fill")
  }
  func testClosingKeepsDraftAndBlankSubmitDoesNotEraseIt() {
    let model = makeModel(stream: { _, _, _ in XCTFail("Blank text must not synthesize") })
    let app = AppDelegate(model: model)
    app.input.string = "Draft\nwith another line"
    app.popover.performClose(nil)
    XCTAssertEqual(app.input.string, "Draft\nwith another line")
    app.input.string = " \n"
    app.submit()
    XCTAssertEqual(app.input.string, " \n")
    XCTAssertEqual(model.state, .idle)
  }
  func testNewRequestClearsOldFailureAndLateFailureCannotReplaceIt() async {
    var oldContinuation: CheckedContinuation<Void, Never>?
    var newContinuation: CheckedContinuation<Void, Never>?
    let oldStarted = expectation(description: "Old request started")
    let newStarted = expectation(description: "New request started")
    let oldFinished = expectation(description: "Old request returned")
    let currentFailed = expectation(description: "Only current failure shown")
    let model = makeModel(stream: { text, _, _ in
      if text == "old" {
        await withCheckedContinuation {
          oldContinuation = $0
          oldStarted.fulfill()
        }
        oldFinished.fulfill()
      } else {
        await withCheckedContinuation {
          newContinuation = $0
          newStarted.fulfill()
        }
      }
      throw Failure.offline
    })
    model.error = "Previous failure"
    model.state = .failed
    XCTAssertTrue(model.speak("old"))
    XCTAssertEqual(model.error, "")
    XCTAssertEqual(model.state, .preparing)
    await fulfillment(of: [oldStarted], timeout: 2)
    model.speak("new")
    await fulfillment(of: [newStarted], timeout: 2)
    oldContinuation?.resume()
    await fulfillment(of: [oldFinished], timeout: 2)
    // Allow the canceled task's catch handler to complete on the main actor.
    for _ in 0..<5 { await Task.yield() }
    XCTAssertEqual(model.state, .preparing)
    XCTAssertEqual(model.error, "")
    XCTAssertEqual(model.lastSubmittedText, "new")
    model.changed = { if model.state == .failed { currentFailed.fulfill() } }
    newContinuation?.resume()
    await fulfillment(of: [currentFailed], timeout: 2)
    XCTAssertEqual(model.state, .failed)
    XCTAssertFalse(model.error.isEmpty)
    model.stop()
    XCTAssertEqual(model.state, .idle)
    XCTAssertEqual(model.error, "")
  }
  func testGlobalShortcutsRegisterAndRouteOpenAndStop() {
    _ = NSApplication.shared
    var opens = 0
    var stops = 0
    let shortcuts = GlobalShortcuts(
      configuration: ShortcutConfiguration(
        open: HotKeyBinding(keyCode: UInt32(kVK_F17), modifiers: UInt32(controlKey | shiftKey)),
        stop: HotKeyBinding(keyCode: UInt32(kVK_F18), modifiers: UInt32(controlKey | shiftKey)),
        pause: HotKeyBinding(keyCode: UInt32(kVK_F19), modifiers: UInt32(controlKey | shiftKey))),
      open: { opens += 1 }, stop: { stops += 1 }
    )
    XCTAssertNil(shortcuts.error)
    XCTAssertEqual(shortcuts.registeredCount, 3)
    XCTAssertTrue(shortcuts.handle(1))
    XCTAssertTrue(shortcuts.handle(2))
    XCTAssertFalse(shortcuts.handle(99))
    XCTAssertEqual(opens, 1)
    XCTAssertEqual(stops, 1)
    let local = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [.control, .shift], timestamp: 0,
      windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
      isARepeat: false, keyCode: UInt16(kVK_F18))!
    XCTAssertTrue(shortcuts.handleLocal(local))
    XCTAssertEqual(stops, 2)
    var event: EventRef?
    XCTAssertEqual(
      CreateEvent(
        nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), GetCurrentEventTime(), 0,
        &event), noErr)
    if let event {
      defer { ReleaseEvent(event) }
      var id = EventHotKeyID(signature: 0x5768_6F73, id: 1)
      XCTAssertEqual(
        SetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
          MemoryLayout<EventHotKeyID>.size, &id), noErr)
      XCTAssertEqual(SendEventToEventTarget(event, GetEventDispatcherTarget()), noErr)
      XCTAssertEqual(opens, 2)
    }

  }
  func testFragmentedSpeechUpdatesPlayingStateOnce() async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: "short", withExtension: "mp3", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let model = makeModel(stream: { _, _, consume in
      for offset in stride(from: 0, to: data.count, by: 17) {
        try await consume(data.subdata(in: offset..<min(offset + 17, data.count)))
      }
    })
    let completed = expectation(description: "Audio drained")
    var states: [SpeechPhase] = []
    model.changed = {
      states.append(model.state)
      if model.state == .idle && states.contains(.speaking) { completed.fulfill() }
    }
    model.speak("Test")
    await fulfillment(of: [completed], timeout: 10)
    XCTAssertEqual(states.filter { $0 == .speaking }.count, 1)
    XCTAssertTrue(states.contains(.preparing))
    XCTAssertEqual(states.last, .idle)
  }
}
