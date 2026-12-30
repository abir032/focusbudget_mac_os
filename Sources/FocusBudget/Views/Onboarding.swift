import SwiftUI
import AppKit
import FBCore

/// First run (UI guideline 9.10): nine pages, one decision each. A permission is never asked for before its page has said why.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
    @State private var page: Int
    @State private var member = CrewMember.mina
    @State private var notifications: String?
    @State private var showVerify = false
    @State private var sentAway = false
    init(startPage: Int = 0) { _page = State(initialValue: startPage) }
    private let pages = 9

    var body: some View {
        Group {
            switch page {
            case 7: choose
            case 8: ready
            default:
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) { VStack(alignment: .leading, spacing: 0) { content }.fixedSize(horizontal: false, vertical: true).frame(maxHeight: .infinity, alignment: .topLeading); footer }
                        .padding(.leading, 53).padding(.trailing, 27).padding(.top, 66).padding(.bottom, 28)
                    CrewStage(act: .gesture(guest.1), look: guest.0.look, figure: 356, pierWidth: 236, pierHeight: 78, pierShows: 72, radius: FB.Radius.sheet, focus: CGPoint(x: 0.42, y: 0.5)).frame(width: 254).padding(10)
                }
            }
        }
        .font(.system(size: 14)).foregroundStyle(FB.Ink.ink)
        .frame(width: 720, height: 630).background(FB.Ink.paper).ignoresSafeArea()
        .sheet(isPresented: $showVerify) { VerifySheet() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Allowed in System Settings after a no.
            Task { if notifications != nil, await model.notifier.status() == .authorized { notifications = "On" } }
        }
        .onAppear { if model.settings.crewOn { member = model.settings.crewLook.member } }
    }

    /// The four take turns, so nobody is presented as the default.
    private var guest: (CrewMember, CrewGesture) {
        [(.mina, .holdUp), (.arif, .wave), (.mina, .holdUp), (.jo, .tapCapsule), (.noor, .stamp), (.arif, .card), (.jo, .tapWrist)][min(page, 6)]
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if page == 0 { Button("Check it yourself") { showVerify = true }.buttonStyle(.inkLink) } else { back }
            Spacer()
            count
            Button(page == 6 && !model.settings.calendarEnabled && !model.settings.remindersEnabled ? "Skip" : "Continue") { page += 1 }.buttonStyle(.ink(height: 42)).keyboardShortcut(.defaultAction)
        }
    }
    private var back: some View { Button("Back") { page -= 1 }.buttonStyle(.inkLink) }
    private var count: some View { Text("\(page + 1) of \(pages)").foregroundStyle(FB.Ink.ink2) }

    private func title(_ t: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t).font(.system(size: 27, weight: .semibold)).tracking(-0.4).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text(sub).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 20)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case 0:
            title("Nothing leaves\nyour Mac.", "Focus Budget keeps count of where your time goes, on this Mac only.")
            Hairline()
            fact("It records", "The app you’re in, and the website if you allow it.")
            fact("It never reads", "Window titles, pages, keystrokes or your screen.")
            fact("No account", "No sign-up and no server. Delete it all any time.")
        case 1:
            title("What do you do?", "This sorts your apps for you. You can change any of them later.")
            Hairline()
            ForEach(Role.allCases) { r in RadioRow(title: r.label, detail: r.blurb, on: model.settings.role == r) { model.update { $0.role = r } } }
        case 2:
            title("How much distraction\nis all right?", "Everyone needs some. An hour a day is a good place to start.")
            let m = model.settings.weekdayBudgetMin
            Hero(number: "\(m)", title: "minutes a day", detail: model.settings.scope == .workHours ? "in work hours" : "all day", size: 76)
            GeometryReader { g in
                Tape(value: Double(m), scale: TapeScale(max: 120, minor: 10, major: 30), label: "\(m) minutes a day").contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in let n = min(120, max(5, Int(((v.location.x - 6) / (g.size.width - 12) * 24).rounded()) * 5)); model.update { $0.weekdayBudgetMin = n } })
            }
            .frame(height: 50).padding(.top, 18).padding(.bottom, 8)
            .accessibilityElement().accessibilityLabel("Minutes a day").accessibilityValue("\(m)").accessibilityAdjustableAction { d in model.update { $0.weekdayBudgetMin = min(120, max(5, m + (d == .increment ? 5 : -5))) } }
            Hairline()
            SettingsRow(title: "Work hours") { WorkHoursPickers() }
            MenuRow(title: "Weekends", options: [0, 30, 60, 90, 120, 180, 240].map { ($0, "\($0) minutes") }, value: model.binding(\.weekendBudgetMin))
        case 3:
            title("How should we\ntell you?", "This is for when the budget is used up. Gentle suits most people.")
            Hairline()
            ForEach(NudgeLevel.allCases) { l in RadioRow(title: l.label, detail: l.words + (l.isPro ? ". Part of Pro" : ""), on: model.settings.nudgeLevel == l) { if l.isPro { model.startTrial() }; model.update { $0.nudgeLevel = l } } }
        case 4:
            title("Did we get these right?", "Ten common ones. Change any that look wrong.")
            Hairline()
            ForEach(DefaultClassification.onboardingSuggestions, id: \.bundleID) { app in
                let now = model.classifier.classify(bundleID: app.bundleID, host: nil).category
                HStack(spacing: 10) {
                    CategorySwatch(category: now); Text(app.name); Spacer()
                    Menu(now.label) { ForEach([ActivityCategory.productive, .neutral, .distracting]) { c in Button(c.label) { model.setRule(ClassificationRule(kind: .app, pattern: app.bundleID, category: c), applyToHistory: false) } } }
                        .menuStyle(.button).buttonStyle(.plain).foregroundStyle(FB.Ink.ink2).fixedSize().accessibilityLabel("\(app.name), \(now.label)")
                }.frame(height: 33)
                Hairline()
            }
        case 5:
            title("Two things to allow", "Both are optional. macOS will ask you to confirm each one.")
            Hairline()
            SettingsRow(title: "Notifications", detail: notifications ?? "For meetings, blocks and your budget") {
                Button("Allow") { Task { notifications = await model.notifier.requestAuthorization() ? "On" : "Off. You can change this in System Settings" } }.buttonStyle(.outline(height: 34)).disabled(notifications != nil)
            }
            SettingsRow(title: "Websites", detail: "The site only, like youtube.com. Never the page. macOS asks once per browser. Part of Pro, and starts the 14-day trial") {
                Button(model.settings.websiteTracking ? "On" : "Allow") { model.startTrial(); model.update { $0.websiteTracking = true } }.buttonStyle(.outline(height: 34)).disabled(model.settings.websiteTracking)
            }
        default:
            title("Plan around\nyour day?", "Focus Budget can find free time between meetings. It only reads, and never stores a title.")
            Hairline()
            SettingsRow(title: "Calendar", detail: "For meetings and focus windows") { Button(model.settings.calendarEnabled ? "On" : "Connect") { Task { await model.connectCalendar() } }.buttonStyle(.outline(height: 34)).disabled(model.settings.calendarEnabled) }
            SettingsRow(title: "Reminders", detail: "To pick up to three for today") { Button(model.settings.remindersEnabled ? "On" : "Connect") { Task { await model.connectReminders() } }.buttonStyle(.outline(height: 34)).disabled(model.settings.remindersEnabled) }
            Quiet("You can do this later in Settings. It is part of Pro and starts the 14-day trial.")
        }
    }

    private func fact(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) { Text(a).fontWeight(.semibold); Text(b).foregroundStyle(FB.Ink.ink2) }.frame(height: 63)
            Hairline()
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who should keep you company?").font(.system(size: 27, weight: .semibold)).tracking(-0.4).padding(.leading, 53).padding(.top, 62)
            CrewLineUp(chosen: $member, figure: 272).clipShape(RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous)).padding(.horizontal, 10).padding(.top, 22)
            HStack(spacing: 0) {
                ForEach(CrewMember.allCases) { m in
                    Button { member = m } label: { Text(m.name).fontWeight(.semibold).foregroundStyle(member == m ? FB.Ink.paper : FB.Ink.ink).frame(width: 130, height: 32).background(Capsule().fill(member == m ? FB.Ink.ink : .clear)).contentShape(Capsule()) }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                }
            }
            .frame(width: 548).frame(maxWidth: .infinity).padding(.top, 10)
            // Offered once, and off unless it is chosen (spec CH14).
            SwitchRow(title: "Keep \(member.name) on screen", detail: "Off: only comes out for reminders",
                      on: Binding(get: { model.settings.crewRange.staysOnScreen }, set: { on in model.update { $0.crewRange = on ? .perch : .errands } }))
                .padding(.horizontal, 53).padding(.top, 8)
            HStack(spacing: 12) {
                back; Spacer(); count
                Button("No character") { model.update { $0.crewOn = false }; page += 1 }.buttonStyle(.outline(height: 40))
                Button("Choose \(member.name)") { model.chooseCrew(member); page += 1 }.buttonStyle(.ink(height: 40)).keyboardShortcut(.defaultAction)
            }
            .padding(.leading, 53).padding(.trailing, 44).padding(.top, 14).padding(.bottom, 24)
        }
    }

    private var ready: some View {
        let on = model.settings.crewOn
        return CrewStage(act: .gesture(sentAway ? .wave : .tapCapsule), figure: 322, x: 0.33, pierWidth: 340, pierHeight: 92, pierShows: 186, radius: 0, focus: CGPoint(x: 0.5, y: 0.5), showsCrew: on)
            .overlay(alignment: .topLeading) {
                let tag = PaperTag(message: CrewMessage(kind: .drift, lines: sentAway ? ["That’s all there is to it."] : ["This is how I’ll tell you.", "Try sending me away."],
                                                        buttons: sentAway ? [] : [.init("Back to work", .backToWork), .init("This is work", .thisIsWork)], made: model.now), pointsLeft: true) { _ in sentAway = true }
                if on { tag.offset(x: 332, y: 160) }
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) { Text("You’re ready.").font(.system(size: 21, weight: .semibold)); Text(on ? "\(model.settings.crewLook.name) is in your menu bar." : "Focus Budget is in your menu bar.") }
                    Spacer()
                    back; count
                    Button("Start") { finish() }.buttonStyle(.ink(height: 42)).keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal, 26).frame(height: 92).background(RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous).fill(FB.Ink.paper)).padding(9)
            }
    }

    private func finish() {
        model.update { $0.onboardingDone = true }
        dismissWindow(id: "onboarding")
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "dashboard")
    }
}

struct VerifySheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to verify this").font(.title3.weight(.semibold))
            Text("Open Activity Monitor, choose the Network tab and look for Focus Budget while you use your Mac. It sends no data about you. The app has no account and no analytics, and the Mac App Store build declares no network access at all.")
                .fixedSize(horizontal: false, vertical: true)
            Text("A network monitor such as Little Snitch shows the same thing.").foregroundStyle(FB.Ink.ink2)
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction) }
        }.padding(22).frame(width: 440)
    }
}

