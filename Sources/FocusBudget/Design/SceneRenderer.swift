import AppKit
import FBCore

/// The still art for one light, cropped to a view the way CSS `object-fit: cover` does.
struct ScenePicture {
    /// Stored upside down, so it draws upright in a flipped view without a transform for every row of water.
    let image: CGImage
    let size: CGSize
    let horizon: CGFloat

    /// - focus: which part stays in view when the art is larger than the view, 0 to 1 on each axis.
    init?(mood: SceneMood, size: CGSize, scale: CGFloat, focus: CGPoint) {
        guard size.width >= 1, size.height >= 1, let art = Self.art(mood) else { return nil }
        let iw = CGFloat(art.width), ih = CGFloat(art.height), c = max(size.width / iw, size.height / ih)
        let ox = (iw * c - size.width) * focus.x, oy = (ih * c - size.height) * focus.y
        guard let ctx = CGContext(data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        ctx.scaleBy(x: 1, y: -1)      // upside down, with the top of the crop on the bitmap's bottom row
        ctx.draw(art, in: CGRect(x: -ox, y: oy - ih * c, width: iw * c, height: ih * c))
        guard let made = ctx.makeImage() else { return nil }
        image = made; self.size = size
        horizon = max(0, Self.waterline * ih * c - oy)
    }

    /// Height of the far shore in the art, as a fraction from the top.
    static let waterline: CGFloat = 0.625

    /// Works in the app bundle (Contents/Resources/Scenes) and for a bare `swift run` binary.
    static func art(_ mood: SceneMood) -> CGImage? {
        let name = "Scenes/islands-\(mood.rawValue).webp"
        let beside = Bundle.main.bundleURL.appendingPathComponent("FocusBudget_FocusBudget.bundle")
        let places = [Bundle.main.resourceURL, beside, beside.appendingPathComponent("Contents/Resources")].compactMap { $0?.appendingPathComponent(name) }
        for url in places {
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) { return img }
        }
        return nil
    }
}

/// Draws one frame. The context has its origin at the top left with y pointing down.
enum SceneRenderer {
    private struct Ink { let line: NSColor, glow: NSColor, fish: NSColor, belly: NSColor, leaf: NSColor }
    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    private static let dawn = Ink(line: rgb(0x4A4254), glow: rgb(0xFFFAEC), fish: rgb(0x51777B), belly: rgb(0xF0E6D2), leaf: rgb(0x8A9A5B))
    private static let day = Ink(line: rgb(0x283E42), glow: rgb(0xFFFAEC), fish: rgb(0x51777B), belly: rgb(0xF0E6D2), leaf: rgb(0x8A9A5B))
    private static let dusk = Ink(line: rgb(0x2C1A28), glow: rgb(0xFFC496), fish: rgb(0x7C5566), belly: rgb(0xF0E6D2), leaf: rgb(0xC9785A))
    private static let night = Ink(line: rgb(0xCDDAE4), glow: rgb(0xBED2E1), fish: rgb(0x6E8797), belly: rgb(0xB9CBD4), leaf: rgb(0x8A9A5B))
    private static let black = rgb(0x0E0E0E)

    static func drawStill(_ g: CGContext, _ p: ScenePicture) {
        g.interpolationQuality = .none
        g.draw(p.image, in: CGRect(origin: .zero, size: p.size))
    }

    static func draw(_ g: CGContext, _ p: ScenePicture, _ s: SceneLife) {
        drawStill(g, p)
        guard s.hasWater else { return }
        water(g, p, s)
        guard !s.waterOnly else { return }
        let ink: Ink = switch s.mood { case .dawn: dawn; case .day: day; case .dusk: dusk; case .night: night }
        g.setLineCap(.round); g.setLineJoin(.round)
        glints(g, s, ink)
        if s.gust > 0.03 { wind(g, s, ink) }
        leaves(g, s, ink)
        if s.mood == .night { nightSky(g, s) } else { flock(g, s, ink) }
        if let f = s.fish { fish(g, s, f, ink) }
        g.setFillColor(ink.glow.withAlphaComponent(0.9).cgColor)
        for d in s.drops { g.fillEllipse(in: circle(d.x, d.y, d.radius)) }
        rings(g, s, ink)
    }

    /// One thin row at a time.
    private static func water(_ g: CGContext, _ p: ScenePicture, _ s: SceneLife) {
        let rowHeight = s.height > 600 ? 3.0 : 2.0
        var y = s.horizon.rounded(.down)
        while y < s.height {
            let m = s.waterShift(y: y)
            g.saveGState()
            g.clip(to: CGRect(x: 0, y: y, width: s.width, height: rowHeight))
            g.draw(p.image, in: CGRect(x: m.dx, y: -m.dy, width: s.width, height: s.height))
            g.restoreGState()
            y += rowHeight
        }
    }

