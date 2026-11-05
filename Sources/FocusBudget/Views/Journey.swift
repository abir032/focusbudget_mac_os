import SwiftUI
import FBCore
import FBStore

/// Journey tab (UI guideline 1B): a wide illustrated map, plain lists below, the wardrobe as a standard grid.
struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @State private var category: ShopCategory = .outfit
    @State private var showLedger = false
    @State private var chestToOpen: Store.ChestRow?
    @State private var buying: ShopItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                JourneyMap().frame(height: 210)
                HStack(alignment: .top, spacing: 44) {
                    left.frame(width: 330, alignment: .leading)
                    right.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Why did I get these coins?") { showLedger = true }.buttonStyle(.glass) }
        }
        .sheet(isPresented: $showLedger) { LedgerSheet() }
        .sheet(item: $chestToOpen) { ChestSheet(chest: $0) }
        .confirmationDialog("Buy \(buying?.name ?? "")?", isPresented: Binding(get: { buying != nil }, set: { if !$0 { buying = nil } }), titleVisibility: .visible) {
            if let b = buying {
                Button("Buy for \(b.price) coins") { _ = model.buy(b); buying = nil }.disabled(model.coins < b.price)
            }
            Button("Cancel", role: .cancel) { buying = nil }
        } message: {
            Text(model.coins >= (buying?.price ?? 0) ? "Cosmetics only. Nothing you buy changes tracking, budgets or nudges." : "You need \((buying?.price ?? 0) - model.coins) more coins.")
        }
    }

    private var left: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Next chest").font(.headline)
                if let ready = model.unopenedChests.first {
                    HStack {
                        Text("Chest ready").font(.system(size: 22, weight: .semibold))
                        Spacer()
                        Button("Open") { chestToOpen = ready }.buttonStyle(.glassProminent)
                    }
                    if model.unopenedChests.count > 1 { Text("\(model.unopenedChests.count - 1) more waiting").foregroundStyle(.secondary) }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(format: "%.0f", model.journeyPosition.hoursToNextChest.rounded(.up))).font(.system(size: 28, weight: .semibold)).monospacedDigit()
                        Text("productive hours to go").foregroundStyle(.secondary)
                    }
                }
                if !model.lastFinds.isEmpty {
                    Text("Last finds: \(model.lastFinds.map(\.name).joined(separator: ", "))").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Today's quests").font(.headline).padding(.bottom, 6)
                ForEach(model.questProgress) { q in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 6) { if q.done { Image(systemName: "checkmark.circle").foregroundStyle(.secondary) }; Text(q.template.title) }
                            Text(q.detail).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("+\(q.template.reward)").fontWeight(.medium).monospacedDigit()
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                    Hairline()
                }
                Text("Quests are sized to your last 14 days. Missing one costs nothing.").font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            }
            VStack(spacing: 0) {
                FactRow(label: "Balanced days in a row", value: "\(model.streak.current) (best \(model.streak.best))"); Hairline()
                FactRow(label: "Rest tokens", value: "\(model.streak.restTokens) of 2"); Hairline()
                FactRow(label: "Latest badge", value: latestBadge)
            }
        }
    }

    private var latestBadge: String {
        guard let id = model.badges.max(by: { $0.value < $1.value })?.key, let b = Badges.all.first(where: { $0.id == id }) else { return "None yet" }
        return b.title
    }

    private var right: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Wardrobe").font(.headline)
                    Spacer()
                    Picker("Category", selection: $category) { ForEach(ShopCategory.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 20) {
                    ForEach(Shop.items.filter { $0.category == category }) { item in tile(item) }
                }
            }
            badges
        }
    }

    private func tile(_ item: ShopItem) -> some View {
        let owned = model.owns(item.id), worn = model.equipped(item.id)
        return Button {
            if owned { model.toggleEquip(item) } else { buying = item }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xEFEAE0))
                    preview(item)
                }
                .aspectRatio(1, contentMode: .fit)
                .overlay { if worn { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).padding(-3) } }
                Text(item.name).fontWeight(.medium).lineLimit(1)
                Text(worn ? "Wearing" : (owned ? "Owned" : "\(item.price) coins")).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.name), \(worn ? "wearing" : (owned ? "owned" : "\(item.price) coins"))")
    }

    @ViewBuilder private func preview(_ item: ShopItem) -> some View {
        switch item.category {
        case .outfit: CompanionView(character: model.settings.companion == .none ? .pip : model.settings.companion, state: .calm, equipped: [item], name: item.name, width: 64)
        case .backdrop: RoundedRectangle(cornerRadius: 10, style: .continuous).fill(JourneyMap.palette(for: item.id).ground).padding(14)
                .overlay { Circle().fill(JourneyMap.palette(for: item.id).sun).frame(width: 14, height: 14).offset(x: 18, y: -14) }
        case .capsuleSkin: BudgetCapsulePreview(skin: item.id).padding(14)
        }
    }

    private var badges: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Badges").font(.headline)
            ForEach(Badges.all) { b in
                let when = model.badges[b.id]
                HStack {
                    Image(systemName: when == nil ? "lock" : "checkmark.circle").foregroundStyle(.secondary).frame(width: 20)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(b.title).fontWeight(when == nil ? .regular : .medium).foregroundStyle(when == nil ? .secondary : .primary)
                        Text(b.detail).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let when { Text(when, style: .date).font(.callout).foregroundStyle(.secondary) }
                }.padding(.vertical, 3)
                Hairline()
            }
        }
    }
}

