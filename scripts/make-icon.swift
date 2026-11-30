// Draws the Ledge app icon (check resting on a ledge) at every macOS size.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func draw(px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: 824pt artwork inside a 1024pt canvas, with a soft drop shadow.
    let inset = s * 100 / 1024
    let tile = CGRect(x: inset, y: inset * 1.15, width: s - inset * 2, height: s - inset * 2)
    let radius = tile.width * 0.225
    let path = CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(path)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [NSColor(srgbRed: 0.36, green: 0.66, blue: 0.96, alpha: 1).cgColor,
                  NSColor(srgbRed: 0.12, green: 0.37, blue: 0.82, alpha: 1).cgColor] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
    ctx.restoreGState()

    // Artwork in a 100-unit space inside the tile (y up).
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: tile.minX + tile.width * x / 100, y: tile.minY + tile.height * (100 - y) / 100)
    }
    let unit = tile.width / 100
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.96).cgColor)
    let ledge = CGRect(x: p(18, 0).x, y: p(0, 71).y, width: 64 * unit, height: 7 * unit)
    ctx.addPath(CGPath(roundedRect: ledge, cornerWidth: 3.5 * unit, cornerHeight: 3.5 * unit, transform: nil))
    ctx.fillPath()

    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(8.5 * unit)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: p(32, 46))
    ctx.addLine(to: p(44, 58))
    ctx.addLine(to: p(69, 29))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try draw(px: base * scale).write(to: out.appendingPathComponent(name))
    }
}
print("Wrote \(out.path)")
