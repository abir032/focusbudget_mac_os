import SwiftUI
import FBCore

// Chart marks (UI guidelines 5.3 and 8). Categories are told apart by fill, never by hue:
// productive is solid ink, distracting is hatched, offline is stone, neutral is pale with a hairline, no data is bare paper.

extension GraphicsContext {
    func fillCategory(_ path: Path, _ category: ActivityCategory) {
        switch category {
        case .productive: fill(path, with: .color(FB.Ink.ink))
        case .offline: fill(path, with: .color(FB.Ink.stone))
        case .neutral:
            fill(path, with: .color(FB.Ink.rule))
            stroke(path, with: .color(FB.Ink.stone), lineWidth: 0.75)
        case .distracting: hatch(path)
        }
    }

    /// 45 degree lines, 2 pt ink and 2 pt gap, inside a 1 pt outline.
    func hatch(_ path: Path) {
        let r = path.boundingRect
        guard r.width > 0, r.height > 0 else { return }
        var inner = self
        inner.clip(to: path)
        inner.fill(path, with: .color(FB.Ink.paper))
        var lines = Path()
        let step = 4 * 2.0.squareRoot()
        // Anchored to the canvas, so neighbouring marks share one set of lines.
        var x = ((r.minX - r.height + r.minY) / step).rounded(.down) * step - r.minY
        while x < r.maxX + step {
            lines.move(to: CGPoint(x: x, y: r.maxY))
            lines.addLine(to: CGPoint(x: x + r.height, y: r.minY))
            x += step
        }
        inner.stroke(lines, with: .color(FB.Ink.ink), lineWidth: 2)
        stroke(path, with: .color(FB.Ink.ink), lineWidth: 1)
    }

    /// Bought day strip textures, printed faintly into solid ink only, so every category keeps its own fill.
    /// Never slanted: slanted lines mean distracting.
    func ribbonTexture(_ id: String?, in path: Path) {
        guard let id else { return }
        var c = self
        c.clip(to: path)
        let r = path.boundingRect.insetBy(dx: 2, dy: 2), paper = GraphicsContext.Shading.color(FB.Ink.paper.opacity(0.3))
        // Anchored to the canvas, so neighbouring pieces share one pattern.
        for (row, y) in stride(from: r.minY + 3, to: r.maxY, by: 6).enumerated() {
            if id == "ribbon-lines" { c.fill(Path(CGRect(x: r.minX, y: y, width: r.width, height: 1)), with: paper); continue }
            let shift = row % 2 == 0 ? 0.0 : id == "ribbon-weave" ? 5 : 3, step = id == "ribbon-weave" ? 10.0 : 6
            for x in stride(from: (r.minX / step).rounded(.down) * step + shift, to: r.maxX, by: step) {
                c.fill(id == "ribbon-weave" ? Path(CGRect(x: x, y: y, width: 6, height: 1)) : Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: paper)
            }
        }
    }

    /// 2 pt line with a 7 pt round head. Marks "now" or "used so far".
    func needle(x: CGFloat, top: CGFloat, height: CGFloat, color: Color) {
        fill(Path(CGRect(x: x - 1, y: top, width: 2, height: height)), with: .color(color))
        fill(Path(ellipseIn: CGRect(x: x - 3.5, y: top - 3.5, width: 7, height: 7)), with: .color(color))
    }

    func tick(x: CGFloat, top: CGFloat, major: Bool) {
        fill(Path(CGRect(x: x - 0.5, y: top, width: 1, height: major ? 10 : 6)), with: .color(major ? FB.Ink.stone : FB.Ink.rule))
    }

    /// Labels at either end move inward so they stay inside `width`.
    func axisLabel(_ s: String, x: CGFloat, y: CGFloat, width: CGFloat? = nil) {
        let text = resolve(Text(s).font(.system(size: 11).monospacedDigit()).foregroundStyle(FB.Ink.ink2))
        let half = text.measure(in: CGSize(width: 200, height: 40)).width / 2
        draw(text, at: CGPoint(x: width.map { min($0 - half, max(half, x)) } ?? x, y: y))
    }
}

