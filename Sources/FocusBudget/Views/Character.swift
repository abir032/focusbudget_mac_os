import SwiftUI
import FBCore

extension AppModel {
    /// Picking a ready-made character brings its own look, name and temperament.
    func chooseCrew(_ m: CrewMember) {
        guard !(settings.crewOn && settings.crewLook.member == m) else { return }
        update { s in s.crewOn = true; s.crewLook = m.look; s.temperament = isPro ? m.temperament : .calm }
    }
}

/// All four on one long pier. The one you point at or choose waves.
struct CrewLineUp: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Binding var chosen: CrewMember
    var figure: CGFloat = 210
    var body: some View {
        let mood = model.sceneMood(dark: scheme == .dark)
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                if let mood { SceneView(mood: mood, productiveMode: false, focus: CGPoint(x: 0.5, y: 0.5), zones: [.init(x: 0.06...0.94, y: 0.74...0.92)]) } else { FB.Ink.paperSunk }
                Pier(night: mood == .night, planks: 15).frame(width: g.size.width * 0.84, height: 76).offset(y: 28)
                HStack(spacing: 0) {
                    ForEach(CrewMember.allCases) { m in
                        Button { chosen = m } label: { CrewView(act: .gesture(chosen == m ? .wave : .stand), look: m.look).frame(width: figure, height: figure).frame(width: 60).frame(maxWidth: .infinity).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel("\(m.name). \(m.character)").accessibilityAddTraits(chosen == m ? .isSelected : [])
                    }
                }
                .frame(width: g.size.width * 0.78).padding(.bottom, 26)
            }
        }
    }
}

/// Make your own (spec CH4). Skin, headwear and aids are always free.
struct MakeCharacterView: View {
    @Environment(AppModel.self) private var model
    @State private var look = CrewMember.mina.look
    @State private var range = CrewRange.errands
    @State private var pro = false
    var close: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            CrewStage(act: .gesture(.wave), look: look, figure: 390, pierWidth: 288, pierHeight: 90, pierShows: 140, radius: FB.Radius.sheet)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 10) {
                        Text("Name").fontWeight(.medium)
                        TextField("Name", text: $look.name).textFieldStyle(.roundedBorder).frame(width: 100)
                        Button("Shuffle") { need { var g = SystemRandomNumberGenerator(); let n = look.name; look = .shuffled(using: &g); look.name = n } }.buttonStyle(.outline(height: 28))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(FB.Ink.paper.opacity(0.86))).padding(.bottom, 14)
                }
                .frame(width: 340).padding(8)
            VStack(alignment: .leading, spacing: 0) {
                Text("Make someone you’d listen to").font(.system(size: 18, weight: .semibold)).padding(.bottom, 16)
                Hairline()
                part("Hair") {
                    Wrap(spacing: 6) { ForEach(HairStyle.allCases) { h in chip(h.label, on: look.style == h) { if h.isHeadwear { look.style = h; look.beard = false } else { need { look.style = h } } } } }
                }
                part("Hair colour") { swatches(CrewLook.hairColours, look.hair) { c in need { look.hair = c } } }
                part("Skin") { swatches(CrewLook.skins, look.skin) { look.skin = $0 } }
                part("Hoodie") { swatches(CrewLook.tops, look.top) { c in need { look.top = c } } }
                part("Details") {
                    Wrap(spacing: 6) {
                        chip("Glasses", on: look.glasses) { need { look.glasses.toggle() } }
                        chip("Beard", on: look.beard) { need { look.beard.toggle() } }
                        chip("Hearing aid", on: look.hearingAid) { look.hearingAid.toggle() }
                        chip("Wheelchair", on: look.wheelchair) { look.wheelchair.toggle(); if look.wheelchair { look.cane = false } }
                        chip("Cane", on: look.cane) { look.cane.toggle(); if look.cane { look.wheelchair = false } }
                        chip("Prosthesis", on: look.prosthesis) { look.prosthesis.toggle() }
                    }
                }
                Text("Where it can go").font(.system(size: 14, weight: .semibold)).padding(.top, 20).padding(.bottom, 6)
                ForEach(CrewRange.allCases) { r in
                    Button { if r == .roam { need { range = r } } else { range = r } } label: {
                        HStack(spacing: 10) {
                            Circle().strokeBorder(range == r ? FB.Ink.ink : FB.Ink.stone, lineWidth: range == r ? 4.5 : 1.2).frame(width: 15, height: 15)
                            Text(r.label).fontWeight(.medium).frame(width: 106, alignment: .leading)
                            Text(r.blurb).foregroundStyle(FB.Ink.ink2)
                        }.frame(height: 27).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(range == r ? .isSelected : [])
                }
                Spacer(minLength: 16)
                HStack(spacing: 10) {
                    if !model.isPro { Text("Skin, headwear and aids are free.").foregroundStyle(FB.Ink.ink2) }
                    Spacer()
                    Button("Cancel", action: close).buttonStyle(.raised).keyboardShortcut(.cancelAction)
                    Button("Use this character") {
                        model.update { s in s.crewOn = true; s.crewLook = look; s.crewRange = range; if s.crewLook.name.trimmingCharacters(in: .whitespaces).isEmpty { s.crewLook.name = look.member.name } }
                        close()
                    }.buttonStyle(.ink).keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 30).padding(.vertical, 34)
        }
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink).frame(width: 880, height: 640).background(FB.Ink.paper)
        .onAppear { look = model.settings.crewLook; range = model.settings.crewRange }
        .sheet(isPresented: $pro) { ProSheet(feature: .playfulLayer) }
    }

    private func need(_ change: () -> Void) { if model.isPro { change() } else { pro = true } }
    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { Text(title).fontWeight(.medium).frame(width: 82, alignment: .leading); content(); Spacer(minLength: 0) }.padding(.vertical, 9)
            Hairline()
        }
    }
    private func chip(_ t: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).fontWeight(.medium).padding(.horizontal, 12).frame(height: 27).foregroundStyle(on ? FB.Ink.paper : FB.Ink.ink)
                .background(Capsule().fill(on ? FB.Ink.ink : .clear)).overlay(Capsule().strokeBorder(on ? .clear : FB.Ink.stone)).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func swatches(_ colours: [UInt32], _ now: UInt32, _ pick: @escaping (UInt32) -> Void) -> some View {
        HStack(spacing: 9) {
            ForEach(Array(colours.enumerated()), id: \.offset) { i, c in
                Button { pick(c) } label: { Circle().fill(Color(hex: c)).frame(width: 27, height: 27).overlay { if c == now { Circle().strokeBorder(FB.Ink.ink, lineWidth: 1.6).padding(-3.5) } } }
                    .buttonStyle(.plain).accessibilityLabel("Colour \(i + 1) of \(colours.count)").accessibilityAddTraits(c == now ? .isSelected : [])
            }
        }.padding(.leading, 3)
    }
}

