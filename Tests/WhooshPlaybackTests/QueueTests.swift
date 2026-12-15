import XCTest

@testable import Whoosh

@MainActor final class QueueTests: XCTestCase {
  enum Failure: Error { case test }
  func testQueueOrderVoiceSnapshotsAndStopClearsPending() async throws {
    let suite = "Whoosh.QueueTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var gates: [String: CheckedContinuation<Void, Never>] = [:]
    var started: [(String, String)] = []
    let a = expectation(description: "A started")
    let b = expectation(description: "B started")
    let c = expectation(description: "C started")
    let model = Model(
      defaults: defaults,
      stream: { text, voice, _ in
        started.append((text, voice))
        await withCheckedContinuation {
          gates[text] = $0
          ["A": a, "B": b, "C": c][text]?.fulfill()
        }
        throw Failure.test
      })
    XCTAssertEqual(model.requestPolicy, .interrupt)
    model.requestPolicy = .queue
    model.speak("A")
    await fulfillment(of: [a], timeout: 2)
    model.voice = "en-US-JennyNeural"
    model.speak("B")
    model.speak("C")
    XCTAssertEqual(model.pending.map(\.text), ["B", "C"])
    model.voice = "zh-CN-XiaoxiaoNeural"
    gates["A"]?.resume()
    await fulfillment(of: [b], timeout: 2)
    XCTAssertEqual(started.map { $0.0 }, ["A", "B"])
    XCTAssertEqual(started.last?.1, "en-US-JennyNeural")
    XCTAssertEqual(model.error, "")
    XCTAssertEqual(model.state, .preparing)
    gates["B"]?.resume()
    await fulfillment(of: [c], timeout: 2)
    XCTAssertEqual(started.map { $0.0 }, ["A", "B", "C"])
    XCTAssertEqual(started.last?.1, "en-US-JennyNeural")
    model.speak("D")
    model.stop()
    gates["C"]?.resume()
    for _ in 0..<5 { await Task.yield() }
    XCTAssertTrue(model.pending.isEmpty)
    XCTAssertEqual(model.state, .idle)
    XCTAssertEqual(started.count, 3)
    XCTAssertEqual(Model(defaults: defaults).requestPolicy, .queue)
  }
  func testInterruptDiscardsOlderQueuedRequests() async throws {
    let suite = "Whoosh.InterruptTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var gates: [String: CheckedContinuation<Void, Never>] = [:]
    var started: [String] = []
    let first = expectation(description: "First started")
    let latest = expectation(description: "Latest started")
    let model = Model(
      defaults: defaults,
      stream: { text, _, _ in
        started.append(text)
        await withCheckedContinuation {
          gates[text] = $0
          (text == "first" ? first : latest).fulfill()
        }
        throw Failure.test
      })
    model.requestPolicy = .queue
    model.speak("first")
    await fulfillment(of: [first], timeout: 2)
    model.speak("queued")
    model.requestPolicy = .interrupt
    model.speak("latest")
    await fulfillment(of: [latest], timeout: 2)
    gates["first"]?.resume()
    for _ in 0..<5 { await Task.yield() }
    XCTAssertEqual(started, ["first", "latest"])
    XCTAssertTrue(model.pending.isEmpty)
    XCTAssertEqual(model.state, .preparing)
    XCTAssertEqual(model.error, "")
    model.stop()
    gates["latest"]?.resume()
  }
  func testQueuedAudioWaitsUntilPreviousOutputDrains() async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_PLAYBACK_TESTS"] == "1" else {
      throw XCTSkip("Requires audio output")
    }
    let suite = "Whoosh.AudioQueueTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let url = try XCTUnwrap(
      Bundle.module.url(forResource: "short", withExtension: "mp3", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    var started: [(String, TimeInterval)] = []
    let finished = expectation(description: "Two utterances drained")
    let model = Model(
      defaults: defaults,
      stream: { text, _, consume in
        started.append((text, MP3Player.now))
        try await consume(data)
      })
    model.requestPolicy = .queue
    model.changed = { if model.state == .idle && started.count == 2 { finished.fulfill() } }
    await model.prepareSpeech()
    model.speak("A")
    model.speak("B")
    await fulfillment(of: [finished], timeout: 10)
    XCTAssertEqual(started.map { $0.0 }, ["A", "B"])
    XCTAssertGreaterThan(started[1].1 - started[0].1, 0.8)
    XCTAssertTrue(model.pending.isEmpty)
  }
}
