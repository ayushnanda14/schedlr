import SwiftUI
import UIKit

enum AnchorColor {
    // Scandinavian–Japanese direction: a monochrome foundation (warm white / charcoal, ink
    // text) with a muted sage accent for indicators and meaningful marks only.
    // See docs/design-system.md. Every text token is at least 4.5:1 on background in both
    // modes; `accent` is at least 3:1 (non-text marks) and is never used for text.
    private enum Hex {
        static let background: (UInt32, UInt32) = (0xFAF9F6, 0x121312)
        static let surface: (UInt32, UInt32) = (0xFFFFFF, 0x1A1B1A)
        static let surfaceMuted: (UInt32, UInt32) = (0xF1F0EC, 0x222321)
        static let textPrimary: (UInt32, UInt32) = (0x1B1C1A, 0xECEBE6)
        static let textSecondary: (UInt32, UInt32) = (0x6A6A64, 0x9B9A93)
        static let border: (UInt32, UInt32) = (0xE4E2DC, 0x2A2B29)
        static let accent: (UInt32, UInt32) = (0x718A76, 0x71887A)
        static let accentStrong: (UInt32, UInt32) = (0x4E6852, 0xA3BBA5)
        static let accentSoft: (UInt32, UInt32) = (0xEDF0EA, 0x1E231F)
        static let onAccent: (UInt32, UInt32) = (0xFFFFFF, 0x121312)
        static let onAccentStrong: (UInt32, UInt32) = (0xFFFFFF, 0x121312)
        static let attention: (UInt32, UInt32) = (0x8C6420, 0xD2AA62)
        static let attentionSoft: (UInt32, UInt32) = (0xF3ECDF, 0x2A241A)
        static let danger: (UInt32, UInt32) = (0x9E4636, 0xDB8B7C)
    }

    static let background = adaptive(Hex.background)
    static let surface = adaptive(Hex.surface)
    static let surfaceMuted = adaptive(Hex.surfaceMuted)
    /// Ink: body text, and the fill of the primary button.
    static let textPrimary = adaptive(Hex.textPrimary)
    static let textSecondary = adaptive(Hex.textSecondary)
    /// Hairline separators. Structure comes from these and spacing, not from containers.
    static let border = adaptive(Hex.border)
    /// Muted sage for marks: the Now rail, progress, the current-item indicator. Not text.
    static let accent = adaptive(Hex.accent)
    /// Deeper sage for meaningful text and icons: quiet actions, the Now label, checks, tint.
    static let accentStrong = adaptive(Hex.accentStrong)
    /// Faint sage wash, used sparingly for selection.
    static let accentSoft = adaptive(Hex.accentSoft)
    static let onAccent = adaptive(Hex.onAccent)
    static let onAccentStrong = adaptive(Hex.onAccentStrong)
    /// Text on an ink (`textPrimary`) fill.
    static let onInk = adaptive(Hex.background)
    /// Muted ochre: needs a look (due, overdue, reminders off).
    static let attention = adaptive(Hex.attention)
    static let attentionSoft = adaptive(Hex.attentionSoft)
    /// Muted brick: destructive actions only.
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
    /// Between the major sections of a page.
    static let section: CGFloat = 28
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