    private static func glints(_ g: CGContext, _ s: SceneLife, _ ink: Ink) {
        let t = s.time, water = s.height - s.horizon
        for i in 0..<26 {
            let n = Double(i), sparkle = sin(t * (0.7 + Double(i % 5) * 0.13) + n * 2.4)
            guard sparkle >= 0.25 else { continue }
            let q = (n * 0.618).truncatingRemainder(dividingBy: 1), y = s.horizon + water * (0.1 + q * 0.88), z = (0.3 + q) * s.unit
            let x = (n * 137.5 + t * (4 + s.gust * 34) * (0.4 + q)).truncatingRemainder(dividingBy: s.width + 80) - 40
            g.setStrokeColor(ink.glow.withAlphaComponent((sparkle - 0.25) * (0.36 + s.gust * 0.3) * (s.mood == .night ? 0.5 : 1)).cgColor)
            g.setLineWidth(1.1 * z + 0.3)
            curve(g, (x, y), (x + 9 * z, y - 1.6 * z), (x + 20 * z, y))
        }
    }

    private static func wind(_ g: CGContext, _ s: SceneLife, _ ink: Ink) {
        let t = s.time, u = s.unit, front = (s.gustAge ?? 0) / 3.6 * (s.width + 260) - 130
        for i in 0..<46 {
            let n = Double(i), q = 0.06 + (n * 0.618).truncatingRemainder(dividingBy: 1) * 0.9
            let y = s.horizon + (s.height - s.horizon) * q, z = (0.35 + q) * u
            let x = front + (Double((i * 97) % 300) - 150) * u * (0.6 + q), length = (5 + Double(i % 5) * 2.2) * z
            g.setStrokeColor(ink.glow.withAlphaComponent(0.62 * s.gust * (0.5 + 0.5 * sin(t * 9 + n * 1.9)) * (s.mood == .night ? 0.6 : 1)).cgColor)
            g.setLineWidth(1.2 * z)
            curve(g, (x - length, y), (x, y - 2.4 * z), (x + length, y))
        }
        guard s.mood != .night else { return }
        g.setLineCap(.butt)
        for i in 0..<3 {
            let n = Double(i), y = s.horizon * (0.36 + n * 0.19), x = front + 60 - n * 110, length = (120 + n * 34) * u
            var last: CGPoint?
            for j in 0...26 {
                let q = Double(j) / 26, curl = max(0, q - 0.74) / 0.26
                let p = CGPoint(x: x - length + q * length * 1.9 - (i == 1 ? curl * curl * length * 0.52 : 0),
                                y: y + sin(q * 7 + n + t * 1.6) * 6 * u * (1 - curl) - (i == 1 ? sin(curl * .pi * 0.95) * 24 * u : 0))
                if let last {
                    g.setStrokeColor(CGColor(gray: 1, alpha: sin(q * .pi) * 0.62 * s.gust))
                    g.setLineWidth(0.6 + sin(q * .pi) * 1.5)
                    g.strokeLineSegments(between: [last, p])
                }
                last = p
            }
        }
        g.setLineCap(.round)
    }

