import SwiftUI
import UniformTypeIdentifiers
import AppKit
import UserNotifications
import FBCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, budget, reminders, crew, privacy, licence
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .budget: "capsule.lefthalf.filled"
        case .reminders: "bubble"
        case .crew: "person"
        case .privacy: "lock"
        case .licence: "rosette"
        }
    }
}

/// Six tabs on paper. In its own window the tabs sit on glass over the place; in the dashboard they sit on the sheet.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    var ownWindow = false

    var body: some View {
        let sheet = RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous)
        VStack(spacing: 7) {
            HStack(spacing: 4) { ForEach(SettingsTab.allCases) { tab($0) } }
                .frame(maxWidth: .infinity).frame(height: ownWindow ? 84 : 68)
                .background { if ownWindow { sheet.fill(.ultraThinMaterial) } }
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    switch model.settingsTab {
                    case .general: GeneralTab()
                    case .budget: BudgetTab()
                    case .reminders: RemindersTab()
                    case .crew: CrewTab()
                    case .privacy: PrivacyTab()
                    case .licence: LicenceTab()
                    }
                }
                .frame(maxWidth: 640, alignment: .leading).padding(.horizontal, room == .wide ? 60 : 32).padding(.vertical, 26).frame(maxWidth: .infinity)
            }
            .id(model.settingsTab)
            .background { if ownWindow { FB.Ink.paper } }
            .clipShape(ownWindow ? sheet : RoundedRectangle(cornerRadius: 0, style: .continuous))
        }
        .padding(ownWindow ? 8 : 0)
        .background { if ownWindow { WindowBackdrop() } }
        .background { if ownWindow { WindowButtonsInset() } }
        .ignoresSafeArea(edges: ownWindow ? .all : [])
        .frame(minWidth: ownWindow ? 760 : 0, minHeight: ownWindow ? 700 : 0)
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink)
    }

    private func tab(_ t: SettingsTab) -> some View {
        let on = model.settingsTab == t
        return Button { model.settingsTab = t } label: {
            VStack(spacing: 5) { Image(systemName: t.symbol).font(.system(size: 15)).frame(height: 18); Text(t.title).font(.system(size: 12, weight: on ? .semibold : .regular)) }
                .frame(width: 84, height: 54).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(on ? FB.Ink.press : .clear)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Rows

struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 15, weight: .semibold)).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 12)
                control
            }
            .padding(.vertical, 6).frame(minHeight: 45)
            Hairline()
        }
    }
}

struct SwitchRow: View {
    let title: String
    var detail: String?
    @Binding var on: Bool
    var body: some View { SettingsRow(title: title, detail: detail) { Toggle(title, isOn: $on).toggleStyle(InkSwitchOnly()) } }
}

/// The ink switch without its words, which the row already shows.
private struct InkSwitchOnly: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) { EmptyView() }.toggleStyle(.ink)
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

struct MenuRow<T: Hashable>: View {
    let title: String
    var detail: String?
    let options: [(T, String)]
    @Binding var value: T
    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Picker(title, selection: $value) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }.labelsHidden().fixedSize()
        }
    }
}

struct SegmentRow<T: Hashable>: View {
    let title: String
    var detail: String?
    let options: [(T, String)]
    @Binding var value: T
    var body: some View {
        SettingsRow(title: title, detail: detail) {
            HStack(spacing: 0) {
                ForEach(options, id: \.0) { o in
                    let on = o.0 == value
                    Button { value = o.0 } label: {
                        Text(o.1).fontWeight(on ? .semibold : .regular).padding(.horizontal, 13).frame(height: 26)
                            .background { if on { Capsule().fill(FB.Ink.segment).shadow(color: .black.opacity(0.12), radius: 2, y: 1) } }.contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(3).background(Capsule().fill(FB.Ink.tape))
        }
    }
}

struct RadioRow: View {
    let title: String
    let detail: String
    var note: String?
    let on: Bool
    var action: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    Circle().strokeBorder(on ? FB.Ink.ink : FB.Ink.stone, lineWidth: on ? 5 : 1.2).frame(width: 17, height: 17)
                    VStack(alignment: .leading, spacing: 1) { Text(title).fontWeight(.medium); Text(detail).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true) }
                    Spacer(minLength: 8)
                    if let note { Text(note).foregroundStyle(FB.Ink.ink2) }
                }
                .padding(.vertical, 5).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            Hairline()
        }
    }
}

