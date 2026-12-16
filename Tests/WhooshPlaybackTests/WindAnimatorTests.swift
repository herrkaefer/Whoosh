import AppKit
import XCTest
@testable import Whoosh

@MainActor final class WindAnimatorTests: XCTestCase {
  func testAnimationFollowsPlaybackAndReduceMotion() throws {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    defer { NSStatusBar.system.removeStatusItem(item) }
    let button = try XCTUnwrap(item.button)
    var reduceMotion = false
    let animator = WindAnimator(button: button, reduceMotion: { reduceMotion })
    defer { animator.stop() }
    animator.update(.speaking)
    XCTAssertTrue(animator.isAnimating)
    let first = try XCTUnwrap(button.image)
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    XCTAssertFalse(button.image === first, "Playing must advance the wind lines")
    XCTAssertTrue(try XCTUnwrap(button.image).isTemplate)

    animator.update(.paused)
    XCTAssertFalse(animator.isAnimating)
    let paused = button.image
    RunLoop.main.run(until: Date().addingTimeInterval(0.10))
    XCTAssertTrue(button.image === paused, "Paused playback must stop the timer")

    animator.update(.speaking)
    XCTAssertTrue(animator.isAnimating)
    reduceMotion = true
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    XCTAssertFalse(animator.isAnimating)
    XCTAssertNotNil(button.image)
    reduceMotion = false
    animator.update(.speaking)
    XCTAssertTrue(animator.isAnimating)
    for phase: SpeechPhase in [.idle, .preparing, .failed] {
      animator.update(phase)
      XCTAssertFalse(animator.isAnimating)
      XCTAssertNotNil(button.image)
    }
  }
}
