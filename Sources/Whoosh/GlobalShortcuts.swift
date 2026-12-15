import AppKit
import Carbon
import Combine

struct HotKeyBinding: Codable, Equatable {
  var keyCode: UInt32
  var modifiers: UInt32
  static let pauseDefault = Self(keyCode: UInt32(kVK_ANSI_P), modifiers: agentModifiers)
  static let agentModifiers = UInt32(controlKey | optionKey | shiftKey | cmdKey)
  var displayName: String {
    var prefix = ""
    if modifiers & UInt32(controlKey) != 0 { prefix += "⌃" }
    if modifiers & UInt32(optionKey) != 0 { prefix += "⌥" }
    if modifiers & UInt32(shiftKey) != 0 { prefix += "⇧" }
    if modifiers & UInt32(cmdKey) != 0 { prefix += "⌘" }
    return prefix + Self.keyName(keyCode)
  }
  static func keyName(_ code: UInt32) -> String {
    let functionKeys = [
      kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11,
      kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
    if let index = functionKeys.firstIndex(of: Int(code)) { return "F\(index + 1)" }
    let names: [Int: String] = [
      kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Escape: "Escape",
      kVK_Delete: "Delete", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑",
      kVK_DownArrow: "↓", kVK_ANSI_Period: ".", kVK_ANSI_Comma: ",", kVK_ANSI_Slash: "/",
      kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=",
      kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\",
      kVK_ANSI_Grave: "`",
    ]
    if let name = names[Int(code)] { return name }
    let letters = [
      kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G,
      kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N,
      kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U,
      kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
    ]
    if let index = letters.firstIndex(of: Int(code)) { return String(UnicodeScalar(65 + index)!) }
    let digits = [
      kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
      kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]
    if let index = digits.firstIndex(of: Int(code)) { return String(index) }
    return "Key \(code)"
  }
  static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
    var value: UInt32 = 0
    for (flag, carbon) in [
      (NSEvent.ModifierFlags.control, controlKey), (.option, optionKey), (.shift, shiftKey),
      (.command, cmdKey),
    ] {
      if flags.contains(flag) { value |= UInt32(carbon) }
    }
    return value
  }
  func matches(_ event: NSEvent) -> Bool {
    UInt32(event.keyCode) == keyCode && Self.carbonModifiers(event.modifierFlags) == modifiers
  }
}
struct ShortcutConfiguration: Codable, Equatable {
  var open: HotKeyBinding
  var stop: HotKeyBinding
  var pause: HotKeyBinding
  init(open: HotKeyBinding, stop: HotKeyBinding, pause: HotKeyBinding = .pauseDefault) {
    self.open = open
    self.stop = stop
    self.pause = pause
  }
  private enum CodingKeys: String, CodingKey { case open, stop, pause }
  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    open = try values.decode(HotKeyBinding.self, forKey: .open)
    stop = try values.decode(HotKeyBinding.self, forKey: .stop)
    if let stored = try values.decodeIfPresent(HotKeyBinding.self, forKey: .pause) {
      pause = stored
    } else {
      let savedOpen = open, savedStop = stop
      pause = [kVK_ANSI_P, kVK_ANSI_R, kVK_ANSI_T].map {
        HotKeyBinding(keyCode: UInt32($0), modifiers: HotKeyBinding.agentModifiers)
      }.first { $0 != savedOpen && $0 != savedStop }!
    }
  }
  static let agentDefault = Self(
    open: HotKeyBinding(keyCode: UInt32(kVK_ANSI_W), modifiers: HotKeyBinding.agentModifiers),
    stop: HotKeyBinding(keyCode: UInt32(kVK_ANSI_S), modifiers: HotKeyBinding.agentModifiers))
}