struct BudgetCapsulePreview: View {
    let skin: String
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(FB.track).frame(height: 10)
            Capsule().fill(FB.Data.productive).frame(width: 40, height: 10)
            if skin == "stitched" { Capsule().strokeBorder(Color.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 10) }
            if skin == "dotted" { HStack(spacing: 5) { ForEach(0..<8, id: \.self) { _ in Circle().fill(Color.primary.opacity(0.25)).frame(width: 2, height: 2) } }.padding(.leading, 46) }
            if skin == "ribbed" { HStack(spacing: 6) { ForEach(0..<8, id: \.self) { _ in Rectangle().fill(Color.primary.opacity(0.2)).frame(width: 1, height: 6) } }.padding(.leading, 46) }
        }
    }
}

/// The map is illustration. No text inside the artwork; names sit on top as live text (localisable).
struct JourneyMap: View {
    @Environment(AppModel.self) private var model

    struct Palette { var sky: Color; var far: Color; var mid: Color; var near: Color; var sun: Color; var ground: Color; var ink: Color }
    static func palette(for backdrop: String?) -> Palette {
        switch backdrop {
        case "dusk": Palette(sky: Color(hex: 0xE9D5C9), far: Color(hex: 0xC9B4B8), mid: Color(hex: 0xA897A8), near: Color(hex: 0x8B7C99), sun: Color(hex: 0xF0B889), ground: Color(hex: 0xC9B4B8), ink: Color(hex: 0x3A3040))
        case "meadow-day": Palette(sky: Color(hex: 0xE4F0DA), far: Color(hex: 0xCADFB4), mid: Color(hex: 0xA9CB8C), near: Color(hex: 0x8DB873), sun: Color(hex: 0xF8E7A6), ground: Color(hex: 0xA9CB8C), ink: Color(hex: 0x2F3B26))
        case "night-sky": Palette(sky: Color(hex: 0x2B3552), far: Color(hex: 0x3A4668), mid: Color(hex: 0x465580), near: Color(hex: 0x56668F), sun: Color(hex: 0xF3EBC8), ground: Color(hex: 0x3A4668), ink: Color(hex: 0xE9ECF5))
        default: Palette(sky: Color(hex: 0xF1ECE3), far: Color(hex: 0xDADDCB), mid: Color(hex: 0xBCC9AF), near: Color(hex: 0xA5B898), sun: Color(hex: 0xF6E3C4), ground: Color(hex: 0xDADDCB), ink: Color(hex: 0x3D3A33))
        }
    }