/// A rounded shape filled with a category.
struct CategoryFill: View {
    let category: ActivityCategory
    var radius: CGFloat = 3
    var body: some View {
        Canvas { ctx, size in
            ctx.fillCategory(Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(radius, size.height / 2, size.width / 2)), category)
        }
        .accessibilityHidden(true)
    }
}

struct CategorySwatch: View {
    let category: ActivityCategory
    var body: some View { CategoryFill(category: category).frame(width: 13, height: 13) }
}

/// A horizontal bar, 10 pt tall, for a share of the longest item.
struct ShareBar: View {
    let category: ActivityCategory
    let fraction: Double
    var body: some View {
        GeometryReader { g in
            CategoryFill(category: category, radius: 5).frame(width: max(10, g.size.width * min(1, fraction)))
        }
        .frame(height: 11)
    }
}

// MARK: - Tape

/// How a tape is divided. Labels stand on the major ticks.
struct TapeScale: Equatable {
    var max: Double
    var minor: Double
    var major: Double

    init(max: Double, minor: Double, major: Double) { self.max = max; self.minor = minor; self.major = major }

    init(minutes: Double) {
        let m = Swift.max(1, minutes)
        switch m {
        case ...30: self.init(max: m, minor: 1, major: 5)
        case ...90: self.init(max: m, minor: 5, major: 15)
        case ...240: self.init(max: m, minor: 10, major: 30)
        case ...720: self.init(max: m, minor: 30, major: 60)
        default: self.init(max: m, minor: 60, major: 240)
        }
    }
    static let score = TapeScale(max: 100, minor: 5, major: 25)
}

enum TapeMarker: Equatable { case needle, paused, block(String) }

/// The measuring tape: how much of a limit is used, with an end stop at the limit and a needle at the value.
/// Past the limit the fill goes on hatched, up to a quarter of the length (UI guideline 8.3).
struct Tape: View {
    @Environment(\.live) private var live
    @Environment(\.room) private var room
    @Environment(AppModel.self) private var model
    let value: Double
    let scale: TapeScale
    var label: String
    var showNumbers = true
    var needleIsLive = true
    /// Two bars while paused, a disc with the block's icon while a block runs.
    var marker = TapeMarker.needle
    /// "Hours" labels for minute tapes longer than 4 hours.
    var format: (Double) -> String = { "\(Int($0))" }

