import AppKit

@main struct DrawIcon {
  static func main() throws {
    let directory = CommandLine.arguments[1]
    for size in [16, 32, 64, 128, 256, 512, 1024] {
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
      let scale = CGFloat(size) / 1024
      let transform = NSAffineTransform()
      transform.scale(by: scale)
      transform.concat()
      let background = NSBezierPath(
        roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 200, yRadius: 200)
      NSGradient(
        starting: NSColor(calibratedRed: 0.04, green: 0.30, blue: 0.65, alpha: 1),
        ending: NSColor(calibratedRed: 0.12, green: 0.80, blue: 0.83, alpha: 1))!.draw(
          in: background, angle: 45)
      WindMark.draw(in: NSRect(x: 178, y: 188, width: 668, height: 668), color: .white)
      NSGraphicsContext.restoreGraphicsState()
      let data = bitmap.representation(using: .png, properties: [:])!
      let name = size == 1024 ? "icon_512x512@2x.png" : "icon_\(size)x\(size).png"
      try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
      if size >= 32 && size <= 512 {
        try data.write(
          to: URL(fileURLWithPath: directory).appendingPathComponent(
            "icon_\(size/2)x\(size/2)@2x.png"))
      }
    }

  }
}
