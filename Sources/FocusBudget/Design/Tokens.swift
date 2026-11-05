import SwiftUI
import AppKit
import FBCore

// Design tokens from docs/design-package/03-ui/design-tokens (UI guideline section 5).
// Data colours are fixed per entity and never reused for status or decoration.

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static func fb(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(dark) : NSColor(light)
        })
    }
}

enum FB {
    enum Data {
        static let productive  = Color.fb(light: Color(hex: 0x2A78D6), dark: Color(hex: 0x3987E5))
        static let distracting = Color.fb(light: Color(hex: 0xEB6834), dark: Color(hex: 0xD95926))
        static let offline     = Color.fb(light: Color(hex: 0x1BAF7A), dark: Color(hex: 0x199E70)) // always labelled: 2.82:1 on white
        static let neutral     = Color.fb(light: Color(hex: 0x6E6E73, opacity: 0.35), dark: Color(hex: 0xA1A1A6, opacity: 0.38))

        static func color(_ c: ActivityCategory) -> Color {
            switch c {
            case .productive: productive
            case .distracting: distracting
            case .offline: offline
            case .neutral: neutral
            }
        }
    }

    enum Status {
        static let warning  = Color(hex: 0xFAB219)
        static let warningText = Color.fb(light: Color(hex: 0x8A5A00), dark: Color(hex: 0xFAB219))
        static let exceeded = Color(hex: 0xD03B3B)
        static let paused   = Color.secondary

        static func color(_ l: BudgetLevel) -> Color {
            switch l {
            case .healthy: Data.productive
            case .warning: warning
            case .exceeded: exceeded
            }
        }
        static func symbol(_ l: BudgetLevel) -> String {
            switch l {
            case .healthy: "checkmark.circle"
            case .warning: "exclamationmark.triangle"
            case .exceeded: "exclamationmark.triangle.fill"
            }
        }
    }

    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24
    }

    enum Radius {
        static let card: CGFloat = 16
        static let floatingPanel: CGFloat = 20
    }

    /// Neutral gray for calendar events and tracks. Never a data colour.
    static let track = Color.primary.opacity(0.10)
    static let eventGray = Color.fb(light: Color(hex: 0x5F5F64, opacity: 0.55), dark: Color(hex: 0xA1A1A6, opacity: 0.45))
    static let hairline = Color.primary.opacity(0.10)
}

extension Font {
    static func hero(_ size: CGFloat = 56) -> Font { .system(size: size, weight: .semibold).monospacedDigit() }
}

extension AccentChoice {
    var color: Color? {
        switch self {
        case .system: nil
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .graphite: Color(nsColor: .systemGray)
        }
    }
}
