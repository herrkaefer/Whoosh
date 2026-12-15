import XCTest
@testable import Whoosh

final class PreparationTests: XCTestCase {
  private func fixture(_ name: String = "short") throws -> Data {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "mp3", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
  }
  private func requireOutput() throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
  }
  func testPreparedPlayerStaysSilentUntilFragmentedInputAndDrains() throws {
    try requireOutput()
    let player = try MP3Player(measure: true)
    try player.prepareForEdgeStream()
    Thread.sleep(forTimeInterval: 0.15)
    XCTAssertNil(player.firstSignalAt)
    XCTAssertNil(player.startedAt)
    let data = try fixture()
    let start = MP3Player.now
    for offset in stride(from: 0, to: data.count, by: 17) {
      try player.append(data.subdata(in: offset..<min(offset + 17, data.count)))
    }
    try player.finish()
    XCTAssertNotNil(player.firstSignalAt)
    XCTAssertGreaterThan(player.audioSeconds, 0.9)
    XCTAssertGreaterThan(MP3Player.now - start, 0.8)
  }
  func testPreparedPlayerCanPauseBeforeFirstPacketAndResume() throws {
    try requireOutput()
    let player = try MP3Player(measure: true)
    try player.prepareForEdgeStream()
    try player.setPaused(true)
    try player.append(fixture())
    Thread.sleep(forTimeInterval: 0.15)
    XCTAssertNil(player.firstSignalAt)
    try player.setPaused(false)
    try player.finish()
    XCTAssertNotNil(player.firstSignalAt)
  }
  func testPreparedPlayerUsesActualFormatWhenServiceFormatDiffers() throws {
    try requireOutput()
    let player = try MP3Player(measure: true)
    try player.prepareForEdgeStream()
    try player.append(fixture("short-44100"))
    try player.finish()
    XCTAssertNotNil(player.firstSignalAt)
    XCTAssertGreaterThan(player.audioSeconds, 0.9)
  }
  func testCancelledPreparationRejectsLaterPackets() throws {
    try requireOutput()
    let player = try MP3Player()
    try player.prepareForEdgeStream()
    player.cancel()
    XCTAssertThrowsError(try player.append(fixture())) { XCTAssertTrue($0 is CancellationError) }
  }
}

@MainActor final class ModelPreparationTests: XCTestCase {
  func testColdSubmitStartsConnectionBeforePlayerPreparationCompletesAndStopCancelsSpeech() async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let suite = "Whoosh.ParallelPreparationTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let playerStarted = expectation(description: "Player setup started")
    let connectionStarted = expectation(description: "Connection starts without waiting for player")
    let gate = DispatchSemaphore(value: 0)
    let model = Model(defaults: defaults, makePlayer: {
      playerStarted.fulfill()
      gate.wait()
      return try MP3Player()
    }, stream: { _, _, _ in XCTFail("Stopped preparation must not submit speech") },
      prepareConnection: { connectionStarted.fulfill() })
    model.speak("Cancelled before playback")
    let active = model.task
    await fulfillment(of: [playerStarted, connectionStarted], timeout: 2)
    model.stop()
    gate.signal()
    await active?.value
    XCTAssertEqual(model.state, .idle)
    XCTAssertNil(model.player)
    XCTAssertTrue(model.pending.isEmpty)
  }
  func testPreparationDoesNotSubmitTextAndIsConsumedOnce() async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    enum Failure: Error { case offline }
    let suite = "Whoosh.PreparationTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var preparations = 0
    var submitted: [String] = []
    let model = Model(defaults: defaults, stream: { text, _, _ in
      submitted.append(text)
      throw Failure.offline
    }, prepareConnection: { preparations += 1 })
    await model.prepareSpeech()
    await model.prepareSpeech()
    XCTAssertEqual(preparations, 1)
    XCTAssertTrue(submitted.isEmpty)
    XCTAssertEqual(model.state, .idle)
    let failed = expectation(description: "Normal failure after prepared submit")
    model.changed = { if model.state == .failed { failed.fulfill() } }
    model.speak("Prepared submission")
    await fulfillment(of: [failed], timeout: 3)
    XCTAssertEqual(submitted, ["Prepared submission"])
    await model.prepareSpeech()
    XCTAssertEqual(preparations, 2)
    model.stop()
    XCTAssertEqual(model.state, .idle)
  }
}
