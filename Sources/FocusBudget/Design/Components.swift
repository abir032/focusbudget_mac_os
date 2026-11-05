import SwiftUI
import AppKit
import FBCore

// MARK: - Budget capsule (the signature element, UI guideline 1A.1)

struct BudgetCapsule: View {
    @Environment(AppModel.self) private var model
    let state: BudgetState
    var height: CGFloat = 10
    var showTick = true

    var body: some View {
        let skin = model.playfulOn ? model.equippedItem(slot: "capsule")?.id : nil
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(FB.track)
                if state.fraction > 0 {
                    Capsule().fill(FB.Status.color(state.level))
                        .frame(width: max(height, g.size.width * min(1, state.fraction)))
                }
                if skin == "dotted" {
                    HStack(spacing: 5) { ForEach(0..<Int(g.size.width / 8), id: \.self) { _ in Circle().fill(Color.primary.opacity(0.18)).frame(width: 2, height: 2) } }
                        .padding(.leading, 4)
                }
                if skin == "ribbed" {
                    HStack(spacing: 6) { ForEach(0..<Int(g.size.width / 8), id: \.self) { _ in Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1, height: height - 4) } }
                        .padding(.leading, 4)
                }
                if skin == "stitched" {
                    Capsule().strokeBorder(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).padding(1)
                }
                if showTick {
                    Rectangle().fill(Color.primary.opacity(0.55)).frame(width: 2, height: height + 6)
                        .clipShape(RoundedRectangle(cornerRadius: 1)).offset(x: g.size.width * 0.8 - 1)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Distraction budget")
        .accessibilityValue("\(FBFormat.spoken(state.remainingSec)) left of \(state.budgetMinutes) minutes")
    }
}

/// "32m left of 60m" with the status icon, so state is never colour alone (UI guideline 5.4).
struct BudgetReadout: View {
    let state: BudgetState
    var size: CGFloat = 17

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: FB.Status.symbol(state.level))
                .foregroundStyle(state.level == .warning ? FB.Status.warningText : FB.Status.color(state.level))
                .font(.system(size: size - 2))
                .accessibilityHidden(true)
            if state.level == .exceeded {
                Text("Over by \(FBFormat.short(state.overBySec))").font(.system(size: size, weight: .semibold))
            } else {
                Text("\(FBFormat.short(state.remainingSec)) left").font(.system(size: size, weight: .semibold))
            }
            Text("of \(state.budgetMinutes)m").font(.system(size: size * 0.8)).foregroundStyle(.secondary)
        }
        .monospacedDigit()
    }
}

// MARK: - Plain rows

struct CategorySwatch: View {
    let category: ActivityCategory
    var size: CGFloat = 10
    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(FB.Data.color(category)).frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct TotalsList: View {
    let summary: DaySummary
    var rows: [ActivityCategory] = [.productive, .distracting, .offline, .neutral]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { c in
                HStack(spacing: 10) {
                    CategorySwatch(category: c)
                    Text(c.label)
                    Spacer()
                    Text(FBFormat.short(summary.seconds(c))).fontWeight(.medium).monospacedDigit()
                        .accessibilityLabel(FBFormat.spoken(summary.seconds(c)))
                }
                .padding(.vertical, 5)
                Divider()
            }
        }
    }
}

struct CategoryChip: View {
    let category: ActivityCategory
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(FB.Data.color(category)).frame(width: 6, height: 6)
            Text(category.label).font(.callout)
        }
        .padding(.horizontal, 9).frame(height: 22)
        .background(Capsule().fill(FB.Data.color(category).opacity(category == .neutral ? 0.5 : 0.16)))
        .accessibilityElement(children: .combine)
    }
}

struct AppIconView: View {
    @Environment(AppModel.self) private var model
    let bundleID: String
    let host: String?
    let name: String
    var size: CGFloat = 20

    var body: some View {
        Group {
            if host == nil, let img = model.icon(bundleID: bundleID) {
                Image(nsImage: img).resizable().interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(Color.primary.opacity(0.1))
                    .overlay(Text(monogram).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.secondary))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var monogram: String {
        let words = name.split(separator: " ").prefix(2)
        return words.count > 1 ? words.map { String($0.prefix(1)).uppercased() }.joined() : String(name.prefix(1)).uppercased()
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(FB.hairline).frame(height: 1) }
}

/// Plain label-and-value row used in lists of facts.
struct FactRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack { Text(label); Spacer(); Text(value).fontWeight(.medium).monospacedDigit() }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
    }
}

// MARK: - Day ribbon (signature element at dashboard scale)

struct DayRibbon: View {
    let segments: [RibbonSegment]
    let start: Date
    let end: Date
    var height: CGFloat = 28
    var summaryLabel: String = ""
    @Environment(\.accessibilityDifferentiateWithoutColor) private var diffNoColor