struct InkSlider: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 5
    let label: String
    var unit = "minutes"
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 18, x = w * CGFloat(min(range.upperBound, max(range.lowerBound, value)) - range.lowerBound) / CGFloat(range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(FB.Ink.tape).frame(height: 5)
                Capsule().fill(FB.Ink.ink).frame(width: x + 9, height: 5)
                Circle().fill(FB.Ink.paperRaised).overlay(Circle().strokeBorder(FB.Ink.stone)).frame(width: 18, height: 18).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { set(Double(range.lowerBound) + Double(($0.location.x - 9) / w) * Double(range.upperBound - range.lowerBound)) })
        }
        .frame(width: 210, height: 24)
        .accessibilityElement().accessibilityLabel(label).accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { set(Double(value + ($0 == .increment ? step : -step))) }
    }
    private func set(_ v: Double) { value = min(range.upperBound, max(range.lowerBound, Int((v / Double(step)).rounded()) * step)) }
}

private struct TimePicker: View {
    let title: String
    @Binding var minute: Int
    var body: some View {
        Picker(title, selection: $minute) {
            ForEach(Array(Set(stride(from: 0, to: 1440, by: 30)).union([minute])).sorted(), id: \.self) { Text(String(format: "%02d:%02d", $0 / 60, $0 % 60)).tag($0) }
        }.labelsHidden().fixedSize()
    }
}
struct WorkHoursPickers: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 10) { TimePicker(title: "Work starts", minute: model.binding(\.workHours.startMinute)); Text("to"); TimePicker(title: "Work ends", minute: model.binding(\.workHours.endMinute)) }.fixedSize()
    }
}

/// Four stills to save (spec PL4). The app never changes the wallpaper itself.
struct WallpaperRow: View {
    @State private var saved: String?
    @State private var small: [SceneMood: CGImage] = [:]

    var body: some View {
        SettingsRow(title: "Matching wallpapers", detail: saved ?? "Save one, then set it in System Settings, Wallpaper") {
            HStack(spacing: 8) {
                ForEach(SceneMood.allCases, id: \.self) { m in
                    Button { save(m) } label: {
                        ZStack { FB.Ink.tape; if let i = small[m] { Image(decorative: i, scale: 2).resizable().aspectRatio(contentMode: .fill) } }
                            .frame(width: 56, height: 35).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(FB.Ink.edge))
                    }
                    .buttonStyle(.plain).help("Save \(m.wallpaperName)…").accessibilityLabel("Save the \(m.wallpaperName.lowercased()) wallpaper")
                }
            }
        }
        .task { for m in SceneMood.allCases where small[m] == nil { small[m] = await Task.detached { Self.thumbnail(m) }.value } }
    }

    nonisolated private static func thumbnail(_ m: SceneMood) -> CGImage? {
        guard let url = AppResource.url("Scenes/islands-\(m.rawValue).webp"), let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary)
    }

    private func save(_ m: SceneMood) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.jpeg]
        panel.nameFieldStringValue = "Focus Budget, \(m.wallpaperName).jpg"
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saved = Self.write(m, to: url) ? "Saved as \(url.lastPathComponent). Set it in System Settings, Wallpaper" : "It could not be saved there. Try another folder"
    }
    static func write(_ m: SceneMood, to url: URL) -> Bool {
        guard let art = ScenePicture.art(m), let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(out, art, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        return CGImageDestinationFinalize(out)
    }
}
extension SceneMood {
    var wallpaperName: String { switch self { case .dawn: "Early morning"; case .day: "Daytime"; case .dusk: "Evening"; case .night: "Night" } }
}

struct Quiet: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
}

struct LockedNote: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @State private var show = false
    var body: some View { ProLockNote(feature: feature, showSheet: $show).sheet(isPresented: $show) { ProSheet(feature: feature) } }
}

private func openSystem(_ pane: String) { if let u = URL(string: "x-apple.systempreferences:com.apple.\(pane)") { NSWorkspace.shared.open(u) } }

// MARK: - General

