import AppKit
import XCTest

@testable import Whoosh

@MainActor final class InputTests: XCTestCase {
  func testShiftReturnInsertsNewlineAndReturnSubmits() throws {
    let input = SpeechTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 20))
    input.string = "First"
    input.setSelectedRange(NSRange(location: 5, length: 0))
    var submissions = 0
    input.submit = { submissions += 1 }
    let newline = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [.shift], timestamp: 0, windowNumber: 0,
        context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false,
        keyCode: 36))
    input.keyDown(with: newline)
    XCTAssertEqual(input.string, "First\n")
    XCTAssertEqual(submissions, 0)
    let submit = try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
        context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false,
        keyCode: 36))
    input.keyDown(with: submit)
    XCTAssertEqual(submissions, 1)
    XCTAssertEqual(input.string, "First\n")
  }
  func testViewportSnapsToOneCompleteLine() throws {
    let input = SpeechTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
    let font = NSFont.systemFont(ofSize: 14)
    let height = ceil(input.layoutManager!.defaultLineHeight(for: font))
    let style = NSMutableParagraphStyle()
    style.minimumLineHeight = height
    style.maximumLineHeight = height
    input.textContainerInset = .zero
    input.string = "First line\nSecond line\nThird line"
    input.textStorage?.addAttributes(
      [.font: font, .paragraphStyle: style],
      range: NSRange(location: 0, length: input.string.utf16.count))
    let clip = LineClipView(frame: NSRect(x: 0, y: 0, width: 300, height: height))
    clip.documentView = input
    input.setSelectedRange(NSRange(location: 15, length: 0))
    let result = clip.constrainBoundsRect(NSRect(x: 0, y: 3, width: 300, height: height))
    let layout = try XCTUnwrap(input.layoutManager)
    let glyph = layout.glyphIndexForCharacter(at: 15)
    let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
    XCTAssertEqual(result.minY, fragment.minY, accuracy: 0.01)
    XCTAssertEqual(result.height, fragment.height, accuracy: 0.01)
  }
}
