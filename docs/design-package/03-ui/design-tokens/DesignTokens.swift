import SwiftUI

// Focus Budget design tokens. Values match ui-design-guidelines.md section 5.
// In the real project define these in the asset catalog with Any/Dark (and High Contrast) variants
// and keep this file as thin named accessors. Do not hard-code hex in views.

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
        static let offline     = Color.fb(light: Color(hex: 0x1BAF7A), dark: Color(hex: 0x199E70)) // label it, 2.82:1 on white
        static let neutral     = Color.fb(light: Color(hex: 0x6E6E73, opacity: 0.35), dark: Color(hex: 0xA1A1A6, opacity: 0.38))
    }
    enum Status {
        static let warning  = Color(hex: 0xFAB219)
        static let exceeded = Color(hex: 0xD03B3B)
    }
    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24
    }
    enum Radius {
        static let card: CGFloat = 16
        static let floatingPanel: CGFloat = 20
    }
}