private struct GeneralTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        SettingsGroup(title: "Focus Budget") {
            SwitchRow(title: "Open at login", on: model.binding(\.launchAtLogin))
            MenuRow(title: "Show in", options: DisplayMode.allCases.map { ($0, $0.label) }, value: model.binding(\.displayMode))
            SwitchRow(title: "Show minutes left in the menu bar", on: model.binding(\.menuBarShowsText))
            MenuRow(title: "What you do", detail: "Sorts apps you have not sorted yourself", options: Role.allCases.map { ($0, $0.label) }, value: model.binding(\.role))
            SettingsRow(title: "Language") { Button("Open System Settings") { openSystem("Localization-Settings.extension") }.buttonStyle(.outline(height: 30)) }
        }
        SettingsGroup(title: "Appearance") {
            SegmentRow(title: "Look", options: AppearanceChoice.allCases.map { ($0, $0.label) }, value: model.binding(\.appearance))
            MenuRow(title: "Scene", detail: "The islands behind the window", options: SceneChoice.allCases.map { ($0, $0.label) }, value: model.binding(\.scene))
            WallpaperRow()
            MenuRow(title: "Live colour", detail: "Marks what is live or chosen", options: LiveColourChoice.allCases.map { ($0, $0.label) }, value: model.binding(\.liveColour))
        }
        SettingsGroup(title: "Shortcuts") {
            SettingsRow(title: "Productive Mode") {
                HStack(spacing: 5) {
                    key("⌃"); key("⌥")
                    Picker("Letter", selection: model.binding(\.hotkeyLetter)) { ForEach(GlobalHotKey.letters.filter { !["B", "H", model.settings.commandLetter].contains($0) }, id: \.self) { Text($0).tag($0) } }.labelsHidden().fixedSize()
                }
            }
            SettingsRow(title: "Talk to the character") {
                HStack(spacing: 5) {
                    key("⌃"); key("⌥")
                    Picker("Letter", selection: model.binding(\.commandLetter)) { ForEach(GlobalHotKey.letters.filter { !["B", "H", model.settings.hotkeyLetter].contains($0) }, id: \.self) { Text($0).tag($0) } }.labelsHidden().fixedSize()
                }
            }
            SettingsRow(title: "Start a block") { keys("B") }
            SettingsRow(title: "Hide the character for an hour") { keys("H") }
            SettingsRow(title: "Press the first button of a reminder") { keys("↩") }
        }
    }
    private func keys(_ last: String) -> some View { HStack(spacing: 5) { key("⌃"); key("⌥"); key(last) }.accessibilityElement(children: .combine) }
    private func key(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(FB.Ink.paperRaised)).overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(FB.Ink.edge))
    }
}

// MARK: - Budget

private struct BudgetTab: View {
    @Environment(AppModel.self) private var model
    @State private var editIdle = false
    var body: some View {
        SettingsGroup(title: "Distraction budget") {
            slider("Weekdays", \.weekdayBudgetMin)
            slider("Weekends", \.weekendBudgetMin)
            SegmentRow(title: "Counts", detail: "Time outside work hours is shown, but doesn’t use the budget", options: [(BudgetScope.workHours, "In work hours"), (.allDay, "All day")], value: model.binding(\.scope))
            MenuRow(title: "Starts again at", options: (0...8).map { ($0, String(format: "%02d:00", $0)) }, value: model.binding(\.dayStartHour))
            MenuRow(title: "Five more minutes", detail: "Extra minutes still count as distracting", options: (0...6).map { ($0, $0 == 0 ? "Never" : $0 == 1 ? "Once a day" : "\($0) times a day") }, value: model.binding(\.extensionsPerDay))
        }
        SettingsGroup(title: "Work hours") {
            SettingsRow(title: "Monday to Friday") { WorkHoursPickers() }
            SwitchRow(title: "Turn on Productive Mode in work hours", on: model.binding(\.modeInWorkHours))
            SwitchRow(title: "Record only in work hours", on: model.binding(\.trackingScheduleOnly))
        }
        SettingsGroup(title: "Time away") {
            MenuRow(title: "Pause when I’m idle for", options: [1, 2, 3, 5, 10, 15, 30].map { ($0, $0 == 1 ? "1 minute" : "\($0) minutes") }, value: model.binding(\.idleThresholdMin))
            MenuRow(title: "Ask what I was doing after", options: [5, 10, 15, 30, 60, 120].map { ($0, "\($0) minutes") }, value: model.binding(\.awayPromptMin))
            SettingsRow(title: "Count as active while idle", detail: idleApps) { Button("Edit…") { editIdle = true }.buttonStyle(.outline(height: 28)) }
        }
        .sheet(isPresented: $editIdle) { IdleAppsSheet() }
    }
    private var idleApps: String {
        let ids = model.settings.countWhileIdleBundleIDs
        guard !ids.isEmpty else { return "No apps" }
        return ids.count > 3 ? "\(ids.prefix(3).map { model.displayName(bundleID: $0) }.joined(separator: ", ")) and \(ids.count - 3) more" : ids.map { model.displayName(bundleID: $0) }.joined(separator: ", ")
    }
    private func slider(_ t: String, _ kp: WritableKeyPath<AppSettings, Int>) -> some View {
        SettingsRow(title: t) { InkSlider(value: model.binding(kp), range: 0...180, label: t); Text("\(model.settings[keyPath: kp]) min").fontWeight(.semibold).monospacedDigit().frame(width: 64, alignment: .trailing) }
    }
}

// MARK: - Reminders

