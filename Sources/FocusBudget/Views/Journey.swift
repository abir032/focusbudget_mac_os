import SwiftUI
import FBCore
import FBStore

struct CoinsNote: View {
    @Environment(AppModel.self) private var model
    @State private var show = false
    var body: some View {
        HStack(spacing: 10) {
            Text("\(Text("\(model.coins)").fontWeight(.semibold)) \(Text("coins").foregroundStyle(FB.Ink.ink2))").monospacedDigit()
            Button("Where they came from") { show = true }.buttonStyle(.inkLink).fontWeight(.medium)
        }
        .sheet(isPresented: $show) { LedgerSheet() }
    }
}

/// Journey (UI guideline 9.7): the walk, how far it is, today's quests, and the character's things.
struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    @State var category: ShopCategory = .outfit
    @State private var chestToOpen: Store.ChestRow?
    @State private var buying: ShopItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                JourneyScene().frame(height: 230)
                RegionProgress().padding(.top, 22)
                room.row(spacing: room == .wide ? 56 : 32) {
                    left.frame(maxWidth: room == .narrow ? .infinity : room == .medium ? 250 : 330, alignment: .leading)
                    things.frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 34)
                badges.padding(.top, 34)
            }
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 28)
        }
        .sheet(item: $chestToOpen) { ChestSheet(chest: $0) }
        .confirmationDialog("Buy \(buying?.name ?? "")?", isPresented: Binding(get: { buying != nil }, set: { if !$0 { buying = nil } }), titleVisibility: .visible) {
            if let b = buying { Button("Buy for \(b.price) coins") { _ = model.buy(b); buying = nil }.disabled(model.coins < b.price) }
            Button("Cancel", role: .cancel) { buying = nil }
        } message: {
            Text(model.coins >= (buying?.price ?? 0) ? (buying?.category == .appIcon ? iconWords : "It only changes how things look. Tracking, budgets and reminders stay the same.") : "You need \((buying?.price ?? 0) - model.coins) more coins.")
        }
    }

    private var iconWords: String {
        "The Dock shows it while the app is open." + (model.settings.displayMode == .menuBarOnly ? " Focus Budget is only in the menu bar now, so you would not see it until you show it in the Dock in Settings." : "")
    }

    private var left: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Today").font(.system(size: 15, weight: .semibold)).padding(.bottom, 6)
            ForEach(model.questProgress) { q in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(q.template.title).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                        Text(q.done ? "Done" : q.detail).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2)
                    }
                    Spacer()
                    if q.done { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true) }
                    Text("\(q.template.reward)").fontWeight(.semibold).monospacedDigit().accessibilityLabel("\(q.template.reward) coins")
                }
                .padding(.vertical, 6).frame(minHeight: 49).accessibilityElement(children: .combine)
                Hairline()
            }
            Text(streakWords).foregroundStyle(FB.Ink.ink2).padding(.top, 12)
            HStack(spacing: 12) {
                if let ready = model.unopenedChests.first {
                    Text(model.unopenedChests.count == 1 ? "A chest is ready." : "\(model.unopenedChests.count) chests are ready.").fontWeight(.semibold)
                    Button("Open") { chestToOpen = ready }.buttonStyle(.ink(height: 28))
                } else { Text("Next chest in \(Int(model.journeyPosition.hoursToNextChest.rounded(.up))) focus hours.").foregroundStyle(FB.Ink.ink2) }
            }
            .padding(.top, 8)
        }
    }

    private var streakWords: String {
        let now = model.streak.current, best = model.streak.best
        guard now > 0 else { return best > 0 ? "Your best is \(best) balanced days in a row." : "A balanced day keeps to your budget." }
        return "\(ChartWords.word(now)) balanced \(now == 1 ? "day" : "days in a row"). \(best > now ? "Your best is \(ChartWords.word(best).lowercased())." : "That is your best.")"
    }

    private var things: some View {
        VStack(alignment: .leading, spacing: 16) {
            let title = Text(model.settings.crewOn ? "\(model.settings.crewLook.name)’s things" : "Things").font(.system(size: 15, weight: .semibold)).fixedSize()
            let kinds = PillPicker(options: ShopCategory.allCases, selection: $category) { c in
                switch c { case .outfit: "To wear"; case .backdrop: "Light"; case .capsuleSkin: "Tapes"; case .ribbonTexture: "Day"; case .appIcon: "Icon" }
            }.fixedSize()
            ViewThatFits(in: .horizontal) {
                HStack { title; Spacer(minLength: 20); kinds }
                VStack(alignment: .leading, spacing: 10) { title; kinds }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: room == .medium ? 3 : 4), spacing: 20) {
                ForEach(Shop.items.filter { $0.category == category }) { tile($0) }
            }
        }
    }

    private func tile(_ item: ShopItem) -> some View {
        let owned = model.owns(item.id), worn = model.equipped(item.id)
        return Button { if owned { model.toggleEquip(item) } else { buying = item } } label: {
            VStack(spacing: 2) {
                ItemArt(item: item).frame(width: 52, height: 52).padding(6)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(worn ? FB.Ink.press : .clear))
                Text(item.name).fontWeight(.medium).lineLimit(1).padding(.top, 4)
                Text(worn ? "In use" : owned ? "Owned" : "\(item.price) coins").font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).monospacedDigit()
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(worn ? .isSelected : [])
    }

    private var badges: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Badges").font(.system(size: 15, weight: .semibold))
            LazyVGrid(columns: room == .narrow ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: room == .wide ? 48 : 28), GridItem(.flexible())], spacing: 0) {
                ForEach(Badges.all) { b in
                    let when = model.badges[b.id]
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(b.title).fontWeight(.semibold)
                                Text(b.detail).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2)
                            }
                            Spacer()
                            if let when { Text(when, format: .dateTime.day().month()) } else { Text("Not yet").foregroundStyle(FB.Ink.ink2) }
                        }.frame(height: 49)
                        Hairline()
                    }
                }
            }
        }
    }
}