    var body: some View {
        let skin = model.playfulOn ? model.equippedItem(slot: "capsule")?.id : nil
        // A shorter tape carries half the numbers.
        let major = room == .medium && scale.max / scale.major > 3.5 ? scale.major * 2 : scale.major
        Canvas { ctx, size in
            let inner = size.width - 12
            let over = Swift.max(0, value - scale.max)
            let limitWidth = over > 0 ? inner * Swift.max(0.75, scale.max / Swift.max(value, 0.001)) : inner
            func x(_ v: Double) -> CGFloat { 6 + limitWidth * Swift.min(1, v / scale.max) }
            let end = x(scale.max)
            let at = over > 0 ? Swift.min(size.width - 2, end + limitWidth * over / scale.max) : x(value)

            ctx.fill(Path(roundedRect: CGRect(x: 1, y: 8, width: (over > 0 ? end + 5 : size.width - 1) - 1, height: 10), cornerRadius: 5), with: .color(FB.Ink.tape))
            if value > 0 {
                let used = Path(roundedRect: CGRect(x: 1, y: 8, width: Swift.min(at, end) - 1, height: 10),
                                cornerRadii: RectangleCornerRadii(topLeading: 5, bottomLeading: 5, bottomTrailing: 0, topTrailing: 0))
                ctx.fill(used, with: .color(FB.Ink.ink))
                Self.drawSkin(ctx, skin, used)
            }
            if over > 0 { ctx.hatch(Path(CGRect(x: end + 1, y: 8, width: Swift.max(2, at - end - 1), height: 10))) }

            for v in stride(from: 0, through: scale.max + 0.001, by: scale.minor) {
                let numbered = v.truncatingRemainder(dividingBy: major) < 0.001
                ctx.tick(x: x(v), top: 21, major: numbered)
                // The limit always gets its own number, so a major tick too close to it goes without.
                if showNumbers, numbered, scale.max - v > major * 0.6 || v == scale.max { ctx.axisLabel(format(v), x: x(v), y: 40, width: size.width) }
            }
            if showNumbers, scale.max.truncatingRemainder(dividingBy: major) >= 0.001 { ctx.axisLabel(format(scale.max), x: end, y: 40, width: size.width) }
            ctx.fill(Path(CGRect(x: end - 1, y: 4, width: 2, height: 18)), with: .color(FB.Ink.ink))
            switch marker {
            case .needle: ctx.needle(x: at, top: 4, height: 21, color: needleIsLive ? live.mark : FB.Ink.ink)
            case .paused: for dx in [-1.0, 5.0] { ctx.fill(Path(CGRect(x: at + dx, y: 2, width: 2.5, height: 22)), with: .color(live.mark)) }
            case .block(let symbol):
                let c = CGPoint(x: Swift.min(Swift.max(at, 12), size.width - 12), y: 13)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 12, y: c.y - 12, width: 24, height: 24)), with: .color(live.fill))
                ctx.draw(Text(Image(systemName: symbol)).font(.system(size: 11, weight: .semibold)).foregroundStyle(live.onFill), at: c)
            }
        }
        .frame(height: showNumbers ? 48 : 32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    /// Bought skins print a texture into the used part of the tape.
    private static func drawSkin(_ ctx: GraphicsContext, _ skin: String?, _ path: Path) {
        guard let skin else { return }
        var c = ctx
        c.clip(to: path)
        let r = path.boundingRect, paper = FB.Ink.paper.opacity(0.55)
        switch skin {
        case "dotted": for x in stride(from: r.minX + 6, to: r.maxX, by: 8) { c.fill(Path(ellipseIn: CGRect(x: x, y: r.midY - 1, width: 2, height: 2)), with: .color(paper)) }
        case "ribbed": for x in stride(from: r.minX + 6, to: r.maxX, by: 6) { c.fill(Path(CGRect(x: x, y: r.minY + 2, width: 1, height: r.height - 4)), with: .color(paper)) }
        case "stitched": c.stroke(Path { $0.move(to: CGPoint(x: r.minX + 4, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) }, with: .color(paper), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        default: break
        }
    }
}

/// The distraction budget as a tape.
struct BudgetTape: View {
    let state: BudgetState
    var showNumbers = true
    var marker = TapeMarker.needle
    var body: some View {
        Tape(value: state.usedSec / 60, scale: TapeScale(minutes: state.budgetSec / 60),
             label: state.overBySec > 0
                ? "\(state.usedMinutes) of \(state.budgetMinutes) minutes used, \(FBFormat.spoken(state.overBySec)) over"
                : "\(state.usedMinutes) of \(state.budgetMinutes) minutes used, \(state.remainingMinutes) left",
             showNumbers: showNumbers, marker: marker)
    }
}

// MARK: - Day strip

/// The day as one strip on an hour tape. Time away is bare paper; a pause is a dashed outline.
struct DayStrip: View {
    @Environment(\.live) private var live
    @Environment(\.room) private var room
    @Environment(AppModel.self) private var model
    let segments: [RibbonSegment]
    let start: Date
    let end: Date
    var now: Date?
    var pauses: [DateInterval] = []
    var height: CGFloat = 44
    var needleIsLive = false
    var label: String
    var hovered: Binding<RibbonSegment?> = .constant(nil)

    /// Pieces under 6 pt cannot carry a pattern, so they are drawn as part of the piece before them (guideline 5.3).
    /// Hover, VoiceOver and the table still use the exact pieces.
    private func drawn(width: CGFloat) -> [RibbonSegment] {
        let span = max(1, end.timeIntervalSince(start))
        var out: [RibbonSegment] = []
        for s in segments {
            let w = width * s.duration / span
            if var last = out.last, s.start.timeIntervalSince(last.end) < 90, w < 6 || last.category == s.category {
                last.end = s.end; out[out.count - 1] = last
            } else { out.append(s) }
        }
        return out
    }

    var body: some View {
        let span = max(1, end.timeIntervalSince(start))
        let texture = model.playfulOn ? model.equippedItem(slot: "ribbon")?.id : nil
        GeometryReader { g in
            Canvas { ctx, size in
                func x(_ d: Date) -> CGFloat { size.width * d.timeIntervalSince(start) / span }
                if segments.isEmpty {
                    ctx.stroke(Path(roundedRect: CGRect(x: 0.5, y: 8.5, width: size.width - 1, height: height - 1), cornerRadius: 3),
                               with: .color(FB.Ink.stone), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                for p in pauses {
                    let r = CGRect(x: x(p.start) + 1, y: 8.5, width: max(2, x(p.end) - x(p.start) - 2), height: height - 1)
                    ctx.stroke(Path(roundedRect: r, cornerRadius: 3), with: .color(FB.Ink.stone), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    if r.width > 24 {
                        for dx in [-4.0, 1.5] { ctx.fill(Path(roundedRect: CGRect(x: r.midX + dx, y: r.midY - 7, width: 2.5, height: 14), cornerRadius: 1), with: .color(FB.Ink.ink)) }
                    }
                }
                for s in drawn(width: size.width) {
                    let a = x(s.start) + 1, w = max(1.5, x(s.end) - x(s.start) - 2)
                    let piece = Path(roundedRect: CGRect(x: a, y: 8, width: w, height: height), cornerRadius: min(3, w / 2))
                    ctx.fillCategory(piece, s.category)
                    if s.category == .productive { ctx.ribbonTexture(texture, in: piece) }
                }
                HourAxis.draw(ctx, width: size.width, start: start, end: end, top: height + 12, sparse: room == .narrow)
                if let now, now >= start, now <= end { ctx.needle(x: min(size.width - 3.5, max(3.5, x(now))), top: 4, height: height + 11, color: needleIsLive ? live.mark : FB.Ink.ink) }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let p):
                    let t = start.addingTimeInterval(span * p.x / max(1, g.size.width))
                    let hit = segments.first { $0.start <= t && $0.end > t }
                    if hit != hovered.wrappedValue { hovered.wrappedValue = hit }
                case .ended: hovered.wrappedValue = nil
                }
            }
        }
        .frame(height: height + 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

enum HourAxis {
    /// Whole hours that hold the given times, never shorter than `minimumHours`.
    static func range(_ first: Date, _ last: Date, calendar: Calendar, minimumHours: Double = 8) -> (start: Date, end: Date) {
        let s = calendar.dateInterval(of: .hour, for: first)?.start ?? first
        let hour = calendar.dateInterval(of: .hour, for: last)
        let e = hour.map { $0.start == last ? last : $0.end } ?? last
        return (s, max(e, s.addingTimeInterval(minimumHours * 3600)))
    }

    static func draw(_ ctx: GraphicsContext, width: CGFloat, start: Date, end: Date, top: CGFloat, labelsAbove: Bool = false, sparse: Bool = false) {
        let span = end.timeIntervalSince(start), hours = span / 3600
        guard hours > 0 else { return }
        let perHour = width / hours
        let every = [1, 2, 3, 4, 6].first { perHour * Double($0) >= (sparse ? 64 : 34) } ?? 6
        for q in 0...Int((hours * 4).rounded(.down)) {
            let x = width * Double(q) * 900 / span, isHour = q % 4 == 0
            if !isHour && perHour < 48 { continue }
            ctx.tick(x: x, top: top, major: isHour)
            if isHour, (q / 4) % every == 0 {
                let h = Calendar.current.component(.hour, from: start.addingTimeInterval(Double(q) * 900))
                ctx.axisLabel(String(format: "%02d", h), x: x, y: labelsAbove ? top - 10 : top + 20, width: width)
            }
        }
    }
}
