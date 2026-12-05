import SwiftUI
import UIKit

@Observable
final class AnchorCapturePresentation {
    var showCapture = false
}

enum AnchorSurfaceKind {
    case hero
    case raised
    case inset
    case flush
}

struct AnchorScreenBackground: View {
    var body: some View {
        AnchorColor.background
            .ignoresSafeArea()
    }
}

struct AnchorSurfaceModifier: ViewModifier {
    var kind: AnchorSurfaceKind

    func body(content: Content) -> some View {
        switch kind {
        case .hero:
            content
                .background(AnchorColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous)
                        .strokeBorder(AnchorColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
        case .raised:
            content
                .background(AnchorColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: AnchorRadius.surface, style: .continuous)
                        .strokeBorder(AnchorColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.surface, style: .continuous))
        case .inset:
            content
                .background(AnchorColor.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.control, style: .continuous))
        case .flush:
            content
        }
    }
}

struct AnchorHairline: View {
    var body: some View {
        Rectangle()
            .fill(AnchorColor.border)
            .frame(height: 1)
    }
}

struct StatusPill: View {
    var text: String
    var tone: Tone = .neutral

    enum Tone {
        case neutral
        case accent
        case attention
    }

    var body: some View {
        Text(text)
            .font(AnchorFont.micro)
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(background)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(border, lineWidth: 1)
            )
            .accessibilityAddTraits(.isStaticText)
    }

    private var foreground: Color {
        switch tone {
        case .neutral: return AnchorColor.textSecondary
        case .accent: return AnchorColor.accentStrong
        case .attention: return AnchorColor.attention
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: return AnchorColor.surfaceMuted
        case .accent: return AnchorColor.accentSoft
        case .attention: return AnchorColor.attentionSoft
        }
    }

    private var border: Color {
        switch tone {
        case .neutral: return AnchorColor.border
        case .accent: return AnchorColor.accentStrong.opacity(0.35)
        case .attention: return AnchorColor.attention.opacity(0.28)
        }
    }
}

struct AnchorSectionLabel: View {
    var title: String

    var body: some View {
        Text(title)
            .font(AnchorFont.section)
            .foregroundStyle(AnchorColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct AnchorCompactActionButton: View {
    var title: String
    var isProminent: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AnchorFont.captionEmphasized)
                .foregroundStyle(isProminent ? AnchorColor.accentStrong : AnchorColor.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isProminent ? AnchorColor.accentSoft : AnchorColor.surfaceMuted)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isProminent ? AnchorColor.accentStrong.opacity(0.35) : AnchorColor.border, lineWidth: 1)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

extension View {
    func anchorSurface(_ kind: AnchorSurfaceKind = .raised) -> some View {
        modifier(AnchorSurfaceModifier(kind: kind))
    }

    func anchorScreen() -> some View {
        tint(AnchorColor.accentStrong)
            .background(AnchorScreenBackground())
    }

    func anchorField() -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(AnchorColor.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.chip, style: .continuous))
    }

    func anchorChoiceChip(selected: Bool) -> some View {
        background(selected ? AnchorColor.accentSoft : AnchorColor.surfaceMuted)
            .foregroundStyle(selected ? AnchorColor.accentStrong : AnchorColor.textPrimary)
            .clipShape(Capsule())
    }

    func anchorTabRoot() -> some View {
        self
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AnchorColor.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(AnchorColor.background, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .anchorHardScrollEdge(.bottom)
    }

    /// Keeps the iOS 26 tab bar from sampling scrolling titles through glass.
    func anchorTabViewChrome() -> some View {
        tabBarMinimizeBehavior(.never)
    }

    func anchorHardScrollEdge(_ edges: Edge.Set) -> some View {
        scrollEdgeEffectStyle(.hard, for: edges)
    }
}

enum AnchorTheme {
    static func install() {
        let accent = AnchorColor.uiAccentStrong
        let background = AnchorColor.uiBackground
        let surface = AnchorColor.uiSurface
        let muted = AnchorColor.uiSurfaceMuted
        let text = AnchorColor.uiTextPrimary
        let secondary = AnchorColor.uiTextSecondary

        UIView.appearance().tintColor = accent
        UIWindow.appearance().backgroundColor = background

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = background
        nav.shadowColor = AnchorColor.uiBorder.withAlphaComponent(0.55)
        nav.titleTextAttributes = [
            .font: AnchorFont.ui("Lato-Bold", size: 18, textStyle: .headline),
            .foregroundColor: text
        ]
        nav.largeTitleTextAttributes = [
            .font: AnchorFont.ui("Lato-Bold", size: 28, textStyle: .largeTitle),
            .foregroundColor: text
        ]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactScrollEdgeAppearance = nav
        UINavigationBar.appearance().tintColor = accent

        // The iOS 26 Liquid Glass tab bar takes its colors from SwiftUI's .tint() and
        // .toolbarBackground(_:for: .tabBar) (see anchorTabRoot()), not UITabBarAppearance.

        UISegmentedControl.appearance().selectedSegmentTintColor = surface
        UISegmentedControl.appearance().backgroundColor = muted
        UISegmentedControl.appearance().setTitleTextAttributes([
            .font: AnchorFont.ui("Lato-Bold", size: 13, textStyle: .footnote),
            .foregroundColor: accent
        ], for: .selected)
        UISegmentedControl.appearance().setTitleTextAttributes([
            .font: AnchorFont.ui("Lato-Regular", size: 13, textStyle: .footnote),
            .foregroundColor: secondary
        ], for: .normal)

        UITableView.appearance().backgroundColor = background
        UICollectionView.appearance().backgroundColor = background
    }
}