/// Small drawings of the things to wear, in the character's own line.
struct ItemArt: View {
    let item: ShopItem
    var body: some View {
        switch item.category {
        case .outfit:
            Canvas { ctx, size in
                ctx.scaleBy(x: size.width / 40, y: size.height / 40)
                for (d, colour) in Self.parts[item.id] ?? [] {
                    let p = Path(SVGPath.path(d))
                    if let colour { ctx.fill(p, with: .color(Color(hex: colour))) }
                    ctx.stroke(p, with: .color(FB.Ink.ink), style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
                }
            }
        case .backdrop:
            StillScene(mood: item.id == "dusk" ? .dusk : item.id == "night-sky" ? .night : .day).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        case .appIcon:
            if let i = DockIcon.image(item.id, side: 128) { Image(decorative: i, scale: 2).resizable() }
        case .ribbonTexture:
            Canvas { ctx, size in
                let p = Path(roundedRect: CGRect(x: 1, y: size.height / 2 - 15, width: size.width - 2, height: 30), cornerRadius: 3)
                ctx.fill(p, with: .color(FB.Ink.ink)); ctx.ribbonTexture(item.id, in: p)
            }
        case .capsuleSkin:
            Canvas { ctx, size in
                let r = CGRect(x: 1, y: size.height / 2 - 7, width: size.width - 2, height: 14), paper = FB.Ink.paper.opacity(0.6)
                ctx.fill(Path(roundedRect: r, cornerRadius: 7), with: .color(FB.Ink.ink))
                for x in stride(from: 8.0, to: size.width - 5, by: 6) {
                    switch item.id {
                    case "dotted": ctx.fill(Path(ellipseIn: CGRect(x: x - 1, y: r.midY - 1, width: 2.4, height: 2.4)), with: .color(paper))
                    case "ribbed": ctx.fill(Path(CGRect(x: x, y: r.minY + 3, width: 1.2, height: 8)), with: .color(paper))
                    default: ctx.fill(Path(CGRect(x: x, y: r.midY - 0.6, width: 3.6, height: 1.2)), with: .color(paper))
                    }
                }
            }
        }
    }
    private static let parts: [String: [(String, UInt32?)]] = [
        "knit-hat": [("M20 5C22 5 23 6.5 23 8C23 9.5 22 11 20 11C18 11 17 9.5 17 8C17 6.5 18 5 20 5Z", 0xF3F1EC), ("M8 28C8 16 13 11 20 11C27 11 32 16 32 28Z", 0xB9796A), ("M6 28H34V33H6Z", 0xB9796A)],
        "round-glasses": [("M11 14C15 14 17 17 17 20C17 23 15 26 11 26C7 26 5 23 5 20C5 17 7 14 11 14Z", nil), ("M29 14C33 14 35 17 35 20C35 23 33 26 29 26C25 26 23 23 23 20C23 17 25 14 29 14Z", nil), ("M17 19Q20 17 23 19", nil)],
        "rain-cape": [("M6 34C6 16 11 6 20 6C29 6 34 16 34 34Z", 0xDAA340), ("M13 18Q20 23 27 18", nil)],
        "paper-lantern": [("M15 6H25V11H15Z", 0xDAA340), ("M12 11H28V32Q28 34 26 34H14Q12 34 12 32Z", 0xDAA340), ("M20 18C23 18 24 20 24 22C24 24 23 26 20 26C17 26 16 24 16 22C16 20 17 18 20 18Z", 0xF3F1EC)],
        "wool-scarf": [("M5 14Q20 24 35 14L34 22Q20 30 6 22Z", 0x7C9A86), ("M24 24H30L31 35H25Z", 0x7C9A86)],
        "bow-tie": [("M20 20L7 12V28Z", 0xB9796A), ("M20 20L33 12V28Z", 0xB9796A), ("M17.5 17.5H22.5V22.5H17.5Z", 0x0E0E0E)],
        "trail-boots": [("M7 7H17V29H7Z", 0x8A6543), ("M23 7H33V29H23Z", 0x8A6543), ("M5 29H18V34H5Z", 0x0E0E0E), ("M22 29H35V34H22Z", 0x0E0E0E)],
        "meadow-flower": [("M20 4C24 4 25 7 25 9C25 12 23 14 20 14C17 14 15 12 15 9C15 7 16 4 20 4Z", 0xDAA340), ("M20 26C24 26 25 29 25 31C25 34 23 36 20 36C17 36 15 34 15 31C15 29 16 26 20 26Z", 0xDAA340), ("M9 15C12 15 14 17 14 20C14 23 12 25 9 25C6 25 4 23 4 20C4 17 6 15 9 15Z", 0xDAA340), ("M31 15C34 15 36 17 36 20C36 23 34 25 31 25C28 25 26 23 26 20C26 17 28 15 31 15Z", 0xDAA340), ("M20 17C22 17 23 18.500 23 20C23 21.5 22 23 20 23C18 23 17 21.5 17 20C17 18.500 18 17 20 17Z", 0x0E0E0E)],
        "sun-hat": [("M11 24C11 12 15 9 20 9C25 9 29 12 29 24Z", 0xE3C58A), ("M3 26Q20 19 37 26Q20 33 3 26Z", 0xE3C58A)]
    ]
}

/// The living place at the top of the Journey. The light follows the clock, unless a light was chosen from the shop.
struct JourneyScene: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var link = StageLink()
    private var mood: SceneMood {
        switch model.equippedItem(slot: "backdrop")?.id {
        case "dusk": .dusk
        case "meadow-day": .day
        case "night-sky": .night
        default: model.sceneMood(dark: scheme == .dark) ?? .at(model.now)
        }
    }