/// The corner on Today: one thing to do away from the screen, and the character showing it (spec CH12).
struct ActivityCorner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    /// Early in the day there is nothing to suggest, so it only keeps you company.
    var quiet = false
    @State private var chosen: CrewActivity?

    var body: some View {
        let pick = quiet ? nil : chosen ?? model.suggestedActivity
        let words = quiet ? ("Good to see you.", "Suggestions start once there is something to go on.") : model.activityWords(pick)
        let hasTask = model.currentTask != nil
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.0).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(words.1).foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .bottom, spacing: room == .wide ? 14 : 10) {
                CrewStage(act: pick.map { .gesture($0.gesture) } ?? model.crewAlongside, figure: 186, pierWidth: room == .wide ? 128 : 108, pierHeight: 50, pierShows: 34, plays: 2, showsCrew: model.settings.crewOn)
                    .frame(width: room == .wide ? 146 : 122, height: 222)
                if !quiet, model.activeBlock == nil, !model.suggestionsOff {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(CrewActivity.allCases.filter { ($0 != .task || hasTask) && ActivityPicker.fits($0, minutesToMeeting: model.minutesToMeeting) }) { a in
                            Button { chosen = a } label: {
                                HStack { Text(a.label(wheelchair: model.settings.crewLook.wheelchair)).fontWeight(a == pick ? .semibold : .regular).lineLimit(1); Spacer(minLength: 4); if let m = a.minutes { Text("\(m) min").foregroundStyle(FB.Ink.ink2) } }
                                    .padding(.horizontal, 11).frame(height: 32).background(Capsule().fill(a == pick ? FB.Ink.press : .clear)).contentShape(Capsule())
                            }.buttonStyle(.plain).accessibilityAddTraits(a == pick ? .isSelected : [])
                        }
                        if let pick { Button("Start") { model.startActivity(pick); chosen = nil }.buttonStyle(.ink(height: 34, wide: true)).padding(.top, 10) }
                        Button("Not today") { model.noSuggestionsToday(); chosen = nil }.buttonStyle(.quietLink).font(.system(size: 12)).frame(maxWidth: .infinity).padding(.top, 8)
                    }
                }
            }
        }
    }
}