private struct RemindersTab: View {
    @Environment(AppModel.self) private var model
    @State private var pro = false
    var body: some View {
        let budget = model.settings.weekdayBudgetMin
        SettingsGroup(title: "When the budget runs out") {
            ForEach(NudgeLevel.allCases) { l in
                RadioRow(title: l.label, detail: l.words, note: l.isPro && model.entitlements.status != .pro ? "Pro" : nil, on: model.effectiveLevel == l) {
                    if l.isPro && !model.isPro { pro = true } else { model.update { $0.nudgeLevel = l } }
                }
            }
        }
        .sheet(isPresented: $pro) { ProSheet(feature: .escalation) }
        SettingsGroup(title: "Along the way") {
            MenuRow(title: "Remind me when I drift, after", options: [0, 5, 15, 30, 60, 120].map { ($0, $0 == 0 ? "No wait" : $0 < 60 ? "\($0) seconds" : $0 == 60 ? "1 minute" : "2 minutes") }, value: model.binding(\.graceDelaySec))
            MenuRow(title: "Tone", options: TonePreset.allCases.map { ($0, $0.label) }, value: model.binding(\.tone))
            SwitchRow(title: "Halfway, \(budget / 2) minutes used", on: model.binding(\.notify50))
            SwitchRow(title: "Nearly there, \(budget * 8 / 10) minutes used", on: model.binding(\.notify80))
            SwitchRow(title: "Suggest a break after 90 minutes", on: model.binding(\.breakReminders))
            SwitchRow(title: "Suggest something on Today", detail: "A stretch, some water, a walk or the next task", on: model.binding(\.activityCorner))
            SwitchRow(title: "Tell me when the week is ready", on: model.binding(\.weeklyReview))
        }
        SettingsGroup(title: "Quiet") {
            SwitchRow(title: "Stay quiet in Do Not Disturb", on: model.binding(\.respectDND))
            if model.settings.respectDND && !model.focusStatusAuthorized {
                SettingsRow(title: "Focus status", detail: "macOS asks before Focus Budget may see it") { Button("Allow") { model.requestFocusStatus() }.buttonStyle(.outline(height: 30)) }
            }
            SwitchRow(title: "Stay quiet while I present", detail: "Keynote and PowerPoint in front",
                      on: Binding(get: { !model.settings.presentingBundleIDs.isEmpty }, set: { on in model.update { $0.presentingBundleIDs = on ? AppSettings().presentingBundleIDs : [] } }))
            Quiet("Blocks and meetings are always quiet.")
        }
    }
}

extension NudgeLevel {
    var words: String {
        switch self {
        case .gentle: "Tells you once"
        case .firm: "Comes back every 2 minutes while you’re on a distracting app"
        case .strict: "Hides the distracting app"
        }
    }
}

// MARK: - Crew

private struct CrewTab: View {
    @Environment(AppModel.self) private var model
    @State private var making = false
    @State private var pro = false
    @State private var confirmReset = false

