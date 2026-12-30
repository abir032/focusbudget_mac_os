import SwiftUI
import FBCore

/// Our sheet before the system purchase sheet (UI guideline 9.9). A plain list, no cards, no badges, no "best value".
struct ProSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var feature: ProFeature?

    private static let lines = [("Websites", "See which sites take your time"), ("Firm and Strict reminders", "For days that need more than one nudge"), ("Month and weekly review", "The longer view"),
                                ("Today plan", "Your calendar and reminders beside your day"), ("Scheduled blocks and app caps", "Gym at 18:00, every Monday"), ("The whole crew", "Every outfit and temperament, coins and the Journey")]

    var body: some View {
        let e = model.entitlements
        VStack(alignment: .leading, spacing: 0) {
            Text("Focus Budget Pro").font(.system(size: 24, weight: .semibold))
            Text(e.status == .free ? "Free for 14 days, then pay once and keep it." : "Pay once and keep it. No account, no subscription.").font(.system(size: 14)).padding(.top, 8)
            Hairline().padding(.top, 20)
            ForEach(Self.lines, id: \.0) { l in
                VStack(alignment: .leading, spacing: 1) { Text(l.0).fontWeight(.semibold); Text(l.1).foregroundStyle(FB.Ink.ink2) }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                Hairline()
            }
            if let m = e.purchaseMessage { Text(m).padding(.top, 12) }
            HStack(spacing: 10) {
                Button("Restore purchases") { Task { await e.restore() } }.buttonStyle(.inkLink)
                Spacer()
                Button("Not now") { dismiss() }.buttonStyle(.outline(height: 34)).keyboardShortcut(.cancelAction)
                if e.status == .free { Button("Try it") { model.startTrial(); dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction) }
                else if e.status != .pro { Button("Continue") { Task { await e.buy() } }.buttonStyle(.ink).keyboardShortcut(.defaultAction) }
            }
            .padding(.top, 28)
            Text(e.status == .free ? "The trial needs no payment details." : "The App Store shows the price before you pay.").foregroundStyle(FB.Ink.ink2).padding(.top, 14)
        }
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink).padding(32).frame(width: 440).background(FB.Ink.paper)
    }
}

/// Sidebar footer: one quiet line in the last three days of the trial and after it (guideline 9.9).
struct TrialFooter: View {
    @Environment(AppModel.self) private var model
    @State private var showSheet = false

    private var words: String? {
        switch model.entitlements.status {
        case .trial(let d) where d <= 3: "\(d) \(d == 1 ? "day" : "days") of Pro left"
        case .trialEnded: "Pro trial ended"
        default: nil
        }
    }
    var body: some View {
        if let words {
            Button { showSheet = true } label: { Text(words).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2) }
                .buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 6).sheet(isPresented: $showSheet) { ProSheet() }
        }
    }
}
