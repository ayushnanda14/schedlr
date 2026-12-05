import SwiftUI
import UIKit

enum AnchorColor {
    // Light green identity on quiet, faintly green neutrals. See docs/design-system.md.
    // Contrast (WCAG): every text token is at least 4.5:1 on background and surface,
    // in light and dark. `accent` is a fill only: never text, never the sole signal.
    private enum Hex {
        static let background: (UInt32, UInt32) = (0xF5F7F3, 0x0D110E)
        static let surface: (UInt32, UInt32) = (0xFFFFFF, 0x161B17)
        static let surfaceMuted: (UInt32, UInt32) = (0xECF0E9, 0x1D231E)
        static let textPrimary: (UInt32, UInt32) = (0x1D2620, 0xE4EAE4)
        static let textSecondary: (UInt32, UInt32) = (0x5F6A61, 0x9AA59C)
        static let border: (UInt32, UInt32) = (0xDFE5DC, 0x283029)
        static let accent: (UInt32, UInt32) = (0xA6DD8F, 0x6FBF5E)
        static let accentStrong: (UInt32, UInt32) = (0x2E7A3C, 0x8FD67E)
        static let accentSoft: (UInt32, UInt32) = (0xE4F3DD, 0x1B2A1C)
        static let onAccent: (UInt32, UInt32) = (0x1D2620, 0x0F1E10)
        static let onAccentStrong: (UInt32, UInt32) = (0xFFFFFF, 0x0F1E10)
        static let attention: (UInt32, UInt32) = (0x9A5A0E, 0xE2A660)
        static let attentionSoft: (UInt32, UInt32) = (0xF6EAD6, 0x33281A)
        static let danger: (UInt32, UInt32) = (0xA83A30, 0xEE8F86)
    }

    static let background = adaptive(Hex.background)
    static let surface = adaptive(Hex.surface)
    static let surfaceMuted = adaptive(Hex.surfaceMuted)
    static let textPrimary = adaptive(Hex.textPrimary)
    static let textSecondary = adaptive(Hex.textSecondary)
    static let border = adaptive(Hex.border)
    /// Light green fill: progress, the Now marker, selected chips (with `onAccent` text).
    static let accent = adaptive(Hex.accent)
    /// Deep green for text, icons, tint and the primary button.
    static let accentStrong = adaptive(Hex.accentStrong)
    /// Faint green wash for selected rows and the Now card.
    static let accentSoft = adaptive(Hex.accentSoft)
    static let onAccent = adaptive(Hex.onAccent)
    static let onAccentStrong = adaptive(Hex.onAccentStrong)
    static let attention = adaptive(Hex.attention)
    static let attentionSoft = adaptive(Hex.attentionSoft)
    static let danger = adaptive(Hex.danger)

    static var uiBackground: UIColor { ui(Hex.background) }
    static var uiSurface: UIColor { ui(Hex.surface) }
    static var uiSurfaceMuted: UIColor { ui(Hex.surfaceMuted) }
    static var uiAccentStrong: UIColor { ui(Hex.accentStrong) }
    static var uiTextPrimary: UIColor { ui(Hex.textPrimary) }
    static var uiTextSecondary: UIColor { ui(Hex.textSecondary) }
    static var uiBorder: UIColor { ui(Hex.border) }

    private static func adaptive(_ pair: (light: UInt32, dark: UInt32)) -> Color {
        Color(uiColor: ui(pair))
    }

    private static func ui(_ pair: (light: UInt32, dark: UInt32)) -> UIColor {
        UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? pair.dark : pair.light)
        }
    }
}

enum AnchorRadius {
    static let chip: CGFloat = 8
    static let control: CGFloat = 12
    static let surface: CGFloat = 16
    static let hero: CGFloat = 20
}

enum AnchorSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
}

enum AnchorMotion {
    static func fade(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.2)
    }

    static func snappy(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86)
    }
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