    var body: some View {
        let span = max(1, end.timeIntervalSince(start))
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(FB.track)
                ForEach(segments) { s in
                    let x = g.size.width * s.start.timeIntervalSince(start) / span
                    let w = max(2, g.size.width * s.duration / span - 2)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(FB.Data.color(s.category))
                        .overlay { if diffNoColor { Pattern(category: s.category) } }
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        .frame(width: w, height: height)
                        .offset(x: x)
                        .help("\(s.label ?? s.category.label), \(FBFormat.hhmm(s.start)) to \(FBFormat.hhmm(s.end)), \(FBFormat.short(s.duration))")
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summaryLabel.isEmpty ? "Day timeline" : summaryLabel)
    }
}

/// Differentiate Without Colour: productive solid, distracting diagonal lines, offline dots (guideline 8.8).
struct Pattern: View {
    let category: ActivityCategory
    var body: some View {
        Canvas { ctx, size in
            switch category {
            case .distracting:
                var x: CGFloat = -size.height
                while x < size.width {
                    var p = Path(); p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    ctx.stroke(p, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
                    x += 6
                }
            case .offline:
                var y: CGFloat = 4
                while y < size.height {
                    var x: CGFloat = 4
                    while x < size.width { ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(0.8))); x += 6 }
                    y += 6
                }
            default: break
            }
        }
        .allowsHitTesting(false)
    }
}

