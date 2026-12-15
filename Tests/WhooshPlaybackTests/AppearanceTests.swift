import AppKit
import SwiftUI
import XCTest
@testable import Whoosh

@MainActor final class AppearanceTests: XCTestCase {
  private func color(_ value: CGColor?) throws -> NSColor {
    try XCTUnwrap(value.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) })
  }
  func testPanelResolvesLayerColorsAcrossLiveAppearanceChanges() throws {
    let panel = CompactPanel()
    let controller = NSViewController()
    controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 34))
    panel.contentViewController = controller
    let surface = try XCTUnwrap(controller.view.superview)
    let window = try XCTUnwrap(surface.window)
    XCTAssertNil(window.appearance, "Panel must inherit the application/system appearance")
    XCTAssertNil(surface.appearance)
    var brightness: [CGFloat] = []
    for name: NSAppearance.Name in [.aqua, .darkAqua, .aqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua] {
      let appearance = try XCTUnwrap(NSAppearance(named: name))
      window.appearance = appearance
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
      surface.displayIfNeeded()
      var expectedBackground: CGColor?
      var expectedBorder: CGColor?
      appearance.performAsCurrentDrawingAppearance {
        expectedBackground = NSColor.textBackgroundColor.withAlphaComponent(0.90).cgColor
        expectedBorder = NSColor.separatorColor.cgColor
      }
      let actual = try color(surface.layer?.backgroundColor)
      let expected = try color(expectedBackground)
      XCTAssertEqual(actual.redComponent, expected.redComponent, accuracy: 0.001)
      XCTAssertEqual(actual.alphaComponent, expected.alphaComponent, accuracy: 0.001)
      XCTAssertEqual(try color(surface.layer?.borderColor).redComponent,
        try color(expectedBorder).redComponent, accuracy: 0.001)
      brightness.append(actual.redComponent)
    }
    XCTAssertGreaterThan(brightness[0], brightness[1])
    XCTAssertEqual(brightness[0], brightness[2], accuracy: 0.001)
    window.appearance = nil
  }
  func testSettingsAndNativePickersInheritPanelAppearance() throws {
    let suite = "Whoosh.AppearanceTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = NSHostingController(rootView: SettingsView(model: Model(defaults: defaults), back: {}))
    let panel = CompactPanel()
    panel.contentViewController = controller
    panel.contentSize = NSSize(width: SettingsView.width, height: 34)
    let window = try XCTUnwrap(controller.view.window)
    func pickers(_ view: NSView) -> [NSPopUpButton] {
      (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap(pickers)
    }
    for name: NSAppearance.Name in [.aqua, .darkAqua] {
      window.appearance = NSAppearance(named: name)
      controller.view.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
      let controls = pickers(controller.view)
      XCTAssertEqual(controls.count, 3)
      for control in controls {
        XCTAssertNil(control.appearance)
        XCTAssertEqual(control.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), name)
      }
    }
  }
}