    var body: some View {
        GeometryReader { g in
            let share = min(1, model.journeyPosition.hoursIntoRegion / JourneyLogic.hoursPerRegion)
            SceneView(mood: mood, productiveMode: model.settings.productiveMode, focus: CGPoint(x: 0.5, y: 0.565),
                      zones: [.init(x: 0.05...0.4, y: 0.80...0.84), .init(x: 0.55...0.95, y: 0.80...0.84)], link: link)
            ZStack(alignment: .bottomLeading) {
                Pier(night: mood == .night, planks: Int(g.size.width / 38), flat: true).frame(height: 52).offset(y: 12)
                if model.settings.crewOn, !model.settings.reducePlayful {
                    CrewView(act: .gesture(.walk), facingRight: true, link: link).frame(width: 172, height: 172).offset(x: 10 + (g.size.width - 192) * share, y: -26)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: FB.Radius.scene, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(JourneyLogic.regions[model.journeyPosition.regionIndex].name)
    }
}

/// The Journey's place while it is off: what it is, and the way to turn it on.
struct JourneyOffer: View {
    @Environment(AppModel.self) private var model
    @State private var pro = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                JourneyScene().frame(height: 230).padding(.bottom, 16)
                Text("Walk the Journey").font(.system(size: 22, weight: .semibold))
                Text("Focused work moves \(model.settings.crewOn ? model.settings.crewLook.name : "you") along the path and earns coins. Only real work and breaks count, and coins only change how things look.\(model.isPro ? "" : " This is part of Pro.")")
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 460, alignment: .leading)
                Button(model.isPro ? "Start walking" : model.entitlements.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { pro = !model.turnOnJourney() }
                    .buttonStyle(.ink).padding(.top, 8)
            }
            .padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 28).frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $pro) { ProSheet(feature: .playfulLayer) }
    }
}