/// Hour ticks along the ribbon.
struct HourTicks: View {
    let start: Date
    let end: Date
    var step = 1
    var body: some View {
        let cal = Calendar.current
        let span = max(1, end.timeIntervalSince(start))
        GeometryReader { g in
            let first = cal.dateInterval(of: .hour, for: start).map { $0.start == start ? start : $0.end } ?? start
            let hours = Array(stride(from: first, to: end, by: 3600 * Double(step)))
            ForEach(hours, id: \.self) { h in
                Text(FBFormat.hhmm(h))
                    .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize()
                    .position(x: g.size.width * h.timeIntervalSince(start) / span, y: 7)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

// MARK: - Companion (original character, spec R9). Static, hand-built vector placeholder for the illustrator's art.

enum CompanionState: Equatable {
    case calm, focused, proud, sleepy, joinsBlock(String)

    var words: String {
        switch self {
        case .calm: "calm"
        case .focused: "focused"
        case .proud: "proud"
        case .sleepy: "sleepy"
        case .joinsBlock(let id): id == "gym" ? "stretching with you" : (id == "walk" ? "walking with you" : (id == "lunch" ? "eating with you" : "joining your block"))
        }
    }
}

struct CompanionView: View {
    let character: CompanionCharacter
    let state: CompanionState
    var equipped: [ShopItem] = []
    var name: String = "Pip"
    var width: CGFloat = 40

    private var body_: Color {
        switch character {
        case .pip, .none: Color(hex: 0x8E7AA8)
        case .moss: Color(hex: 0x8A9A5B)
        case .dot: Color(hex: 0xC98AA0)
        }
    }
    private var feet: Color {
        switch character {
        case .pip, .none: Color(hex: 0x6F5C88)
        case .moss: Color(hex: 0x6B7A45)
        case .dot: Color(hex: 0xA96C82)
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 40, size.height / 30)
            ctx.translateBy(x: (size.width - 40 * s) / 2, y: (size.height - 30 * s) / 2)
            ctx.scaleBy(x: s, y: s)
            let ink = Color(hex: 0x2B2236)

            var footOffset: CGFloat = 0
            if case .joinsBlock(let id) = state, id == "walk" { footOffset = 1.5 }
            ctx.fill(Path(roundedRect: CGRect(x: 9, y: 24 - footOffset, width: 6, height: 4), cornerRadius: 2), with: .color(feet))
            ctx.fill(Path(roundedRect: CGRect(x: 25, y: 24 + footOffset, width: 6, height: 4), cornerRadius: 2), with: .color(feet))
            ctx.fill(Path(roundedRect: CGRect(x: 2, y: 3, width: 36, height: 22), cornerRadius: 11), with: .color(body_))

            // Face by state. Never sad or angry (R3).
            switch state {
            case .sleepy:
                for x in [14.0, 26.0] {
                    var p = Path(); p.move(to: CGPoint(x: x - 2.4, y: 13)); p.addQuadCurve(to: CGPoint(x: x + 2.4, y: 13), control: CGPoint(x: x, y: 15.2))
                    ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                }
            case .focused:
                for x in [14.0, 26.0] { ctx.fill(Path(roundedRect: CGRect(x: x - 2.2, y: 11.6, width: 4.4, height: 3), cornerRadius: 1.5), with: .color(ink)) }
            default:
                for x in [14.0, 26.0] { ctx.fill(Path(ellipseIn: CGRect(x: x - 2.2, y: 10.8, width: 4.4, height: 4.4)), with: .color(ink)) }
            }
            var mouth = Path()
            switch state {
            case .proud: mouth.move(to: CGPoint(x: 15.5, y: 17.6)); mouth.addQuadCurve(to: CGPoint(x: 24.5, y: 17.6), control: CGPoint(x: 20, y: 22.4))
            case .focused: mouth.move(to: CGPoint(x: 17.5, y: 19)); mouth.addLine(to: CGPoint(x: 22.5, y: 19))
            case .sleepy: mouth.move(to: CGPoint(x: 18.5, y: 19)); mouth.addQuadCurve(to: CGPoint(x: 21.5, y: 19), control: CGPoint(x: 20, y: 20))
            default: mouth.move(to: CGPoint(x: 17, y: 18.2)); mouth.addQuadCurve(to: CGPoint(x: 23, y: 18.2), control: CGPoint(x: 20, y: 20.6))
            }
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            if state == .proud {
                ctx.fill(Path(ellipseIn: CGRect(x: 7, y: 16, width: 4, height: 2.6)), with: .color(.white.opacity(0.28)))
                ctx.fill(Path(ellipseIn: CGRect(x: 29, y: 16, width: 4, height: 2.6)), with: .color(.white.opacity(0.28)))
            }
            if case .joinsBlock(let id) = state, id == "gym" {
                ctx.fill(Path(ellipseIn: CGRect(x: 0.5, y: 0.5, width: 4, height: 4)), with: .color(feet))
                ctx.fill(Path(ellipseIn: CGRect(x: 35.5, y: 0.5, width: 4, height: 4)), with: .color(feet))
            }

            // Worn items (cosmetics only, R7).
            for item in equipped {
                switch item.id {
                case "knit-hat":
                    ctx.fill(Path(roundedRect: CGRect(x: 9, y: -1, width: 22, height: 8), cornerRadius: 4), with: .color(Color(hex: 0xC4503B)))
                    ctx.fill(Path(ellipseIn: CGRect(x: 18, y: -4, width: 4, height: 4)), with: .color(Color(hex: 0xF2E3C6)))
                case "round-glasses":
                    for x in [14.0, 26.0] { ctx.stroke(Path(ellipseIn: CGRect(x: x - 4, y: 8.8, width: 8, height: 8)), with: .color(ink), lineWidth: 1) }
                    var br = Path(); br.move(to: CGPoint(x: 18, y: 12.8)); br.addLine(to: CGPoint(x: 22, y: 12.8)); ctx.stroke(br, with: .color(ink), lineWidth: 1)
                case "bow-tie":
                    var p = Path(); p.move(to: CGPoint(x: 20, y: 24)); p.addLine(to: CGPoint(x: 15, y: 21.5)); p.addLine(to: CGPoint(x: 15, y: 26.5)); p.closeSubpath()
                    p.move(to: CGPoint(x: 20, y: 24)); p.addLine(to: CGPoint(x: 25, y: 21.5)); p.addLine(to: CGPoint(x: 25, y: 26.5)); p.closeSubpath()
                    ctx.fill(p, with: .color(Color(hex: 0x3B4A6B)))
                case "wool-scarf":
                    ctx.fill(Path(roundedRect: CGRect(x: 8, y: 22, width: 24, height: 4), cornerRadius: 2), with: .color(Color(hex: 0xD7A53C)))
                case "meadow-flower":
                    ctx.fill(Path(ellipseIn: CGRect(x: 29, y: 0, width: 5, height: 5)), with: .color(Color(hex: 0xF2C6D6)))
                    ctx.fill(Path(ellipseIn: CGRect(x: 30.6, y: 1.6, width: 1.8, height: 1.8)), with: .color(Color(hex: 0xD7A53C)))
                case "sun-hat":
                    ctx.fill(Path(roundedRect: CGRect(x: 4, y: 3, width: 32, height: 3), cornerRadius: 1.5), with: .color(Color(hex: 0xE3C58A)))
                    ctx.fill(Path(roundedRect: CGRect(x: 12, y: -2, width: 16, height: 6), cornerRadius: 3), with: .color(Color(hex: 0xE3C58A)))
                case "rain-cape":
                    ctx.fill(Path(roundedRect: CGRect(x: 3, y: 17, width: 34, height: 8), cornerRadius: 4), with: .color(Color(hex: 0xD9B84A).opacity(0.9)))
                case "trail-boots":
                    ctx.fill(Path(roundedRect: CGRect(x: 8, y: 26, width: 8, height: 3.5), cornerRadius: 1.5), with: .color(Color(hex: 0x6B4A2E)))
                    ctx.fill(Path(roundedRect: CGRect(x: 24, y: 26, width: 8, height: 3.5), cornerRadius: 1.5), with: .color(Color(hex: 0x6B4A2E)))
                case "paper-lantern":
                    ctx.fill(Path(roundedRect: CGRect(x: 33, y: 17, width: 5, height: 7), cornerRadius: 2.5), with: .color(Color(hex: 0xE9B44C)))
                default: break
                }
            }
        }
        .frame(width: width, height: width * 0.75)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(state.words)")
    }
}

// MARK: - Pro gate (UI guideline 9.9): the normal control stays in place, dimmed, with one sentence.

struct ProLockNote: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @Binding var showSheet: Bool

    var body: some View {
        if !model.isPro {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "lock").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                Text("\(feature.blurb) This is part of Pro.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(model.entitlements.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { showSheet = true }
                    .buttonStyle(.glass)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