    var body: some View {
        let pal = Self.palette(for: model.equippedItem(slot: "backdrop")?.id)
        let pos = model.journeyPosition
        GeometryReader { g in
            let s = g.size.width / 836
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(pal.sky))
                    ctx.fill(Path(ellipseIn: CGRect(x: 780 * s, y: 56 * s, width: 34 * s, height: 34 * s)), with: .color(pal.sun))
                    func hill(_ pts: [(CGFloat, CGFloat)], base: CGFloat, color: Color) {
                        var p = Path(); p.move(to: CGPoint(x: 0, y: pts[0].1 * s))
                        for i in stride(from: 1, to: pts.count, by: 1) { p.addLine(to: CGPoint(x: pts[i].0 * s, y: pts[i].1 * s)) }
                        p.addLine(to: CGPoint(x: size.width, y: size.height)); p.addLine(to: CGPoint(x: 0, y: size.height)); p.closeSubpath()
                        ctx.fill(p, with: .color(color))
                    }
                    var far = Path(); far.move(to: CGPoint(x: 0, y: 120 * s))
                    far.addCurve(to: CGPoint(x: 260 * s, y: 92 * s), control1: CGPoint(x: 90 * s, y: 80 * s), control2: CGPoint(x: 170 * s, y: 110 * s))
                    far.addCurve(to: CGPoint(x: 540 * s, y: 96 * s), control1: CGPoint(x: 360 * s, y: 72 * s), control2: CGPoint(x: 430 * s, y: 112 * s))
                    far.addCurve(to: CGPoint(x: size.width, y: 84 * s), control1: CGPoint(x: 650 * s, y: 80 * s), control2: CGPoint(x: 740 * s, y: 104 * s))
                    far.addLine(to: CGPoint(x: size.width, y: size.height)); far.addLine(to: CGPoint(x: 0, y: size.height)); far.closeSubpath()
                    ctx.fill(far, with: .color(pal.far))
                    var mid = Path(); mid.move(to: CGPoint(x: 0, y: 160 * s))
                    mid.addCurve(to: CGPoint(x: 300 * s, y: 150 * s), control1: CGPoint(x: 100 * s, y: 134 * s), control2: CGPoint(x: 190 * s, y: 168 * s))
                    mid.addCurve(to: CGPoint(x: 640 * s, y: 148 * s), control1: CGPoint(x: 420 * s, y: 132 * s), control2: CGPoint(x: 520 * s, y: 166 * s))
                    mid.addCurve(to: CGPoint(x: size.width, y: 144 * s), control1: CGPoint(x: 730 * s, y: 136 * s), control2: CGPoint(x: 790 * s, y: 150 * s))
                    mid.addLine(to: CGPoint(x: size.width, y: size.height)); mid.addLine(to: CGPoint(x: 0, y: size.height)); mid.closeSubpath()
                    ctx.fill(mid, with: .color(pal.mid))
                    var near = Path(); near.move(to: CGPoint(x: 0, y: 192 * s))
                    near.addCurve(to: CGPoint(x: 420 * s, y: 186 * s), control1: CGPoint(x: 140 * s, y: 176 * s), control2: CGPoint(x: 260 * s, y: 198 * s))
                    near.addCurve(to: CGPoint(x: size.width, y: 184 * s), control1: CGPoint(x: 580 * s, y: 174 * s), control2: CGPoint(x: 700 * s, y: 196 * s))
                    near.addLine(to: CGPoint(x: size.width, y: size.height)); near.addLine(to: CGPoint(x: 0, y: size.height)); near.closeSubpath()
                    ctx.fill(near, with: .color(pal.near))

                    // The path walked so far (solid) and still ahead (dotted).
                    let trail = Color(hex: 0x6F5C88)
                    var walked = Path(); walked.move(to: CGPoint(x: 20 * s, y: 158 * s))
                    walked.addCurve(to: CGPoint(x: 300 * s, y: 148 * s), control1: CGPoint(x: 120 * s, y: 120 * s), control2: CGPoint(x: 220 * s, y: 160 * s))
                    walked.addCurve(to: CGPoint(x: companionX(s) , y: 132 * s), control1: CGPoint(x: 350 * s, y: 141 * s), control2: CGPoint(x: 380 * s, y: 132 * s))
                    ctx.stroke(walked, with: .color(trail), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    var ahead = Path(); ahead.move(to: CGPoint(x: companionX(s), y: 132 * s))
                    ahead.addCurve(to: CGPoint(x: 600 * s, y: 138 * s), control1: CGPoint(x: 470 * s, y: 132 * s), control2: CGPoint(x: 520 * s, y: 150 * s))
                    ahead.addCurve(to: CGPoint(x: 816 * s, y: 134 * s), control1: CGPoint(x: 680 * s, y: 126 * s), control2: CGPoint(x: 760 * s, y: 124 * s))
                    ctx.stroke(ahead, with: .color(trail.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 9]))
                    for x in [278.0, 556.0] {
                        let y: CGFloat = x == 278 ? 150 : 141
                        ctx.fill(Path(ellipseIn: CGRect(x: x * s - 5, y: y * s - 5, width: 10, height: 10)), with: .color(pal.sky))
                        ctx.stroke(Path(ellipseIn: CGRect(x: x * s - 5, y: y * s - 5, width: 10, height: 10)), with: .color(trail), lineWidth: 2.5)
                    }
                }
                .accessibilityHidden(true)

