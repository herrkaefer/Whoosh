import Foundation

enum SpeechPhase: String {
  case idle = "Idle"
  case preparing = "Generating speech"
  case speaking = "Speaking"
  case paused = "Paused"
  case failed = "Speech failed"
  var isActive: Bool { self == .preparing || self == .speaking || self == .paused }
  var symbol: String? {
    switch self {
    case .idle: return nil
    case .preparing: return "hourglass"
    case .speaking: return "waveform"
    case .paused: return "pause.fill"
    case .failed: return "exclamationmark.triangle.fill"
    }
  }
}

enum RequestPolicy: String, CaseIterable {
  case interrupt = "Interrupt"
  case queue = "Queue"
}
struct SpeechRequest {
  let text: String
  let voice: String
}