    var body: some View {
        let s = model.settings
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(CrewMember.allCases) { m in
                    let on = s.crewOn && s.crewLook.member == m, size: CGFloat = on ? CGFloat(s.crewSize) : 128
                    Button { model.chooseCrew(m) } label: {
                        CrewView(act: .gesture(on ? .wave : .stand), look: on ? nil : m.look, still: !on).frame(width: size, height: size).frame(width: max(74, size * 0.55)).opacity(on ? 1 : 0.55)
                    }
                    .buttonStyle(.plain).accessibilityLabel(m.name).accessibilityAddTraits(on ? .isSelected : [])
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.crewOn ? s.crewLook.name : "No character").font(.system(size: 20, weight: .semibold))
                    if s.crewOn {
                        Button("Change the look") { making = true }.buttonStyle(.inkLink)
                        Button("No character") { model.update { $0.crewOn = false } }.buttonStyle(.quietLink)
                    } else { Text("Pick one to bring it back.").foregroundStyle(FB.Ink.ink2) }
                }
                .padding(.bottom, 14)
                Spacer(minLength: 0)
            }
            // As tall as the largest size, so the slider below stays under the pointer.
            .frame(height: CGFloat(AppSettings.crewSizes.upperBound), alignment: .bottom)
            Rectangle().fill(FB.Ink.ink).frame(height: 1.6)
        }
        .sheet(isPresented: $making) { MakeCharacterView { making = false } }
        .sheet(isPresented: $pro) { ProSheet(feature: .playfulLayer) }
        SettingsGroup(title: "On the desktop") {
            SwitchRow(title: "Keep \(s.crewLook.name) on screen", detail: "Click \(s.crewLook.name) or press ⌃⌥\(s.commandLetter) and say what to do",
                      on: Binding(get: { s.crewRange.staysOnScreen }, set: { on in model.update { $0.crewRange = on ? .perch : .errands } }))
            if s.crewRange.staysOnScreen {
                SegmentRow(title: "When nothing is happening", detail: model.isPro ? nil : "Stroll is part of Pro", options: [(CrewRange.perch, "Stay put"), (.roam, "Stroll")], value: proOnly(\.crewRange) { $0 == .roam })
                SwitchRow(title: "Over full-screen apps", on: model.binding(\.crewOverFullScreen))
            } else {
                SegmentRow(title: "Comes out", options: [(CrewRange.errands, "Only for reminders"), (.off, "Never")], value: model.binding(\.crewRange))
            }
            SettingsRow(title: "Size", detail: "\(s.crewLook.name) is shown above at this size") {
                InkSlider(value: model.binding(\.crewSize), range: AppSettings.crewSizes, step: 4, label: "Size", unit: "points")
                Text("\(s.crewSize) pt").fontWeight(.semibold).monospacedDigit().frame(width: 64, alignment: .trailing)
            }
            SegmentRow(title: "Temperament", detail: model.isPro ? nil : "Part of Pro", options: Temperament.allCases.map { ($0, $0.label) }, value: proOnly(\.temperament) { $0 != .calm })
        }
        .disabled(!s.crewOn).opacity(s.crewOn ? 1 : 0.5)
        SettingsGroup(title: "What \(s.crewLook.name) reminds you about") {
            topics("Budget and drifting", [.drift, .budget])
            topics("Meetings", [.meetings])
            topics("Tasks and blocks", [.tasks, .blocks])
            topics("Breaks", [.breaks])
            Quiet("What you switch off here still reaches you as a card or a notification.")
        }
        .disabled(!s.crewOn).opacity(s.crewOn ? 1 : 0.5)
        SettingsGroup(title: "Coins and the Journey") {
            SwitchRow(title: "Earn coins and walk the Journey", detail: "Only real work and breaks count. Coins only change how things look. Part of Pro",
                      on: Binding(get: { model.playfulOn }, set: { on in
                          if on { pro = !model.turnOnJourney() } else { model.update { $0.playfulEnabled = false } }
                      }))
            if model.playfulOn {
                SwitchRow(title: "Tell me when a chest is ready", on: model.binding(\.rewardNotifications))
                SettingsRow(title: "Start over", detail: "Coins, things, badges and the walk") { Button("Reset…") { confirmReset = true }.buttonStyle(.outline(height: 30)) }
            }
        }
        .confirmationDialog("Start the Journey over?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { model.resetPlayful() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Coins, things, badges and the walk go back to the start. Your history stays.") }
    }

    private func proOnly<T>(_ kp: WritableKeyPath<AppSettings, T>, _ needs: @escaping (T) -> Bool) -> Binding<T> {
        Binding(get: { model.settings[keyPath: kp] }, set: { v in if needs(v) && !model.isPro { pro = true } else { model.update { $0[keyPath: kp] = v } } })
    }
    private func topics(_ title: String, _ list: [CrewTopic]) -> some View {
        SwitchRow(title: title, on: Binding(get: { list.allSatisfy(model.settings.crewTopics.contains) },
                                            set: { on in model.update { s in s.crewTopics.removeAll(where: list.contains); if on { s.crewTopics += list } } }))
    }
}

// MARK: - Privacy

private struct PrivacyTab: View {
    @Environment(AppModel.self) private var model
    @State private var notifications: UNAuthorizationStatus = .notDetermined
    @State private var pro: ProFeature?
    @State private var showExcluded = false
    @State private var showRules = false
    @State private var showDelete = false
    @State private var showExport = false
    @State private var exportDone: String?

