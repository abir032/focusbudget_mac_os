import SwiftUI
import FBCore

/// Our sheet before the system purchase sheet (UI guideline 9.9). A plain list, no cards, no badges, no "best value".
struct ProSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var feature: ProFeature?

    var body: some View {
        let e = model.entitlements
        VStack(alignment: .leading, spacing: 16) {
            Text(feature?.title ?? "Focus Budget Pro").font(.title2.weight(.semibold))
            if let feature { Text(feature.blurb).foregroundStyle(.secondary) }
            VStack(alignment: .leading, spacing: 6) {
                Text("Pro includes").fontWeight(.semibold)
                ForEach(ProFeature.shipped) { f in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "checkmark").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                        Text(f.title)
                    }
                }
            }
            switch e.status {
            case .free:
                Text("The 14-day trial starts when you press the button below. Everything you record stays on your Mac.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            case .trial(let d):
                Text("Pro trial, \(d) \(d == 1 ? "day" : "days") left.").foregroundStyle(.secondary)
            case .trialEnded:
                Text("Pro trial ended. Your data and settings are kept.").foregroundStyle(.secondary)
            case .pro:
                Text("Pro is unlocked on this Mac.").foregroundStyle(.secondary)
            }
            if let m = e.purchaseMessage { Text(m).font(.callout).foregroundStyle(.secondary) }
            HStack {
                Button("Not now") { dismiss() }
                Spacer()
                if e.status == .free {
                    Button("Try Pro free for 14 days") { model.startTrial(); dismiss() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                } else if e.status != .pro {
                    Button("Unlock Pro") { Task { await e.buy() } }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24).frame(width: 420)
    }
}

/// Sidebar footer: one quiet text block (guideline 9.9). Nothing shows for free users who never started a trial.
struct TrialFooter: View {
    @Environment(AppModel.self) private var model
    @State private var showSheet = false

    var body: some View {
        let e = model.entitlements
        Group {
            switch e.status {
            case .trial(let d):
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pro trial").fontWeight(.medium)
                    Text("\(d) \(d == 1 ? "day" : "days") left").foregroundStyle(.secondary)
                    Button("Unlock Pro") { showSheet = true }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Pro trial, \(d) \(d == 1 ? "day" : "days") left")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { showSheet = true }
            case .trialEnded:
                if !e.trial.endedNoticeShown || true {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pro trial ended. Your data and settings are kept.").foregroundStyle(.secondary)
                        Button("Unlock Pro") { showSheet = true }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
                    }
                }
            default:
                EmptyView()
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.bottom, 8)
        .sheet(isPresented: $showSheet) { ProSheet(feature: nil) }
    }
}

/// A locked control keeps its place, dimmed, with a lock and one sentence (guideline 9.9).
struct ProGated<Content: View>: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @ViewBuilder var content: Content
    @State private var showSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content.disabled(!model.isPro).opacity(model.isPro ? 1 : 0.55)
            ProLockNote(feature: feature, showSheet: $showSheet)
        }
        .sheet(isPresented: $showSheet) { ProSheet(feature: feature) }
    }
}
