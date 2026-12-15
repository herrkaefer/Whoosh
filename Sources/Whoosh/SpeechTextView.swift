import AppKit

/// Clips to an exact line fragment, including when AppKit scrolls the caret.
@MainActor final class SpeechTextView: NSTextView {
  var submit: (() -> Void)?
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 36 || event.keyCode == 76, !hasMarkedText() {
      if event.modifierFlags.contains(.shift) {
        insertText("\n", replacementRange: selectedRange())
      } else {
        submit?()
      }
      return
    }
    super.keyDown(with: event)
  }
}
@MainActor final class LineClipView: NSClipView {
  override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
    var result = super.constrainBoundsRect(proposedBounds)
    guard let text = documentView as? NSTextView, let layout = text.layoutManager,
      let container = text.textContainer
    else { return result }
    layout.ensureLayout(for: container)
    let position = min(text.selectedRange().location, text.string.utf16.count)
    let y: CGFloat
    if position == text.string.utf16.count, layout.extraLineFragmentTextContainer != nil {
      y = layout.extraLineFragmentRect.minY
    } else if layout.numberOfGlyphs > 0 {
      let glyph = layout.glyphIndexForCharacter(
        at: min(position, max(0, text.string.utf16.count - 1)))
      y = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
    } else {
      y = 0
    }
    result.origin.y = y + text.textContainerInset.height
    return result
  }
}
