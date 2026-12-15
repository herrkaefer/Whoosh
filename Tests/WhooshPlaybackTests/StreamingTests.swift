import SwiftEdgeTTS
import XCTest

@testable import Whoosh

final class StreamingTests: XCTestCase {
  func testLiveChineseStreamProducesNonSilentOutput() async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_LIVE_TESTS"] == "1" else {
      throw XCTSkip("Set WHOOSH_LIVE_TESTS=1 for online synthesis")
    }
    let player = try MP3Player(measure: true)
    defer { player.stop() }
    try await EdgeTTSService().stream(text: "你好，这是流式朗读测试。", voice: "zh-CN-XiaoxiaoNeural") {
      try player.append($0)
    }
    try player.finish()
    XCTAssertNotNil(player.firstSignalAt)
    XCTAssertGreaterThan(player.audioSeconds, 0)
  }
  func testCancelledPlayerRejectsFurtherInput() throws {
    let player = try MP3Player()
    player.cancel()
    XCTAssertThrowsError(try player.append(Data([0]))) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertThrowsError(try player.finish()) { XCTAssertTrue($0 is CancellationError) }
  }
  func testCancellationInterruptsPlaybackDrain() throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: "short", withExtension: "mp3", subdirectory: "Fixtures"))
    let player = try MP3Player()
    try player.append(Data(contentsOf: url))
    let start = Date()
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) { player.cancel() }
    XCTAssertThrowsError(try player.finish()) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
  }
  func testPauseAndResumePreserveBufferedSpeech() throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: "short", withExtension: "mp3", subdirectory: "Fixtures"))
    let player = try MP3Player(measure: true)
    defer { player.stop() }
    try player.append(Data(contentsOf: url))
    let signalDeadline = Date().addingTimeInterval(2)
    while player.firstSignalAt == nil && Date() < signalDeadline {
      Thread.sleep(forTimeInterval: 0.01)
    }
    XCTAssertNotNil(player.firstSignalAt)
    try player.setPaused(true)
    XCTAssertTrue(player.isPaused)
    let resume = expectation(description: "Resumed")
    let start = Date()
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.4) {
      do { try player.setPaused(false) } catch { XCTFail("Resume failed: \(error)") }
      resume.fulfill()
    }
    try player.finish()
    wait(for: [resume], timeout: 2)
    XCTAssertFalse(player.isPaused)
    XCTAssertNotNil(player.firstSignalAt)
    XCTAssertGreaterThan(Date().timeIntervalSince(start), 1.2)
  }
  func testStopWhilePausedCancelsDrain() throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: "short", withExtension: "mp3", subdirectory: "Fixtures"))
    let player = try MP3Player()
    try player.setPaused(true)
    try player.append(Data(contentsOf: url))
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { player.cancel() }
    let start = Date()
    XCTAssertThrowsError(try player.finish()) { XCTAssertTrue($0 is CancellationError) }
    XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
  }
  func testEmptyStreamFails() throws {
    let player = try MP3Player()
    XCTAssertThrowsError(try player.finish())
  }
}
