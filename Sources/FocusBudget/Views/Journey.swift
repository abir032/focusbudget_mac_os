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
                VStack(alignment: .leading, spacing: 18) {
                    JourneyScene().frame(height: 230)
                    RegionProgress()
                }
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
        case .backdrop: RoundedRectangle(cornerRadius: 10, style: .continuous).fill(BackdropPalette.colors(for: item.id).ground).padding(14)
                .overlay { Circle().fill(BackdropPalette.colors(for: item.id).sun).frame(width: 14, height: 14).offset(x: 18, y: -14) }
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

/// Colours for the backdrop tiles in the wardrobe.
enum BackdropPalette {
    static func colors(for backdrop: String) -> (ground: Color, sun: Color) {
        switch backdrop {
        case "dusk": (Color(hex: 0xC9B4B8), Color(hex: 0xF0B889))
        case "meadow-day": (Color(hex: 0xA9CB8C), Color(hex: 0xF8E7A6))
        case "night-sky": (Color(hex: 0x3A4668), Color(hex: 0xF3EBC8))
        default: (Color(hex: 0xDADDCB), Color(hex: 0xF6E3C4))
        }
    }
}

/// The living place at the top of the Journey (0.11). The light follows the clock, unless a backdrop is worn.
struct JourneyScene: View {
    @Environment(AppModel.self) private var model

    private var mood: SceneMood {
        switch model.equippedItem(slot: "backdrop")?.id {
        case "dusk": .dusk
        case "meadow-day": .day
        case "night-sky": .night
        default: .at(model.now)
        }
    }

    var body: some View {
        GeometryReader { g in
            let x = (g.size.width - 90) * min(1, model.journeyPosition.hoursIntoRegion / JourneyLogic.hoursPerRegion)
            SceneView(mood: mood, productiveMode: model.settings.productiveMode, focus: CGPoint(x: 0.5, y: 0.565),
                      zones: [.init(x: 0.05...0.4, y: 0.80...0.84), .init(x: 0.55...0.95, y: 0.80...0.84)])
            ZStack(alignment: .bottomLeading) {
                Pier().frame(height: 38)
                if !model.settings.reducePlayful {
                    CompanionView(character: model.settings.companion == .none ? .pip : model.settings.companion, state: model.companionState,
                                  equipped: Shop.items.filter { model.equipped($0.id) }, name: model.settings.companionName, width: 56)
                        .offset(x: 16 + x, y: -29)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(JourneyLogic.regions[model.journeyPosition.regionIndex].name)
    }
}

/// Plank walkway along the bottom of the scene.
private struct Pier: View {
    var body: some View {
        Canvas { g, size in
            let ink = Color(hex: 0x0E0E0E), top = 17.7, edge = 31.0
            g.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: top)), with: .color(Color(hex: 0xC8B08A)))
            g.fill(Path(CGRect(x: 0, y: top, width: size.width, height: edge - top)), with: .color(Color(hex: 0xB39A74)))
            var planks = Path(), lines = Path()
            for x in stride(from: 38.0, to: size.width, by: 38) { planks.move(to: CGPoint(x: x, y: 0)); planks.addLine(to: CGPoint(x: x, y: edge)) }
            for y in [0.8, top, edge] { lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y)) }
            g.stroke(planks, with: .color(ink.opacity(0.45)), lineWidth: 1.1)
            g.stroke(lines, with: .color(ink), lineWidth: 1.6)
        }
        .accessibilityHidden(true)
    }
}

/// Hours to the next region. Text and progress stay off the picture.
private struct RegionProgress: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pos = model.journeyPosition, per = JourneyLogic.hoursPerRegion, regions = JourneyLogic.regions
        let here = regions[pos.regionIndex].name, left = max(0, per - pos.hoursIntoRegion)
        HStack(alignment: .center, spacing: 32) {
            HStack(spacing: 12) {
                if pos.regionIndex + 1 < regions.count {
                    Text("\(Int(left.rounded(.up)))").font(.system(size: 48, weight: .black)).fontWidth(.condensed).monospacedDigit()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("focus hours to \(regions[pos.regionIndex + 1].name)").font(.system(size: 15, weight: .semibold))
                        Text("\(Int(pos.hoursIntoRegion)) of \(Int(per)) walked in \(here)").foregroundStyle(.secondary)
                    }
                } else {
                    Text("\(here), the last region").font(.system(size: 15, weight: .semibold))
                }
            }
            Spacer(minLength: 0)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(FB.track)
                    Capsule().fill(Color.primary).frame(width: max(10, g.size.width * min(1, pos.hoursIntoRegion / per)))
                }
            }
            .frame(width: 300, height: 10)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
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
