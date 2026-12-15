import SwiftEdgeTTS
import XCTest

@testable import Whoosh

@MainActor final class LatencyTests: XCTestCase {
  func testSubmitToFirstNonSilentOutput() async throws {
    try await measure(prepared: false)
  }
  func testPreparedSubmitToFirstNonSilentOutput() async throws {
    try await measure(prepared: true)
  }
  private func measure(prepared: Bool) async throws {
    guard ProcessInfo.processInfo.environment["WHOOSH_LATENCY_TESTS"] == "1" else {
      throw XCTSkip("Opt-in online latency measurement")
    }
    let suite = "Whoosh.LatencyTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    var samples: [[String: Double]] = []
    for _ in 0..<3 {
      let service = EdgeTTSService()
      var output: MP3Player?
      var firstAudio: TimeInterval?
      let done = expectation(description: "Speech output complete")
      let model = Model(
        defaults: defaults,
        makePlayer: {
          let player = try MP3Player(measure: true)
          output = player
          return player
        },
        stream: { text, voice, consume in
          try await service.stream(text: text, voice: voice) { data in
            if firstAudio == nil { firstAudio = MP3Player.now }
            try await consume(data)
          }
        }, prepareConnection: { try await service.prepareConnection() })
      if prepared {
        await model.prepareSpeech()
        try await Task.sleep(nanoseconds: 400_000_000)
      }
      var began = false
      model.changed = {
        if model.state == .preparing { began = true }
        if began && (model.state == .idle || model.state == .failed) { done.fulfill() }
      }
      let start = MP3Player.now
      model.speak("你好，这是朗读延迟测试。")
      await fulfillment(of: [done], timeout: 90)
      XCTAssertEqual(model.state, .idle, model.error)
      let player = try XCTUnwrap(output)
      samples.append([
        "firstAudioSeconds": try XCTUnwrap(firstAudio) - start,
        "queueStartSeconds": try XCTUnwrap(player.startedAt) - start,
        "firstNonSilentOutputSeconds": try XCTUnwrap(player.firstSignalAt) - start,
      ])
    }
    let json = try JSONSerialization.data(withJSONObject: samples, options: [.sortedKeys])
    print("WHOOSH_LATENCY_\(prepared ? "PREPARED" : "COLD") " + String(decoding: json, as: UTF8.self))
  }
}
