import AppKit
import SwiftEdgeTTS
import SwiftUI
import WhooshCore

@MainActor final class Model: ObservableObject {
  @Published var voices: [EdgeTTSVoice] = []
  @Published var error = ""
  @Published var state: SpeechPhase = .idle
  @Published var catalogError = ""
  private(set) var lastSubmittedText: String?
  private let stream: StreamOperation
  private let makePlayer: () throws -> MP3Player
  private let service: EdgeTTSService?
  private let prepareConnection: () async throws -> Void
  private var preparedPlayer: Task<MP3Player?, Never>?
  private var connectionPreparation: Task<Void, Never>?
  private var preparationExpiry: Task<Void, Never>?
  private let defaults: UserDefaults
  @Published var requestPolicy: RequestPolicy {
    didSet { defaults.set(requestPolicy.rawValue, forKey: "requestPolicy") }
  }
  private(set) var pending: [SpeechRequest] = []
  typealias StreamOperation = (String, String, (Data) async throws -> Void) async throws -> Void
  @Published var loading = false
  @Published var locale: String {
    didSet {
      defaults.set(locale, forKey: "locale")
      let saved = defaults.string(forKey: "voice.\(locale)")
      let available = VoiceCatalog.voices(voices, locale: locale)
      voice =
        available.first(where: { $0.shortName == saved })?.shortName
        ?? available.first?.shortName ?? (voices.isEmpty ? saved ?? "" : "")
    }
  }
  @Published var voice: String {
    didSet { defaults.set(voice, forKey: "voice.\(locale)") }
  }
  var task: Task<Void, Never>?
  var player: MP3Player?
  var generation = UUID()
  var changed: (() -> Void)?
  init(
    defaults: UserDefaults = .standard,
    makePlayer: @escaping () throws -> MP3Player = { try MP3Player() },
    stream: StreamOperation? = nil,
    prepareConnection: (() async throws -> Void)? = nil
  ) {
    self.makePlayer = makePlayer
    self.defaults = defaults
    self.requestPolicy =
      RequestPolicy(rawValue: defaults.string(forKey: "requestPolicy") ?? "") ?? .interrupt
    let service = EdgeTTSService()
    self.service = stream == nil ? service : nil
    self.stream = stream ?? { text, voice, consume in
      try await service.stream(text: text, voice: voice, onAudio: consume)
    }
    self.prepareConnection = prepareConnection ?? (stream == nil ? {
      try await service.prepareConnection()
    } : {})
    let savedLocale = defaults.string(forKey: "locale") ?? "zh-CN"
    locale = savedLocale
    voice = defaults.string(forKey: "voice.\(savedLocale)") ?? "zh-CN-XiaoxiaoNeural"
    if let data = defaults.data(forKey: "catalog"),
      let cached = try? JSONDecoder().decode([EdgeTTSVoice].self, from: data)
    {
      voices = cached
    }
    if voice.localizedCaseInsensitiveContains("Multilingual"), locale != VoiceCatalog.multilingual {
      let selectedVoice = voice
      locale = VoiceCatalog.multilingual
      voice = selectedVoice
    }
  }
  func load() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    do {
      voices = VoiceCatalog.unique(try await EdgeTTSService().getAvailableVoices(languageCode: nil))
      defaults.set(try JSONEncoder().encode(voices), forKey: "catalog")
      if !VoiceCatalog.locales(voices).contains(locale) {
        locale = VoiceCatalog.locales(voices).first ?? "zh-CN"
      }
      if !VoiceCatalog.voices(voices, locale: locale).contains(where: { $0.shortName == voice }) {
        voice = VoiceCatalog.voices(voices, locale: locale).first?.shortName ?? ""
      }
      catalogError = ""
    } catch { self.catalogError = "Could not load voices. \(error.localizedDescription)" }
  }
  /// A single, bounded preparation shared by opening input and returning from Settings.
  /// Failure stays silent here: submitting always retains the normal cold-start path.
  func prepareSpeech() async {
    startPreparation()
    _ = await preparedPlayer?.value
    await connectionPreparation?.value
  }
  private func startPreparation() {
    if preparedPlayer == nil {
      let factory = makePlayer
      preparedPlayer = Task.detached(priority: .userInitiated) {
        do {
          let player = try factory()
          try player.prepareForEdgeStream()
          if Task.isCancelled { player.cancel(); return nil }
          return player
        } catch { return nil }
      }
      connectionPreparation = Task { try? await prepareConnection() }
      preparationExpiry = Task { [weak self] in
        do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
        self?.cancelPreparation()
      }
    }
  }
  func cancelPreparation() {
    preparationExpiry?.cancel()
    preparationExpiry = nil
    preparedPlayer?.cancel()
    preparedPlayer = nil
    connectionPreparation?.cancel()
    connectionPreparation = nil
    if let service { Task { await service.cancelPreparedConnection() } }
  }
  func stop(clearPreparation: Bool = true) {
    if clearPreparation { cancelPreparation() }
    pending.removeAll()
    generation = UUID()
    task?.cancel()
    player?.cancel()
    task = nil
    player = nil
    lastSubmittedText = nil
    state = .idle
    error = ""
    changed?()
  }
  func togglePause() {
    guard let player, state == .speaking || state == .paused else { return }
    do {
      let pause = state != .paused
      try player.setPaused(pause)
      state = pause ? .paused : .speaking
      changed?()
    } catch {
      stop()
      self.error = error.localizedDescription
      state = .failed
      changed?()
    }
  }
  func preview() {
    let sampleLocale =
      locale == VoiceCatalog.multilingual
      ? voices.first(where: { $0.shortName == voice })?.locale ?? "en-US" : locale
    let sample = VoiceCatalog.previewText(locale: sampleLocale)
    speak(sample)
  }
  @discardableResult func speak(_ text: String) -> Bool {
    guard VoiceCatalog.validText(text) else { return false }
    guard !voice.isEmpty else {
      stop()
      error = "Choose a voice in Settings."
      state = .failed
      changed?()
      return false
    }
    let request = SpeechRequest(text: text, voice: voice)
    if requestPolicy == .queue && state.isActive {
      pending.append(request)
      changed?()
      return true
    }
    stop(clearPreparation: false)
    begin(request)
    return true
  }
  private func begin(_ request: SpeechRequest) {
    generation = UUID()
    error = ""
    lastSubmittedText = request.text
    state = .preparing
    changed?()
    let token = generation
    let text = request.text
    let selected = request.voice
    // Also cover immediate submission, expired preparation and the next queued item.
    // Open the network connection while the output device starts, rather than waiting for bytes.
    startPreparation()
    let prepared = preparedPlayer
    preparedPlayer = nil
    connectionPreparation = nil
    preparationExpiry?.cancel()
    preparationExpiry = nil
    task = Task {
      guard generation == token, !Task.isCancelled else { return }
      do {
        let warmed = await prepared?.value
        guard generation == token, !Task.isCancelled else { return }
        let output = try warmed ?? makePlayer()
        player = output
        defer { output.stop() }
        // Decode and drain on a dedicated serial executor, never the UI thread.
        let worker = PlaybackWorker(output)
        var reportedPlaying = false
        try await stream(text, selected) { data in
          let started = try await worker.append(data)
          if started && !reportedPlaying {
            reportedPlaying = true
            await MainActor.run {
              if self.generation == token && self.state == .preparing {
                self.state = .speaking
                self.changed?()
              }
            }
          }
        }
        try await worker.finish()
        if generation == token { complete(error: nil) }
      } catch {
        if generation == token { complete(error: error is CancellationError ? nil : error) }
      }
    }
  }
  private func complete(error failure: Error?) {
    player = nil
    task = nil
    if let failure {
      error = failure.localizedDescription
      state = .failed
    } else {
      error = ""
      state = .idle
      lastSubmittedText = nil
    }
    if !pending.isEmpty {
      begin(pending.removeFirst())
    } else {
      if failure != nil {
        NSAccessibility.post(
          element: NSApplication.shared, notification: .announcementRequested,
          userInfo: [.announcement: error, .priority: NSAccessibilityPriorityLevel.high.rawValue])
      }
      changed?()
    }
  }
}
actor PlaybackWorker {
  let player: MP3Player
  init(_ player: MP3Player) { self.player = player }
  func append(_ data: Data) throws -> Bool {
    try player.append(data)
    return player.startedAt != nil
  }
  func finish() throws { try player.finish() }
}
struct SettingsView: View {
  static let width: CGFloat = 674
  @ObservedObject var model: Model
  let back: () -> Void
  var configureShortcuts: () -> Void = {}
  var body: some View {
    HStack(spacing: 8) {
      Button(action: back) { Image(systemName: "chevron.left") }
        .frame(width: 22, height: 22)
        .accessibilityLabel("Back to text").accessibilityIdentifier("whoosh.back")
      CompactPicker(
        label: "Language", identifier: "whoosh.language",
        options: model.voices.isEmpty
          ? [(model.locale, VoiceCatalog.languageTitle(model.locale))]
          : VoiceCatalog.locales(model.voices).map {
            ($0, VoiceCatalog.languageTitle($0))
          },
        selection: $model.locale,
        separatorAfter: VoiceCatalog.locales(model.voices).count > 1
          ? VoiceCatalog.multilingual : nil
      ).frame(width: 164)
      CompactPicker(
        label: "Voice", identifier: "whoosh.voice",
        options: model.voices.isEmpty
          ? [(model.voice, model.voice)]
          : VoiceCatalog.voices(model.voices, locale: model.locale).map {
            (
              $0.shortName,
              $0.shortName.replacingOccurrences(of: $0.locale + "-", with: "")
                .replacingOccurrences(of: "Neural", with: "")
            )
          },
        selection: $model.voice
      ).frame(width: 104)
      Button {
        model.preview()
      } label: {
        Image(systemName: "play.fill")
      }
      .frame(width: 22, height: 22)
      .accessibilityLabel("Preview voice").accessibilityIdentifier("whoosh.preview")
      .disabled(model.voice.isEmpty)
      CompactPicker(
        label: "New request handling", identifier: "whoosh.requestPolicy",
        options: RequestPolicy.allCases.map { ($0.rawValue, $0.rawValue) },
        selection: Binding(
          get: { model.requestPolicy.rawValue },
          set: { if let policy = RequestPolicy(rawValue: $0) { model.requestPolicy = policy } })
      )
      .frame(width: 96)
      Button(action: configureShortcuts) { Image(systemName: "keyboard") }
        .frame(width: 22, height: 22).accessibilityLabel("Keyboard shortcuts")
        .accessibilityIdentifier("whoosh.shortcuts")
      Group {
        if model.loading {
          ProgressView().controlSize(.small)
        } else if !model.catalogError.isEmpty {
          Button {
            Task { await model.load() }
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .help(model.catalogError).accessibilityLabel(
            "Retry loading voices. " + model.catalogError
          )
          .accessibilityIdentifier("whoosh.retry")
        } else {
          Color.clear.accessibilityHidden(true)
        }
      }.frame(width: 18, height: 22)
      Spacer(minLength: 20)
      if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
        Text(version)
          .font(.system(size: 10))
          .foregroundStyle(.secondary)
          .fixedSize()
          .accessibilityLabel("Version \(version)")
          .accessibilityIdentifier("whoosh.version")
      }
      Button {
        NSApplication.shared.terminate(nil)
      } label: {
        Image(systemName: "power")
      }
      .frame(width: 22, height: 22)
      .accessibilityLabel("Quit Whoosh").accessibilityIdentifier("whoosh.quit")
    }.buttonStyle(.borderless).controlSize(.small).padding(.horizontal, 10).frame(
      width: Self.width, height: 34)

  }
}
@MainActor final class FocusButton: NSButton {
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 48 {
      window?.makeFirstResponder(
        event.modifierFlags.contains(.shift) ? previousKeyView : nextKeyView)
    } else {
      super.keyDown(with: event)
    }
  }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSTextViewDelegate {
  let model: Model
  init(model: Model) {
    self.model = model
    super.init()
  }
  override convenience init() { self.init(model: Model()) }
  var shortcuts: GlobalShortcuts?
  let generating = NSProgressIndicator()
  var item: NSStatusItem!
  let popover = CompactPanel()
  let input = SpeechTextView()
  let scroll = NSScrollView()
  let stopButton = FocusButton()
  var gear: FocusButton!
  let action = FocusButton()
  var inputController: NSViewController!
  var previous: NSRunningApplication?
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.target = self
    item.button?.action = #selector(toggle)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    item.button?.setAccessibilityLabel("Whoosh")
    item.button?.setAccessibilityIdentifier("whoosh.statusItem")
    let controller = NSViewController()
    controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 34))
    let font = NSFont.systemFont(ofSize: 14)
    let lineHeight = ceil(input.layoutManager!.defaultLineHeight(for: font))
    scroll.frame = NSRect(x: 12, y: floor((34 - lineHeight) / 2), width: 342, height: lineHeight)
    scroll.contentView = LineClipView(frame: scroll.bounds)
    input.frame = scroll.bounds
    input.isRichText = false
    input.font = font
    let paragraph = NSMutableParagraphStyle()
    paragraph.minimumLineHeight = lineHeight
    paragraph.maximumLineHeight = lineHeight
    input.defaultParagraphStyle = paragraph
    input.typingAttributes = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.textColor]
    input.textColor = .textColor
    input.insertionPointColor = .textColor
    input.submit = { [weak self] in self?.submit() }
    input.drawsBackground = false
    input.textContainerInset = .zero
    scroll.drawsBackground = false
    scroll.borderType = .noBorder
    input.delegate = self
    input.isAutomaticQuoteSubstitutionEnabled = false
    input.isAutomaticDashSubstitutionEnabled = false
    input.textContainer?.widthTracksTextView = true
    input.autoresizingMask = [.width]
    input.setAccessibilityLabel("Text to speak")
    input.setAccessibilityIdentifier("whoosh.textInput")
    scroll.documentView = input
    controller.view.addSubview(scroll)
    action.frame = NSRect(x: 360, y: 6, width: 22, height: 22)
    action.target = self
    action.action = #selector(performAction)
    action.isBordered = false
    controller.view.addSubview(action)
    gear = FocusButton(
      image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")!,
      target: self, action: #selector(showSettings))
    gear.frame = NSRect(x: 398, y: 6, width: 22, height: 22)
    gear.isBordered = false
    gear.setAccessibilityLabel("Settings")
    gear.setAccessibilityIdentifier("whoosh.settings")
    controller.view.addSubview(gear)
    stopButton.frame = NSRect(x: 360, y: 6, width: 22, height: 22)
    stopButton.image = NSImage(
      systemSymbolName: "stop.fill", accessibilityDescription: "Stop speaking")
    stopButton.isBordered = false
    stopButton.target = self
    stopButton.action = #selector(stop)
    stopButton.setAccessibilityLabel("Stop speaking")
    stopButton.setAccessibilityIdentifier("whoosh.stop")
    controller.view.addSubview(stopButton)
    generating.style = .spinning
    generating.controlSize = .small
    generating.frame = NSRect(x: 328, y: 6, width: 22, height: 22)
    generating.setAccessibilityLabel("Generating speech")
    generating.setAccessibilityIdentifier("whoosh.generating")
    controller.view.addSubview(generating)
    input.nextKeyView = action
    action.nextKeyView = gear
    gear.nextKeyView = input
    inputController = controller
    popover.contentViewController = controller
    shortcuts = GlobalShortcuts(
      defaults: .standard, open: { [weak self] in self?.openInput() },
      stop: { [weak self] in self?.model.stop() },
      pause: { [weak self] in self?.model.togglePause() })
    shortcuts?.changed = { [weak self] in self?.refresh() }
    model.changed = { [weak self] in self?.refresh() }
    refresh()
    let menu = NSMenu()
    let appMenu = NSMenuItem()
    menu.addItem(appMenu)
    let submenu = NSMenu()
    submenu.addItem(
      withTitle: "Quit Whoosh", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appMenu.submenu = submenu
    NSApp.mainMenu = menu
    let editItem = NSMenuItem()
    editItem.title = "Edit"
    menu.addItem(editItem)
    let edit = NSMenu(title: "Edit")
    editItem.submenu = edit
    for (title, selector, key) in [
      ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
      ("Paste", #selector(NSText.paste(_:)), "v"),
      ("Select All", #selector(NSText.selectAll(_:)), "a"),
    ] { edit.addItem(withTitle: title, action: selector, keyEquivalent: key) }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !popover.isShown { toggle() }
    return true
  }
  func refresh() {
    let active = model.state.isActive
    item.button?.image =
      model.state.symbol.flatMap {
        NSImage(systemSymbolName: $0, accessibilityDescription: model.state.rawValue)
      } ?? Self.mark(active: false)
    let status =
      model.state.rawValue + (model.pending.isEmpty ? "" : " · \(model.pending.count) queued")
    item.button?.toolTip = "Whoosh"
    item.button?.setAccessibilityValue(
      model.error.isEmpty ? status : "Error: \(model.error)")
    let paused = model.state == .paused
    let label = active ? (paused ? "Resume speaking" : "Pause speaking") : "Speak"
    action.image = NSImage(
      systemSymbolName: active && !paused ? "pause.fill" : "play.fill",
      accessibilityDescription: label)
    action.setAccessibilityLabel(label)
    action.setAccessibilityIdentifier(
      active ? (paused ? "whoosh.resume" : "whoosh.pause") : "whoosh.speak")
    action.isEnabled = model.state != .preparing
    action.isHidden = model.state == .preparing
    generating.isHidden = model.state != .preparing
    if model.state == .preparing {
      generating.startAnimation(nil)
    } else {
      generating.stopAnimation(nil)
    }
    action.contentTintColor = model.state == .failed ? .systemOrange : .labelColor
    stopButton.isHidden = !active
    action.frame.origin.x = active ? 328 : 360
    scroll.frame.size.width = active ? 310 : 342
    input.nextKeyView = model.state == .preparing ? stopButton : action
    action.nextKeyView = active ? stopButton : gear
    stopButton.nextKeyView = gear
    action.toolTip = model.error.isEmpty ? label : "Speech failed: " + model.error
    action.setAccessibilityValue(model.error.isEmpty ? model.state.rawValue : model.error)
    if !active && !model.error.isEmpty {
      action.image =
        NSImage(
          systemSymbolName: "exclamationmark.triangle.fill",
          accessibilityDescription: "Retry speech")
        ?? NSImage(
          systemSymbolName: "exclamationmark.triangle.fill",
          accessibilityDescription: "Retry speech")
      action.setAccessibilityLabel("Retry speech. " + model.error)
      action.setAccessibilityIdentifier("whoosh.retrySpeech")
    }
  }
  static func mark(active: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      WindMark.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18), color: .labelColor)
      if active {
        NSColor.labelColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: 13, y: 1, width: 3, height: 3)).fill()
      }
      return true
    }
    image.isTemplate = true
    return image
  }
  @objc func toggle() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      showSettings()
      return
    }
    if popover.isShown {
      popover.performClose(nil)
      return
    }
    openInput()
  }
  func openInput() {
    Task { await model.prepareSpeech() }
    popover.contentViewController = inputController
    popover.contentSize = NSSize(width: 440, height: 34)
    previous = NSWorkspace.shared.frontmostApplication
    popover.show(relativeTo: item.button!.bounds, of: item.button!, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeFirstResponder(input)
  }
  func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(NSResponder.insertNewline(_:)), !textView.hasMarkedText() {
      submit()
      return true
    }
    if selector == #selector(NSResponder.insertTab(_:)) {
      textView.window?.makeFirstResponder(input.nextKeyView)
      NSAccessibility.post(
        element: input.nextKeyView ?? action, notification: .focusedUIElementChanged)
      return true
    }
    if selector == #selector(NSResponder.insertBacktab(_:)) {
      textView.window?.makeFirstResponder(textView.previousKeyView)
      return true
    }
    if selector == #selector(NSResponder.cancelOperation(_:)) {
      popover.performClose(nil)
      return true
    }
    return false
  }
  func textDidChange(_ notification: Notification) {
    // Renew expired preparation during a long edit, without sending draft text.
    guard popover.isShown else { return }
    Task { await model.prepareSpeech() }
  }
  func submit() {
    guard model.speak(input.string) else { return }
    input.string = ""
    input.setSelectedRange(NSRange(location: 0, length: 0))
    input.undoManager?.removeAllActions()
    popover.performClose(nil)
    previous?.activate(options: [])
  }
  @objc func performAction() {
    if model.state == .failed && !VoiceCatalog.validText(input.string),
      let text = model.lastSubmittedText
    {
      model.speak(text)
    } else if model.state.isActive {
      model.togglePause()
    } else {
      submit()
    }
  }
  @objc func stop() { model.stop() }
  @objc func showSettings() {
    Task { await model.load() }
    let controller = NSHostingController(
      rootView: SettingsView(
        model: model, back: { [weak self] in self?.showInput() },
        configureShortcuts: { [weak self] in self?.showShortcutSettings() }))
    popover.contentViewController = controller
    popover.contentSize = NSSize(width: SettingsView.width, height: 34)
    if !popover.isShown {
      popover.show(relativeTo: item.button!.bounds, of: item.button!, preferredEdge: .minY)
    }
  }
  func showShortcutSettings() {
    guard let shortcuts else { return }
    popover.contentViewController = NSHostingController(
      rootView: ShortcutSettingsView(
        shortcuts: shortcuts, back: { [weak self] in self?.showSettings() }))
    popover.contentSize = NSSize(width: SettingsView.width, height: 34)
  }
  func showInput() {
    Task { await model.prepareSpeech() }
    popover.contentViewController = inputController
    popover.contentSize = NSSize(width: 440, height: 34)
    input.window?.makeFirstResponder(input)
  }
  func applicationWillTerminate(_ notification: Notification) { model.stop() }
}
MainActor.assumeIsolated {
  let app = NSApplication.shared
  let delegate = AppDelegate()
  app.delegate = delegate
  withExtendedLifetime(delegate) { app.run() }
}