                CompanionView(character: model.settings.companion == .none ? .pip : model.settings.companion, state: model.companionState,
                              equipped: Shop.items.filter { model.equipped($0.id) }, name: model.settings.companionName, width: 40)
                    .offset(x: companionX(s) - 20, y: 102)

                ForEach(Array(JourneyLogic.regions.prefix(3).enumerated()), id: \.offset) { i, r in
                    let x: CGFloat = [20, 298, 576][i] * s
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if i > pos.regionIndex { Image(systemName: "lock").font(.system(size: 11)) }
                            Text(r.name).fontWeight(.semibold)
                        }
                        if i == pos.regionIndex { Text("\(Int(pos.hoursIntoRegion.rounded())) of 40 hours").font(.system(size: 12)) }
                        if i > pos.regionIndex { Text("Opens after \(Int((Double(i) * 40 - pos.totalHours).rounded())) more hours").font(.system(size: 12)) }
                    }
                    .foregroundStyle(pal.ink).offset(x: x, y: 16)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Journey map. \(JourneyLogic.regions[pos.regionIndex].name), \(Int(pos.hoursIntoRegion.rounded())) of 40 hours.")
    }

    private func companionX(_ s: CGFloat) -> CGFloat {
        let pos = model.journeyPosition
        let t = CGFloat(min(1, pos.hoursIntoRegion / 40))
        // Within the current region the companion walks across its third of the map.
        let regionLeft: CGFloat = [20, 298, 576][min(2, pos.regionIndex)]
        return (regionLeft + 260 * t + 12) * s
    }
}

struct LedgerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Why did I get these coins?").font(.title3.weight(.semibold))
            Text("Every coin comes from tracked work or a healthy habit. Opening the app earns nothing. Coins from focused time stop at 8 productive hours a day and the daily total stops at 100.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            let rows = model.ledgerRows.filter { !$0.ref.hasSuffix("seed") }
            List(rows) { r in
                HStack {
                    Text(r.dayKey).monospacedDigit().foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                    Text(describe(r))
                    Spacer()
                    Text(r.coins > 0 ? "+\(r.coins)" : "\(r.coins)").monospacedDigit().fontWeight(.medium)
                }
            }
            .frame(height: 300)
            HStack { Text("Balance: \(model.coins) coins").fontWeight(.medium); Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22).frame(width: 520)
    }

    private func describe(_ r: Store.LedgerRow) -> String {
        switch r.kind {
        case .focus: "Focused time, \(r.ref.replacingOccurrences(of: "focus-", with: "10-minute step "))"
        case .purchase: "Bought \(Shop.item(r.ref)?.name ?? r.ref)"
        case .quest: "Quest completed"
        default: r.kind.title
        }
    }
}

struct ChestSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let chest: Store.ChestRow
    @State private var result: ChestResult?
    @State private var opening = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Chest ready").font(.title3.weight(.semibold))
            if let r = result {
                if let item = r.item {
                    HStack(spacing: 14) {
                        CompanionView(character: model.settings.companion == .none ? .pip : model.settings.companion, state: .proud, equipped: [item], name: item.name, width: 72)
                        VStack(alignment: .leading) { Text(item.name).fontWeight(.semibold); Text("Added to your wardrobe").foregroundStyle(.secondary) }
                    }
                    .transition(.opacity)
                } else {
                    Text("You already own everything this chest could hold, so it gave \(r.coins) coins.")
                }
            } else {
                Text("Odds for this chest").fontWeight(.medium)
                ForEach(Shop.chestOdds(tier: chest.tier), id: \.label) { o in
                    HStack { Text(o.label); Spacer(); Text("\(o.percent)%").monospacedDigit() }.frame(maxWidth: 240)
                }
                Text("Contents are cosmetics. Nothing here costs real money.").font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                if result == nil {
                    Button("Open chest") {
                        opening = true
                        let delay = reduceMotion ? 0.2 : 1.2
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { guard result == nil else { return }; withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.4)) { result = model.openChest(chest) }; opening = false }
                    }.buttonStyle(.glassProminent).disabled(opening).keyboardShortcut(.defaultAction)
                    if opening { Button("Skip") { guard result == nil else { return }; withAnimation { result = model.openChest(chest) }; opening = false } }
                } else {
                    Button("Done") { dismiss() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22).frame(width: 400)
    }
}
