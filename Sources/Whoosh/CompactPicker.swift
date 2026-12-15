import AppKit
import SwiftUI

/// Keep selected titles within their allotted width while menus retain full names.
struct CompactPicker: NSViewRepresentable {
  final class Button: NSPopUpButton {
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }
    override var intrinsicContentSize: NSSize {
      NSSize(width: NSView.noIntrinsicMetric, height: super.intrinsicContentSize.height)
    }
  }
  let label: String
  let identifier: String
  let options: [(value: String, title: String)]
  @Binding var selection: String
  var separatorAfter: String? = nil

  final class Coordinator: NSObject {
    var parent: CompactPicker
    init(_ parent: CompactPicker) { self.parent = parent }
    @objc func select(_ sender: NSPopUpButton) {
      guard let value = sender.selectedItem?.representedObject as? String else { return }
      parent.selection = value
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> Button {
    let button = Button(frame: .zero, pullsDown: false)
    button.isBordered = false
    button.controlSize = .small
    button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    button.cell?.lineBreakMode = .byTruncatingTail
    button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    button.target = context.coordinator
    button.action = #selector(Coordinator.select(_:))
    return button
  }
  func updateNSView(_ button: Button, context: Context) {
    context.coordinator.parent = self
    let titles = options.flatMap { option -> [String] in
      option.value == separatorAfter ? [option.title, ""] : [option.title]
    }
    if button.itemTitles != titles {
      button.removeAllItems()
      for option in options {
        button.addItem(withTitle: option.title)
        button.lastItem?.representedObject = option.value
        if option.value == separatorAfter { button.menu?.addItem(.separator()) }
      }
    }
    if let item = button.itemArray.first(where: { ($0.representedObject as? String) == selection })
    {
      button.select(item)
      button.toolTip = item.title
      button.setAccessibilityValue(item.title)
    }
    button.setAccessibilityLabel(label)
    button.setAccessibilityIdentifier(identifier)
  }
}
