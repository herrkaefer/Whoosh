import AppKit

/// Shared vector artwork for the application icon and monochrome status item.
public enum WindMark {
  public static func draw(in rect: NSRect, color: NSColor, progress: Double? = nil) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let transform = NSAffineTransform()
    let scale = min(rect.width, rect.height) / 32
    transform.translateX(by: rect.midX - 16 * scale, yBy: rect.midY - 16 * scale)
    transform.scale(by: scale)
    transform.concat()
    color.setStroke()

    let upper = trail([
      knot(4.6, 21.9, -15, outgoing: 2.6),
      knot(12.2, 20.9, 0, incoming: 2.6, outgoing: 2.8),
      knot(19.5, 23.2, 27, incoming: 2.5, outgoing: 2.4),
      knot(25.3, 26.4, 0, incoming: 2.3, outgoing: 1.58),
      knot(28.2, 23.55, -90, incoming: 1.58, outgoing: 1.48),
      knot(25.55, 20.9, 180, incoming: 1.48, outgoing: 1.00),
      knot(23.6, 22.05, 132, incoming: 0.94),
    ])
    stroke(upper, width: 2.25, progress: progress)

    let middle = trail([
      knot(2.6, 15.9, -18, outgoing: 2.8),
      knot(11.4, 14.1, 0, incoming: 3.0, outgoing: 3.2),
      knot(20.4, 16.3, 13, incoming: 2.8, outgoing: 2.5),
      knot(26.4, 17.2, 0, incoming: 2.2, outgoing: 1.63),
      knot(29.35, 14.25, -90, incoming: 1.63, outgoing: 1.52),
      knot(26.6, 11.5, 180, incoming: 1.52, outgoing: 1.05),
      knot(24.5, 12.75, 132, incoming: 0.98),
    ])
    stroke(middle, width: 2.55, progress: progress)

    let lower = trail([
      knot(7.2, 9.9, -14, outgoing: 2.1),
      knot(12.8, 9.0, 0, incoming: 2.1, outgoing: 2.1),
      knot(17.6, 9.75, 9, incoming: 1.8, outgoing: 1.6),
      knot(21.2, 10.0, 0, incoming: 1.5, outgoing: 1.55),
      knot(24.0, 7.2, -90, incoming: 1.55, outgoing: 1.45),
      knot(21.4, 4.6, 180, incoming: 1.45, outgoing: 1.00),
      knot(19.4, 5.8, 132, incoming: 0.94),
    ])
    stroke(lower, width: 2.15, progress: progress)
  }

  private struct Knot {
    let point: NSPoint
    let angle: CGFloat
    let incoming: CGFloat
    let outgoing: CGFloat
  }

  private static func knot(
    _ x: CGFloat, _ y: CGFloat, _ angle: CGFloat,
    incoming: CGFloat = 0, outgoing: CGFloat = 0
  ) -> Knot {
    Knot(point: NSPoint(x: x, y: y), angle: angle, incoming: incoming, outgoing: outgoing)
  }

  private static func trail(_ knots: [Knot]) -> NSBezierPath {
    let path = NSBezierPath()
    guard let first = knots.first else { return path }
    path.move(to: first.point)
    for (start, end) in zip(knots, knots.dropFirst()) {
      let startAngle = start.angle * .pi / 180
      let endAngle = end.angle * .pi / 180
      path.curve(
        to: end.point,
        controlPoint1: NSPoint(
          x: start.point.x + cos(startAngle) * start.outgoing,
          y: start.point.y + sin(startAngle) * start.outgoing),
        controlPoint2: NSPoint(
          x: end.point.x - cos(endAngle) * end.incoming,
          y: end.point.y - sin(endAngle) * end.incoming))
    }
    return path
  }

  private static func stroke(
    _ original: NSBezierPath, width: CGFloat, progress: Double?
  ) {
    let path: NSBezierPath
    if let progress {
      // All three lines grow together, hold briefly, then vanish at the loop boundary.
      let phase = progress.truncatingRemainder(dividingBy: 1)
      let t = min(1, max(0, (phase - 0.08) / 0.77))
      path = prefix(original, fraction: CGFloat(t * t * (3 - 2 * t)))
    } else {
      path = original
    }
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    path.stroke()
  }

  /// Trim along the curve's length so the curl grows with the line, rather than
  /// being revealed by a rectangular mask. All artwork here is one open contour.
  private static func prefix(_ path: NSBezierPath, fraction: CGFloat) -> NSBezierPath {
    path.flatness = 0.08
    let flattened = path.flattened
    var points: [NSPoint] = []
    var point = NSPoint.zero
    for index in 0..<flattened.elementCount {
      flattened.element(at: index, associatedPoints: &point)
      points.append(point)
    }
    let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
    let total = lengths.reduce(0, +)
    let result = NSBezierPath()
    guard fraction > 0 else { return result }
    let upper = total * fraction
    var distance: CGFloat = 0
    var started = false
    for (index, length) in lengths.enumerated() {
      defer { distance += length }
      guard length > 0, distance < upper else { continue }
      let a = points[index]
      let b = points[index + 1]
      func interpolate(_ fraction: CGFloat) -> NSPoint {
        NSPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
      }
      if !started {
        result.move(to: a)
        started = true
      }
      result.line(to: interpolate(min(1, (upper - distance) / length)))
    }
    return result
  }

}