    var body: some View {
        let s = model.settings
        Text("Everything stays on this Mac.").font(.system(size: 22, weight: .semibold))
        SettingsGroup(title: "What it may see") {
            SettingsRow(title: "Apps you use", detail: s.neverStoreAppDetail ? "Only the category is kept" : "Name and time only") { Text("Always on").foregroundStyle(FB.Ink.ink2) }
            SwitchRow(title: "Websites", detail: model.browserAccessDenied ? "A browser said no. Allow it under Automation in System Settings" : "The site, never the page. Each browser asks once",
                      on: Binding(get: { s.websiteTracking && model.isPro }, set: { on in
                          if on && !model.isPro && model.entitlements.status != .free { pro = .websiteTracking; return }
                          if on { model.startTrial() }
                          model.update { $0.websiteTracking = on }
                      }))
            planRow("Calendar", on: s.calendarEnabled, access: model.calendarAccess, calendar: true)
            planRow("Reminders", on: s.remindersEnabled, access: model.remindersAccess, calendar: false)
            SettingsRow(title: "Notifications", detail: notifications == .authorized || notifications == .provisional ? "On" : notifications == .denied ? "Off in System Settings" : "Not asked yet") {
                if notifications == .notDetermined { Button("Allow") { Task { _ = await model.notifier.requestAuthorization(); notifications = await model.notifier.status() } }.buttonStyle(.outline(height: 30)) }
                else { Button("Open System Settings") { openSystem("Notifications-Settings.extension") }.buttonStyle(.outline(height: 30)) }
            }
        }
        .task { notifications = await model.notifier.status() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { notifications = await model.notifier.status() } }
        .sheet(item: $pro) { ProSheet(feature: $0) }
        if model.isPro, s.calendarEnabled || s.remindersEnabled { PlanSettings() }
        SettingsGroup(title: "What it keeps") {
            MenuRow(title: "Detailed history", detail: "Daily totals are kept for good", options: [(30, "30 days"), (90, "90 days"), (365, "1 year"), (0, "For good")], value: model.binding(\.retentionDays))
            SwitchRow(title: "Keep only categories", detail: "Leaves out which app or site it was", on: Binding(get: { s.neverStoreAppDetail }, set: { on in model.update { $0.neverStoreAppDetail = on; $0.neverStoreHosts = on } }))
            SettingsRow(title: "Never record these") { Button(excludedCount) { showExcluded = true }.buttonStyle(.outline(height: 30)) }
            SettingsRow(title: "Your own sorting") { Button(model.rules.count == 1 ? "1 rule" : "\(model.rules.count) rules") { showRules = true }.buttonStyle(.outline(height: 30)) }
        }
        .sheet(isPresented: $showExcluded) { ExcludedSheet() }
        .sheet(isPresented: $showRules) { RulesSheet() }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Export my data…") { showExport = true }.buttonStyle(.outline)
                Spacer()
                Button("Delete data…") { showDelete = true }.buttonStyle(.outline)
            }
            if let exportDone { Text(exportDone).foregroundStyle(FB.Ink.ink2) }
        }
        .sheet(isPresented: $showDelete) { DeleteSheet() }
        .sheet(isPresented: $showExport) { ExportSheet { exportDone = $0 } }
    }

    private var excludedCount: String { let n = model.settings.excludedBundleIDs.count + model.settings.excludedHosts.count; return n == 0 ? "None yet" : n == 1 ? "1 item" : "\(n) items" }

    private func planRow(_ name: String, on: Bool, access: PlanService.Access, calendar: Bool) -> some View {
        SwitchRow(title: name, detail: access == .denied && !model.demo ? "Off in System Settings" : on && access == .notDetermined && !model.demo ? "macOS needs your permission again" : "Read-only. Titles are never stored",
                  // On only when it can really read them.
                  on: Binding(get: { on && model.isPro && (access == .granted || model.demo) }, set: { want in
                      if !want { calendar ? model.disconnectCalendar() : model.disconnectReminders(); return }
                      if !model.isPro && model.entitlements.status != .free { pro = .todayPlan; return }
                      if access == .denied { PlanService.openPrivacySettings(calendar: calendar); return }
                      Task { calendar ? await model.connectCalendar() : await model.connectReminders() }
                  }))
    }
}

/// What leaves the app and for which days (spec S11).
struct ExportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var everything = true
    @State private var from = Calendar.current.date(byAdding: .day, value: -30, to: Date())!
    @State private var to = Date()
    @State private var activities = true
    var say: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Export").font(.system(size: 17, weight: .semibold)).padding(.bottom, 8)
            SegmentRow(title: "Days", options: [(true, "Everything"), (false, "Choose days")], value: $everything)
            if !everything {
                SettingsRow(title: "From") { DatePicker("From", selection: $from, displayedComponents: .date).labelsHidden() }
                SettingsRow(title: "To") { DatePicker("To", selection: $to, displayedComponents: .date).labelsHidden() }
            }
            SwitchRow(title: "Include every activity", detail: activities ? "Which app or site, and when" : "Daily totals only", on: $activities)
            Quiet("Saves CSV and JSON files to a folder you choose. Nothing is uploaded.")
            HStack { Spacer(); Button("Cancel") { dismiss() }.buttonStyle(.outline).keyboardShortcut(.cancelAction); Button("Choose a folder…") { export() }.buttonStyle(.ink).disabled(!everything && from > to) }.padding(.top, 20)
        }
        .padding(24).frame(width: 440).background(FB.Ink.paper)
    }

    private func export() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Export here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Noon is always inside the day it names, whenever the day starts.
        func noon(_ d: Date) -> Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d }
        let cal = model.dayCal, a = noon(from), b = noon(to), store = model.store, activities = activities
        let start = everything ? .distantPast : cal.interval(containing: a).start, end = everything ? .distantFuture : cal.interval(containing: b).end
        let days = everything ? nil : cal.dayKey(for: a)...cal.dayKey(for: b)
        say("Exporting…")
        dismiss()
        Task {
            do {
                try await model.runJob { try AppModel.export(store, to: url, from: start, to: end, days: days, includeActivities: activities) }
                say("Exported to \(url.lastPathComponent).")
            } catch { say("Export failed: \(error.localizedDescription) Nothing is lost.") }
        }
    }
}

