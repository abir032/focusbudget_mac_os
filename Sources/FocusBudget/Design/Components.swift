import SwiftUI
import AppKit
import FBCore

struct CategoryLabel: View {
    let category: ActivityCategory
    var body: some View { HStack(spacing: 8) { CategorySwatch(category: category); Text(category.label) }.accessibilityElement(children: .combine) }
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
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(FB.Ink.paperRaised)
                    .overlay(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).strokeBorder(FB.Ink.rule, lineWidth: 1))
                    .overlay(Text(monogram).font(.system(size: size * 0.55, weight: .semibold)).foregroundStyle(FB.Ink.ink))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var monogram: String {
        String(name.prefix(1)).uppercased()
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
                Image(systemName: "lock").font(.caption).foregroundStyle(FB.Ink.ink2).accessibilityHidden(true)
                Text("\(feature.blurb) This is part of Pro.").font(.callout).foregroundStyle(FB.Ink.ink2)
                Spacer()
                Button(model.entitlements.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { showSheet = true }
                    .buttonStyle(.outline)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