@MainActor final class GlobalShortcuts: ObservableObject {
  private var handler: EventHandlerRef?
  private var localMonitor: Any?
  private var hotKeys: [EventHotKeyRef] = []
  private let open: () -> Void
  private let stop: () -> Void
  private let pause: () -> Void
  private let defaults: UserDefaults?
  @Published private(set) var configuration: ShortcutConfiguration
  @Published private(set) var error: String?
  private(set) var isSuspended = false
  var registeredCount: Int { hotKeys.count }
  var changed: (() -> Void)?
  init(
    configuration: ShortcutConfiguration = .agentDefault, defaults: UserDefaults? = nil,
    open: @escaping () -> Void, stop: @escaping () -> Void, pause: @escaping () -> Void = {}
  ) {
    self.open = open
    self.stop = stop
    self.pause = pause
    self.defaults = defaults
    self.configuration =
      defaults?.data(forKey: "shortcuts.v1").flatMap {
        try? JSONDecoder().decode(ShortcutConfiguration.self, from: $0)
      } ?? configuration
    localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      let handled = MainActor.assumeIsolated { self?.handleLocal(event) ?? false }
      return handled ? nil : event
    }
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let status = InstallEventHandler(
      GetEventDispatcherTarget(),
      { _, event, context in
        guard let event, let context else { return OSStatus(eventNotHandledErr) }
        var identifier = EventHotKeyID()
        let result = GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &identifier)
        guard result == noErr, identifier.signature == 0x5768_6F73 else {
          return OSStatus(eventNotHandledErr)
        }
        return MainActor.assumeIsolated {
          Unmanaged<GlobalShortcuts>.fromOpaque(context).takeUnretainedValue().handle(identifier.id)
            ? noErr : OSStatus(eventNotHandledErr)
        }
      }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    if status == noErr {
      error = register(self.configuration, allowPartial: true)
    } else {
      error = "Could not register shortcuts (\(status))."
    }
  }
  private func unregister() {
    for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
    hotKeys.removeAll()
  }
  private func register(_ value: ShortcutConfiguration, allowPartial: Bool = false) -> String? {
    guard value.open != value.stop, value.open != value.pause, value.stop != value.pause else {
      return "Open, Stop and Pause must use different shortcuts."
    }
    var failures: [String] = []
    for (id, binding) in [
      (UInt32(1), value.open), (UInt32(2), value.stop), (UInt32(3), value.pause),
    ] {
      var reference: EventHotKeyRef?
      let result = RegisterEventHotKey(
        binding.keyCode, binding.modifiers, EventHotKeyID(signature: 0x5768_6F73, id: id),
        GetEventDispatcherTarget(), 0, &reference)
      guard result == noErr, let reference else {
        let message = "\(binding.displayName) is unavailable (\(result))."
        if allowPartial {
          failures.append(message)
          continue
        }
        unregister()
        return message
      }
      hotKeys.append(reference)
    }
    return failures.isEmpty ? nil : failures.joined(separator: " ")
  }
  func suspend() {
    isSuspended = true
    unregister()
  }
  func resume() {
    guard isSuspended else { return }
    isSuspended = false
    error = register(configuration)
    changed?()
  }
  @discardableResult func apply(_ value: ShortcutConfiguration) -> Bool {
    unregister()
    isSuspended = false
    if let failure = register(value) {
      let restoreFailure = register(configuration)
      error = failure + (restoreFailure.map { " " + $0 } ?? " Previous shortcuts retained.")
      changed?()
      return false
    }
    configuration = value
    error = nil
    if let data = try? JSONEncoder().encode(value) { defaults?.set(data, forKey: "shortcuts.v1") }
    changed?()
    return true
  }
  func handleLocal(_ event: NSEvent) -> Bool {
    guard !isSuspended else { return false }
    let id: UInt32
    if configuration.open.matches(event) {
      id = 1
    } else if configuration.stop.matches(event) {
      id = 2
    } else if configuration.pause.matches(event) {
      id = 3
    } else {
      return false
    }
    if !event.isARepeat { handle(id) }
    return true
  }
  @discardableResult func handle(_ id: UInt32) -> Bool {
    guard !isSuspended else { return false }
    switch id {
    case 1:
      open()
      return true
    case 2:
      stop()
      return true
    case 3:
      pause()
      return true
    default: return false
    }
  }
  deinit {
    if let localMonitor { MainActor.assumeIsolated { NSEvent.removeMonitor(localMonitor) } }
    for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
    if let handler { RemoveEventHandler(handler) }
  }
}