/// Hours to the next region. Text and progress stay off the picture.
private struct RegionProgress: View {
    @Environment(\.room) private var room
    @Environment(AppModel.self) private var model

    var body: some View {
        let pos = model.journeyPosition, per = JourneyLogic.hoursPerRegion, regions = JourneyLogic.regions
        let here = regions[pos.regionIndex].name, left = Int(max(0, per - pos.hoursIntoRegion).rounded(.up))
        room.row(alignment: .center, spacing: 40, stacked: 16) {
            if pos.regionIndex + 1 < regions.count {
                Hero(number: "\(left)", title: "focus \(left == 1 ? "hour" : "hours") to \(regions[pos.regionIndex + 1].name)", detail: "\(Int(pos.hoursIntoRegion)) of \(Int(per)) walked in \(here)", size: 64)
            } else { Text("\(here), the last region").font(.system(size: 17, weight: .semibold)) }
            if room != .narrow { Spacer(minLength: 0) }
            Tape(value: pos.hoursIntoRegion, scale: TapeScale(max: per, minor: 5, major: 10), label: "\(Int(pos.hoursIntoRegion)) of \(Int(per)) hours walked").frame(minWidth: 180, maxWidth: room == .narrow ? .infinity : room == .medium ? 200 : 390)
        }
    }
}

struct LedgerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Why did I get these coins?").font(.title3.weight(.semibold))
            Text("Every coin comes from tracked work or a healthy habit. Opening the app earns nothing. Coins from focused time stop at 8 productive hours a day and the daily total stops at 100.")
                .foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true)
            let rows = model.ledgerRows.filter { !$0.ref.hasSuffix("seed") }
            List(rows) { r in
                HStack {
                    Text(r.dayKey).monospacedDigit().foregroundStyle(FB.Ink.ink2).frame(width: 90, alignment: .leading)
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
                        ItemArt(item: item).frame(width: 64, height: 64)
                        VStack(alignment: .leading) { Text(item.name).fontWeight(.semibold); Text("Added to your wardrobe").foregroundStyle(FB.Ink.ink2) }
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
                Text("Contents are cosmetics. Nothing here costs real money.").font(.callout).foregroundStyle(FB.Ink.ink2)
            }
            HStack {
                Spacer()
                if result == nil {
                    Button("Open chest") {
                        opening = true
                        let delay = reduceMotion ? 0.2 : 1.2
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { guard result == nil else { return }; withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.4)) { result = model.openChest(chest) }; opening = false }
                    }.buttonStyle(.ink).disabled(opening).keyboardShortcut(.defaultAction)
                    if opening { Button("Skip") { guard result == nil else { return }; withAnimation { result = model.openChest(chest) }; opening = false } }
                } else {
                    Button("Done") { dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22).frame(width: 400)
    }
}
