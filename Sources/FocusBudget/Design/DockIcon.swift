import AppKit
import FBCore

/// App icon variants from the shop (spec G5): the capsule of the app icon in another light, drawn from the same scenes.
/// They show in the Dock while the app is open. The icon in Finder stays the original.
@MainActor
enum DockIcon {
    private static var made: [String: CGImage] = [:]
    private static var shown: String?

    static func show(_ id: String?) {
        guard id != shown else { return }
        shown = id
        NSApplication.shared.applicationIconImage = id.flatMap { image($0, side: 512, margin: 0.098) }.map { NSImage(cgImage: $0, size: NSSize(width: 512, height: 512)) }
    }

    /// `margin` is the empty edge the Dock expects around an icon, as a share of the side.
    static func image(_ id: String, side: Int, margin: CGFloat = 0) -> CGImage? {
        let key = "\(id) \(side) \(margin)"
        if let i = made[key] { return i }
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        // The drawing uses a 512 frame, y down.
        let s = CGFloat(side) * (1 - 2 * margin) / 512, edge = CGFloat(side) * margin
        ctx.translateBy(x: edge, y: CGFloat(side) - edge); ctx.scaleBy(x: s, y: -s)
        ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 512, height: 512), cornerWidth: 115, cornerHeight: 115, transform: nil)); ctx.clip()
        draw(ctx, mood: ["icon-dawn": SceneMood.dawn, "icon-dusk": .dusk, "icon-night": .night][id])
        made[key] = ctx.makeImage()
        return made[key]
    }

    private static func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
    }

    /// Without a light the capsule floats on plain paper.
    private static func draw(_ ctx: CGContext, mood: SceneMood?) {
        let ink = rgb(0x0E0E0E), white = rgb(mood == .night ? 0xEAE7E0 : 0xFFFFFF), ring = mood == nil ? ink : rgb(0xFFFFFF)
        ctx.setFillColor(rgb(0xF3F1EC)); ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
        if let mood, let art = ScenePicture.art(mood) {
            let frame = CGRect(x: -604, y: -266, width: 1720, height: 1075), c = max(frame.width / CGFloat(art.width), frame.height / CGFloat(art.height))
            let w = CGFloat(art.width) * c, h = CGFloat(art.height) * c
            ctx.saveGState()
            ctx.translateBy(x: frame.midX, y: frame.midY); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(art, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            ctx.restoreGState()
        }
        let body = CGRect(x: 184, y: 70, width: 144, height: 372), tube = CGPath(roundedRect: body, cornerWidth: 72, cornerHeight: 72, transform: nil)
        func tilted(_ draw: () -> Void) {
            ctx.saveGState()
            ctx.translateBy(x: 256, y: 372); ctx.rotate(by: 18 * .pi / 180); ctx.translateBy(x: -256, y: -372)
            draw()
            ctx.restoreGState()
        }
        func filled(_ parts: [(CGRect, CGColor)]) {
            ctx.addPath(tube); ctx.setFillColor(white); ctx.fillPath()
            ctx.saveGState(); ctx.addPath(tube); ctx.clip()
            for (r, colour) in parts { ctx.setFillColor(colour); ctx.fill(r) }
            ctx.restoreGState()
        }
        // The reflection, then the rings, then the capsule above the water line.
        ctx.saveGState()
        ctx.setAlpha(mood == nil ? 0.12 : 0.26); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.translateBy(x: 0, y: 744); ctx.scaleBy(x: 1, y: -1)
        tilted { filled([(CGRect(x: 184, y: 262, width: 144, height: 180), ink)]) }
        ctx.endTransparencyLayer(); ctx.restoreGState()
        ctx.setLineWidth(7)
        for (rx, ry, a) in [(136, 22, 0.8), (204, 36, 0.4)] as [(CGFloat, CGFloat, CGFloat)] {
            ctx.setStrokeColor(ring.copy(alpha: mood == nil ? a * 0.5 : a)!)
            ctx.strokeEllipse(in: CGRect(x: 250 - rx, y: 374 - ry, width: 2 * rx, height: 2 * ry))
        }
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: 512, height: 372))
        tilted {
            filled([(CGRect(x: 184, y: 254, width: 144, height: 190), ink), (CGRect(x: 184, y: 206, width: 144, height: 48), rgb(mood == .night ? 0xFF3B47 : 0xE8202C)),
                    (CGRect(x: 284, y: 60, width: 44, height: 390), rgb(0x0E0E0E, 0.1))])
            ctx.addPath(tube); ctx.setStrokeColor(ink); ctx.setLineWidth(18); ctx.strokePath()
            ctx.setStrokeColor(rgb(0x0E0E0E, 0.18)); ctx.setLineWidth(16); ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 214, y: 146)); ctx.addLine(to: CGPoint(x: 214, y: 182)); ctx.strokePath()
        }
        ctx.restoreGState()
    }
}
