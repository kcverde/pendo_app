import AppKit

// Draw the same pencil mark at each macOS icon resolution.
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                xRadius: 186, yRadius: 186)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30,
                      color: NSColor.black.withAlphaComponent(0.3).cgColor)
        NSColor.black.setFill()
        tile.fill()
        ctx.restoreGState()
        let top = NSColor(srgbRed: 0.21, green: 0.36, blue: 0.35, alpha: 1)
        let base = NSColor(srgbRed: 0.055, green: 0.14, blue: 0.17, alpha: 1)
        NSGradient(starting: base, ending: top)!.draw(in: tile, angle: 80)
        let paper = NSColor(srgbRed: 1, green: 0.97, blue: 0.88, alpha: 1)
        paper.setFill()
        NSBezierPath(roundedRect: NSRect(x: 446, y: 244, width: 314, height: 46),
                     xRadius: 23, yRadius: 23).fill()
        ctx.translateBy(x: 254, y: 254)
        ctx.rotate(by: .pi / 4)
        let nib = NSBezierPath()
        nib.move(to: .zero)
        nib.line(to: NSPoint(x: 142, y: -85))
        nib.line(to: NSPoint(x: 142, y: 85))
        nib.close()
        nib.fill()
        NSBezierPath(rect: NSRect(x: 174, y: -85, width: 405, height: 170)).fill()
        NSColor(srgbRed: 1, green: 0.69, blue: 0.30, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 611, y: -85, width: 124, height: 170),
                     xRadius: 30, yRadius: 30).fill()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        let file = "icon_\(size)x\(size)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(file))
    }
}