private struct PlanSettings: View {
    @Environment(AppModel.self) private var model
    @State private var keyword = ""
    @State private var template = "gym"
    var body: some View {
        let s = model.settings
        if s.calendarEnabled {
            SettingsGroup(title: "Calendar") {
                let cals = model.demo ? [PlanService.Source(id: "demo-work", title: "Work", account: "iCloud"), .init(id: "demo-personal", title: "Personal", account: "iCloud")] : model.planService.calendars()
                ForEach(cals) { c in member(c, \.calendarIDs) }
                MenuRow(title: "Shortest focus window", options: [20, 30, 45, 60, 90, 120].map { ($0, "\($0) minutes") }, value: model.binding(\.windowMinLenMin))
                MenuRow(title: "Room around meetings", options: [0, 5, 10, 15, 20].map { ($0, $0 == 0 ? "None" : "\($0) minutes") }, value: model.binding(\.bufferMin))
                SwitchRow(title: "Turn on Productive Mode in a protected window", on: model.binding(\.autoProductiveMode))
                SwitchRow(title: "Tentative events count as busy", on: model.binding(\.treatTentativeAsBusy))
                SwitchRow(title: "A smaller budget on days full of meetings", detail: "Never below half", on: model.binding(\.meetingAwareBudget))
            }
            SettingsGroup(title: "Events that start a block") {
                ForEach(model.calendarRules) { r in
                    SettingsRow(title: "“\(r.keyword)” starts \(model.templates.first { $0.id == r.templateID }?.name ?? "a block")") { Button("Remove") { removeRule(r) }.buttonStyle(.quietLink) }
                }
                HStack {
                    TextField("A word in the title, such as Gym", text: $keyword).textFieldStyle(.roundedBorder)
                    Picker("Block", selection: $template) { ForEach(model.templates) { Text($0.name).tag($0.id) } }.labelsHidden().fixedSize()
                    Button("Add") { addRule() }.buttonStyle(.outline(height: 28)).disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty)
                }.padding(.top, 10)
                Quiet("Only the word is kept, never the event title.")
            }
        }
        if s.remindersEnabled {
            SettingsGroup(title: "Reminders") {
                let lists = model.demo ? [PlanService.Source(id: "demo-list", title: "Work", account: "iCloud")] : model.planService.reminderLists()
                ForEach(lists) { l in member(l, \.listIDs) }
                SwitchRow(title: "Let me mark a task done", detail: "The one thing Focus Budget can change in Reminders", on: model.binding(\.markDoneEnabled))
            }
        }
    }
    private func member(_ c: PlanService.Source, _ kp: WritableKeyPath<AppSettings, [String]>) -> some View {
        SwitchRow(title: c.title, detail: c.account, on: Binding(get: { model.settings[keyPath: kp].contains(c.id) }, set: { on in model.update { $0[keyPath: kp].removeAll { $0 == c.id }; if on { $0[keyPath: kp].append(c.id) } } }))
    }
    private func addRule() {
        let k = keyword.trimmingCharacters(in: .whitespaces)
        try? model.store.saveCalendarRules(model.calendarRules + [CalendarRule(keyword: k, templateID: template)])
        model.reloadCalendarRules(); keyword = ""
    }
    private func removeRule(_ r: CalendarRule) {
        try? model.store.saveCalendarRules(model.calendarRules.filter { $0.id != r.id }); model.reloadCalendarRules()
    }
}


private struct ExcludedSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var host = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Never record these").font(.system(size: 17, weight: .semibold))
            Text("A password manager or your bank, for example. You can also exclude an app from its menu in Apps & Sites.").foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.settings.excludedBundleIDs, id: \.self) { b in SettingsRow(title: model.displayName(bundleID: b)) { Button("Remove") { model.update { $0.excludedBundleIDs.removeAll { $0 == b } } }.buttonStyle(.quietLink) } }
                    ForEach(model.settings.excludedHosts, id: \.self) { h in SettingsRow(title: h) { Button("Remove") { model.update { $0.excludedHosts.removeAll { $0 == h } } }.buttonStyle(.quietLink) } }
                }
            }.frame(height: 180)
            HStack {
                TextField("Site, such as bank.example", text: $host).textFieldStyle(.roundedBorder)
                Button("Add site") { let h = host.trimmingCharacters(in: .whitespaces).lowercased(); if !h.isEmpty { model.update { if !$0.excludedHosts.contains(h) { $0.excludedHosts.append(h) } }; host = "" } }.buttonStyle(.outline(height: 28))
            }
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 440).background(FB.Ink.paper)
    }
}

/// Watching a video or sitting in a call is not being away (spec T2).
struct IdleAppsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Count as active while idle").font(.system(size: 17, weight: .semibold))
            Text("Time in these apps goes on counting when you don’t touch the keyboard or mouse. Good for video players, calls and presentations.").foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.settings.countWhileIdleBundleIDs, id: \.self) { b in
                        SettingsRow(title: model.displayName(bundleID: b)) { Button("Remove") { model.update { $0.countWhileIdleBundleIDs.removeAll { $0 == b } } }.buttonStyle(.quietLink) }
                    }
                }
            }.frame(height: 240)
            if let problem { Text(problem).foregroundStyle(FB.Ink.ink2) }
            HStack {
                Button("Add an app…") { add() }.buttonStyle(.outline)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 440).background(FB.Ink.paper)
    }
    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]; panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications"); panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        problem = ids.count < panel.urls.count ? "One of those has no app identifier, so it can’t be added." : nil
        model.update { s in for id in ids where !s.countWhileIdleBundleIDs.contains(id) { s.countWhileIdleBundleIDs.append(id) } }
    }
}

