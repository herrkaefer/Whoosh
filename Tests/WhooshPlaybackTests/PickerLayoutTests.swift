import AppKit
import SwiftEdgeTTS
import SwiftUI
import XCTest

@testable import Whoosh

@MainActor final class PickerLayoutTests: XCTestCase {
  func testSettingsKeepsThreeSelectorsWithinOneRow() throws {
    let suite = "Whoosh.SettingsLayoutTests.\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = Model(defaults: defaults)
    model.voices = [
      EdgeTTSVoice(
        shortName: "iu-Cans-CA-SiqiniqNeural", gender: "Female", contentCategories: "",
        voicePersonalities: "", locale: "iu-Cans-CA")
    ]
    model.locale = "iu-Cans-CA"
    let host = NSHostingView(rootView: SettingsView(model: model, back: {}))
    host.frame = NSRect(x: 0, y: 0, width: SettingsView.width, height: 34)
    host.layoutSubtreeIfNeeded()
    func buttons(_ view: NSView) -> [NSPopUpButton] {
      (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap(buttons)
    }
    let selectors = buttons(host)
    XCTAssertEqual(selectors.count, 3)
    for selector in selectors {
      let frame = selector.convert(selector.bounds, to: host)
      XCTAssertGreaterThanOrEqual(frame.minX, 0)
      XCTAssertLessThanOrEqual(frame.maxX, SettingsView.width)
      XCTAssertLessThanOrEqual(frame.height, 34)
    }
    XCTAssertEqual(
      selectors.first(where: { $0.accessibilityIdentifier() == "whoosh.requestPolicy" })?
        .titleOfSelectedItem, "Interrupt")
  }
  func testMultilingualSeparatorDoesNotChangeSelectedLanguage() throws {
    let root = CompactPicker(
      label: "Language", identifier: "whoosh.language",
      options: [("multilingual", "Multilingual"), ("en-US", "English")],
      selection: .constant("en-US"), separatorAfter: "multilingual"
    )
    .frame(width: 164, height: 22)
    let host = NSHostingView(rootView: root)
    host.frame = NSRect(x: 0, y: 0, width: 164, height: 22)
    host.layoutSubtreeIfNeeded()
    func buttons(_ view: NSView) -> [NSPopUpButton] {
      (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap(buttons)
    }
    let button = try XCTUnwrap(buttons(host).first)
    XCTAssertEqual(button.numberOfItems, 3)
    XCTAssertEqual(button.item(at: 0)?.title, "Multilingual")
    XCTAssertTrue(try XCTUnwrap(button.item(at: 1)).isSeparatorItem)
    XCTAssertEqual(button.titleOfSelectedItem, "English")
    XCTAssertEqual(button.selectedItem?.representedObject as? String, "en-US")
  }
  func testLongLanguageNameKeepsControlWidthAndFullMenuTitle() throws {
    let title = "Inuktitut (Unified Canadian Aboriginal Syllabics, Canada)"
    let root = CompactPicker(
      label: "Language", identifier: "whoosh.language",
      options: [("iu-Cans-CA", title)], selection: .constant("iu-Cans-CA")
    )
    .frame(width: 164, height: 22)
    let host = NSHostingView(rootView: root)
    host.frame = NSRect(x: 0, y: 0, width: 164, height: 22)
    host.layoutSubtreeIfNeeded()
    func buttons(_ view: NSView) -> [NSPopUpButton] {
      (view as? NSPopUpButton).map { [$0] } ?? view.subviews.flatMap(buttons)
    }
    let button = try XCTUnwrap(buttons(host).first)
    XCTAssertLessThanOrEqual(button.frame.width, 164)
    XCTAssertEqual(button.titleOfSelectedItem, title)
    XCTAssertEqual(button.cell?.lineBreakMode, .byTruncatingTail)
    XCTAssertEqual(button.accessibilityLabel(), "Language")
    XCTAssertEqual(button.accessibilityValue() as? String, title)
  }
}