    private static func leaves(_ g: CGContext, _ s: SceneLife, _ ink: Ink) {
        g.setFillColor(ink.leaf.cgColor)
        for l in s.leaves {
            g.saveGState()
            g.translateBy(x: l.x, y: l.y); g.rotate(by: sin(l.phase * 0.8) * 1.2)
            let w = l.radius * 1.7, h = l.radius * (0.5 + abs(cos(l.phase)))
            g.move(to: CGPoint(x: -w, y: 0))
            g.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: 0, y: -h))
            g.addQuadCurve(to: CGPoint(x: -w, y: 0), control: CGPoint(x: 0, y: h))
            g.fillPath()
            g.restoreGState()
        }
    }

    private static func flock(_ g: CGContext, _ s: SceneLife, _ ink: Ink) {
        guard let f = s.flock else { return }
        let c = ink.line.withAlphaComponent(0.78).cgColor
        g.setStrokeColor(c); g.setFillColor(c)
        for b in f.birds {
            let x = f.x + f.direction * b.dx, r = b.radius
            let y = f.y + b.dy + sin(s.time * 0.8 + b.phase * 0.1) * 5 * s.unit - s.gust * 7 * s.unit
            let wing = sin(b.phase) * 0.62, tip = y - r * (wing + sin(b.phase - 0.7) * 0.45 * 0.5), bend = y - r * (wing * 1.25 + 0.28)
            g.setLineWidth(max(1, r * 0.2))
            g.move(to: CGPoint(x: x - r * 1.9, y: tip))
            g.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - r * 0.95, y: bend))
            g.addQuadCurve(to: CGPoint(x: x + r * 1.9, y: tip), control: CGPoint(x: x + r * 0.95, y: bend))
            g.strokePath()
            g.fillEllipse(in: CGRect(x: x + f.direction * r * 0.12 - r * 0.42, y: y - r * 0.1, width: r * 0.84, height: r * 0.26))
        }
    }

    private static func nightSky(_ g: CGContext, _ s: SceneLife) {
        let t = s.time, u = s.unit
        for f in s.fireflies {
            let x = s.width * (f.x + sin(t * 0.23 * f.rate + f.phase) * 0.06)
            let y = s.horizon + (s.height - s.horizon) * (0.02 + f.y * 0.5) + sin(t * 0.6 * f.rate + f.phase) * 9 * u
            let a = max(0, sin(t * 1.1 * f.rate + f.phase * 3))
            g.setFillColor(rgb(0xFFBE64).withAlphaComponent(a * 0.22).cgColor); g.fillEllipse(in: circle(x, y, 6 * u))
            g.setFillColor(rgb(0xFFD68C).withAlphaComponent(a).cgColor); g.fillEllipse(in: circle(x, y, 1.7 * u))
        }
        if let star = s.star {
            let q = min(1, star.age / 0.9), x = star.x + q * 190 * u, y = star.y + q * 66 * u
            g.setStrokeColor(rgb(0xEBF2F8).withAlphaComponent(sin(q * .pi) * 0.9).cgColor)
            g.setLineWidth(1.5)
            g.strokeLineSegments(between: [CGPoint(x: x, y: y), CGPoint(x: x - 52 * u, y: y - 18 * u)])
        }
    }

    private static func fish(_ g: CGContext, _ s: SceneLife, _ f: SceneLife.Fish, _ ink: Ink) {
        let (x, y) = f.position, length = f.length, shape = fishShape(length)
        g.saveGState()
        g.clip(to: CGRect(x: 0, y: 0, width: s.width, height: f.y))      // the part under water is hidden
        g.translateBy(x: x, y: y); g.rotate(by: f.angle + sin(f.progress * 15) * 0.09)
        if f.direction < 0 { g.scaleBy(x: 1, y: -1) }
        g.addPath(shape); g.setFillColor(ink.fish.cgColor); g.fillPath()
        g.saveGState()
        g.addPath(shape); g.clip()
        g.setFillColor(ink.belly.cgColor)
        g.fillEllipse(in: CGRect(x: length * -0.38, y: length * 0.03, width: length * 0.84, height: length * 0.24))
        g.restoreGState()
        g.addPath(shape); g.setStrokeColor(black.withAlphaComponent(0.85).cgColor); g.setLineWidth(max(0.9, length * 0.04)); g.strokePath()
        g.setFillColor(black.cgColor); g.fillEllipse(in: circle(length * 0.31, length * -0.03, max(0.8, length * 0.035)))
        g.restoreGState()
        // Reflection
        g.saveGState()
        g.translateBy(x: x, y: f.y + (f.y - y) * 0.45); g.scaleBy(x: f.direction, y: 0.45)
        g.addPath(shape); g.setFillColor(ink.line.withAlphaComponent(0.16).cgColor); g.fillPath()
        g.restoreGState()
    }

    private static func fishShape(_ l: Double) -> CGPath {
        let p = CGMutablePath()
        func q(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) { p.addQuadCurve(to: CGPoint(x: l * x, y: l * y), control: CGPoint(x: l * cx, y: l * cy)) }
        p.move(to: CGPoint(x: l * 0.5, y: 0))
        q(0.18, -0.23, -0.24, -0.06)
        p.addLine(to: CGPoint(x: l * -0.5, y: l * -0.21))
        q(-0.41, 0, -0.5, 0.19)
        p.addLine(to: CGPoint(x: l * -0.24, y: l * 0.06))
        q(0.18, 0.21, 0.5, 0)
        p.closeSubpath()
        return p
    }

    /// Three circles, flattened, smaller far away.
    private static func rings(_ g: CGContext, _ s: SceneLife, _ ink: Ink) {
        let shade = s.mood == .night ? NSColor.black : ink.line
        for r in s.rings {
            let q = min(1, r.age / SceneTiming.ringLife), z = (0.3 + s.depth(r.y) * 0.95) * s.unit * r.power
            for i in 0..<3 {
                let n = Double(i), m = q * 96 * z - n * 13 * z
                guard m > 1 else { continue }
                let a = pow(1 - q, 1.5) * (0.95 - n * 0.2) * min(1, r.power + 0.15)
                g.setLineWidth((1.7 - n * 0.4) * max(0.6, z))
                g.setStrokeColor(shade.withAlphaComponent(a * 0.3).cgColor)
                g.strokeEllipse(in: CGRect(x: r.x - m, y: r.y + 1.6 * z - m * 0.235, width: m * 2, height: m * 0.47))
                g.setStrokeColor(ink.glow.withAlphaComponent(a).cgColor)
                g.strokeEllipse(in: CGRect(x: r.x - m, y: r.y - m * 0.235, width: m * 2, height: m * 0.47))
            }
        }
    }

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> CGRect { CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2) }
    private static func curve(_ g: CGContext, _ a: (Double, Double), _ c: (Double, Double), _ b: (Double, Double)) {
        g.move(to: CGPoint(x: a.0, y: a.1)); g.addQuadCurve(to: CGPoint(x: b.0, y: b.1), control: CGPoint(x: c.0, y: c.1)); g.strokePath()
    }
}