private struct RulesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var host = ""
    @State private var category = ActivityCategory.productive
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your own sorting").font(.system(size: 17, weight: .semibold))
            if model.rules.isEmpty { Text("Categories you change are listed here.").foregroundStyle(FB.Ink.ink2) }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.rules) { r in
                        SettingsRow(title: r.kind == .app ? model.displayName(bundleID: r.pattern) : r.pattern, detail: r.category.label) { Button("Remove") { model.removeRule(r) }.buttonStyle(.quietLink) }
                    }
                }
            }.frame(height: 220)
            HStack {
                TextField("Site", text: $host).textFieldStyle(.roundedBorder)
                Picker("Category", selection: $category) { ForEach([ActivityCategory.productive, .neutral, .distracting]) { Text($0.label).tag($0) } }.labelsHidden().fixedSize()
                Button("Add") { let h = host.trimmingCharacters(in: .whitespaces).lowercased(); if !h.isEmpty { model.setRule(ClassificationRule(kind: .host, pattern: h, category: category), applyToHistory: false); host = "" } }.buttonStyle(.outline(height: 28))
            }
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 440).background(FB.Ink.paper)
    }
}

private struct DeleteSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var from = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    @State private var to = Date()
    @State private var asking: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Delete data").font(.system(size: 17, weight: .semibold))
            DatePicker("From", selection: $from, displayedComponents: .date)
            DatePicker("To", selection: $to, displayedComponents: .date)
            Text("Coins and things are not removed.").foregroundStyle(FB.Ink.ink2)
            HStack {
                Button("Delete everything…") { asking = true }.buttonStyle(.outline)
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.outline).keyboardShortcut(.cancelAction)
                Button("Delete these days…") { asking = false }.buttonStyle(.ink).disabled(from > to)
            }.padding(.top, 8)
        }
        .padding(24).frame(width: 460).background(FB.Ink.paper)
        .confirmationDialog(asking == true ? "Delete everything?" : "Delete these days?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if asking == true { model.deleteAllData() } else { model.deleteData(from: Calendar.current.startOfDay(for: from), to: Calendar.current.startOfDay(for: to).addingTimeInterval(86_400)) }
                dismiss()
            }
            Button("Cancel", role: .cancel) { asking = nil }
        } message: { Text(asking == true ? "Every recorded activity, block and total goes. It cannot be undone." : "What was recorded on those days goes. It cannot be undone.") }
    }
}

// MARK: - Licence

private struct LicenceTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let e = model.entitlements
        VStack(alignment: .leading, spacing: 20) {
            switch e.status {
            case .trial(let d):
                Hero(number: "\(d)", title: d == 1 ? "day left" : "days left", detail: "in your Pro trial", size: 72)
                Text("When it ends, Pro features switch off. Your history, rules and settings stay, and come back if you buy Pro.").font(.system(size: 15)).frame(maxWidth: 440, alignment: .leading)
            case .free: Text("You have the free app.").font(.system(size: 22, weight: .semibold))
            case .trialEnded:
                Text("Your Pro trial has ended.").font(.system(size: 22, weight: .semibold))
                Text("Your history, rules and settings are all still here.").font(.system(size: 15))
            case .pro: Text("Pro is unlocked on this Mac.").font(.system(size: 22, weight: .semibold))
            }
            HStack(spacing: 10) {
                if e.status == .free { Button("Try Pro for 14 days") { model.startTrial() }.buttonStyle(.ink(height: 36)) }
                if e.status != .pro { if e.status == .free { Button("Unlock Pro") { Task { await e.buy() } }.buttonStyle(.outline(height: 36)) } else { Button("Unlock Pro") { Task { await e.buy() } }.buttonStyle(.ink(height: 36)) } }
                Button("Restore purchases") { Task { await e.restore() } }.buttonStyle(.outline(height: 36))
            }
            if let m = e.purchaseMessage { Text(m).foregroundStyle(FB.Ink.ink2) }
        }
        SettingsGroup(title: "Always free") {
            ForEach(["Tracking, one daily budget and gentle reminders", "Today, Week and every day’s detail", "Custom blocks", "One character on your desktop", "Exporting and deleting your data"], id: \.self) { SettingsRow(title: $0) { EmptyView() } }
        }
        Text("One purchase\(e.displayPrice.map { ", \($0)" } ?? ""), no account, no subscription.").foregroundStyle(FB.Ink.ink2)
    }
}
