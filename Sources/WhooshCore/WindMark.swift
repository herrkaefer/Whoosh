import AppKit

/// Shared vector artwork for the application icon and monochrome status item.
public enum WindMark {
  public static func draw(in rect: NSRect, color: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let transform = NSAffineTransform()
    let scale = min(rect.width, rect.height) / 32
    transform.translateX(by: rect.midX - 16 * scale, yBy: rect.midY - 16 * scale)
    transform.scale(by: scale)
    transform.concat()
    color.setStroke()

    let upper = NSBezierPath()
    upper.move(to: NSPoint(x: 4.8, y: 22))
    upper.curve(
      to: NSPoint(x: 21.3, y: 23),
      controlPoint1: NSPoint(x: 10.5, y: 19.4), controlPoint2: NSPoint(x: 17.5, y: 19.5))
    upper.curve(
      to: NSPoint(x: 27.6, y: 24.1),
      controlPoint1: NSPoint(x: 25.2, y: 28.8), controlPoint2: NSPoint(x: 30.2, y: 28.2))
    upper.curve(
      to: NSPoint(x: 24.4, y: 23.7),
      controlPoint1: NSPoint(x: 26.7, y: 22.6), controlPoint2: NSPoint(x: 25.1, y: 22.5))
    stroke(upper, width: 2.25)

    let middle = NSBezierPath()
    middle.move(to: NSPoint(x: 2.5, y: 16.2))
    middle.curve(
      to: NSPoint(x: 22.3, y: 16.9),
      controlPoint1: NSPoint(x: 9.5, y: 12.4), controlPoint2: NSPoint(x: 15.8, y: 16.1))
    middle.curve(
      to: NSPoint(x: 29.6, y: 13.1),
      controlPoint1: NSPoint(x: 28.5, y: 18.2), controlPoint2: NSPoint(x: 32, y: 16.3))
    middle.curve(
      to: NSPoint(x: 26.2, y: 13),
      controlPoint1: NSPoint(x: 28.5, y: 11), controlPoint2: NSPoint(x: 26.3, y: 11.4))
    stroke(middle, width: 2.55)

    let lower = NSBezierPath()
    lower.move(to: NSPoint(x: 7.3, y: 9.7))
    lower.curve(
      to: NSPoint(x: 19, y: 9.4),
      controlPoint1: NSPoint(x: 11.6, y: 7.7), controlPoint2: NSPoint(x: 15.2, y: 10.7))
    lower.curve(
      to: NSPoint(x: 22.5, y: 4.2),
      controlPoint1: NSPoint(x: 23.8, y: 8), controlPoint2: NSPoint(x: 25.5, y: 4))
    lower.curve(
      to: NSPoint(x: 20.2, y: 6.1),
      controlPoint1: NSPoint(x: 20.3, y: 3.9), controlPoint2: NSPoint(x: 19.2, y: 4.8))
    stroke(lower, width: 2.15)
  }

  private static func stroke(_ path: NSBezierPath, width: CGFloat) {
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
  }
}
