import AppKit
import XCTest

@testable import Whoosh

@MainActor final class PanelPositionTests: XCTestCase {
  func testCentersBelowIconAndClampsOnlyAtScreenEdge() {
    let screen = NSRect(x: 0, y: 0, width: 1440, height: 875)
    let size = NSSize(width: 440, height: 34)
    let anchor = NSRect(x: 900, y: 875, width: 24, height: 25)
    let frame = CompactPanel.anchoredFrame(anchor: anchor, size: size, bounds: screen)
    XCTAssertEqual(frame.midX, anchor.midX)
    XCTAssertEqual(frame.maxY, anchor.minY - 4)
    let edge = CompactPanel.anchoredFrame(
      anchor: NSRect(x: 1410, y: 875, width: 24, height: 25), size: size, bounds: screen)
    XCTAssertEqual(edge.maxX, screen.maxX - 6)
  }
  func testSecondaryScreenUsesItsOwnCoordinates() {
    let bounds = NSRect(x: -1920, y: 100, width: 1920, height: 1055)
    let anchor = NSRect(x: -1000, y: 1155, width: 24, height: 25)
    let frame = CompactPanel.anchoredFrame(
      anchor: anchor, size: NSSize(width: 440, height: 34), bounds: bounds)
    XCTAssertEqual(frame.midX, anchor.midX)
    XCTAssertEqual(frame.maxY, 1151)
    XCTAssertTrue(bounds.contains(frame))
  }
  func testFirstPresentationTracksAnchorWindowMovingAfterShow() throws {
    let screen = try XCTUnwrap(NSScreen.main)
    let host = NSWindow(
      contentRect: NSRect(x: screen.frame.midX, y: screen.visibleFrame.maxY, width: 24, height: 24),
      styleMask: [.borderless], backing: .buffered, defer: false)
    host.isReleasedWhenClosed = false
    let anchor = NSView(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
    host.contentView = anchor
    let panel = CompactPanel()
    defer {
      panel.performClose(nil)
      host.close()
    }
    panel.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    host.setFrameOrigin(NSPoint(x: screen.frame.midX - 150, y: screen.visibleFrame.maxY))
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    let actualAnchor = host.convertToScreen(anchor.convert(anchor.bounds, to: nil))
    let expected = CompactPanel.anchoredFrame(
      anchor: actualAnchor, size: NSSize(width: 440, height: 34), bounds: screen.visibleFrame)
    XCTAssertTrue(panel.isShown)
    XCTAssertEqual(panel.frame.minX, expected.minX, accuracy: 1)
    XCTAssertEqual(panel.frame.maxY, expected.maxY, accuracy: 1)
    panel.performClose(nil)
    panel.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    XCTAssertTrue(panel.isShown)
    XCTAssertEqual(panel.frame.minX, expected.minX, accuracy: 1)
  }
}
