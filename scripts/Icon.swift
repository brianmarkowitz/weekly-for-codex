import Cocoa

@main
enum Icon {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = size * scale
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                let factor = CGFloat(pixels) / 100
                let transform = NSAffineTransform()
                transform.scale(by: factor)
                transform.concat()
                let tile = NSBezierPath(roundedRect: NSRect(x: 7, y: 7, width: 86, height: 86), xRadius: 20, yRadius: 20)
                NSGradient(starting: NSColor(srgbRed: 0.08, green: 0.25, blue: 0.51, alpha: 1),
                           ending: NSColor(srgbRed: 0.04, green: 0.66, blue: 0.66, alpha: 1))!.draw(in: tile, angle: 60)
                Gauge.draw(in: NSRect(x: 16, y: 17, width: 68, height: 68), color: .white)
                NSGraphicsContext.restoreGraphicsState()
                let suffix = scale == 1 ? "" : "@2x"
                let path = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
                try bitmap.representation(using: .png, properties: [:])!.write(to: path)
            }
        }
    }
}
