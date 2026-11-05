import AppKit

// Draws the app icon: the budget capsule, about two-thirds filled (UI guideline 6). Flat colours, no gradient.
// Usage: swift scripts/make-icon.swift <output.iconset>
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // macOS icon grid: the artwork sits inside an 824/1024 rounded square.
    let inset = s * 100 / 1024
    let tile = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    NSColor(srgbRed: 0xF4/255, green: 0xF4/255, blue: 0xF6/255, alpha: 1).setFill()
    NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225).fill()
    let capW = tile.width * 0.68, capH = tile.width * 0.2
    let cap = NSRect(x: tile.midX - capW / 2, y: tile.midY - capH / 2, width: capW, height: capH)
    NSColor(srgbRed: 60/255, green: 60/255, blue: 67/255, alpha: 0.16).setFill()
    NSBezierPath(roundedRect: cap, xRadius: capH / 2, yRadius: capH / 2).fill()
    NSColor(srgbRed: 0x2A/255, green: 0x78/255, blue: 0xD6/255, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: cap.minX, y: cap.minY, width: cap.width * 0.66, height: capH), xRadius: capH / 2, yRadius: capH / 2).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64), ("icon_128x128", 128),
                   ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512), ("icon_512x512", 512), ("icon_512x512@2x", 1024)] {
    try render(px).write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
