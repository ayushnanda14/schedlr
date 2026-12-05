import SwiftUI

// The PLAN-004 component kit. Screens compose these instead of styling controls inline.
// Rules live in docs/design-system.md; every component here keeps a 44 pt touch target,
// scales with Dynamic Type and carries meaning in text or shape, not colour alone.

// MARK: - Buttons

/// Primary: the one main action on a screen or card. Secondary: a supporting action.
/// Quiet: an inline text action next to the thing it affects.
struct AnchorButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case quiet
    }

    var kind: Kind = .primary
    var fullWidth = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(kind == .quiet ? AnchorFont.subheadlineEmphasized : AnchorFont.bodyEmphasized)
            .foregroundStyle(foreground)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, kind == .quiet ? AnchorSpacing.xs : AnchorSpacing.lg)
            .padding(.vertical, kind == .quiet ? AnchorSpacing.xs : AnchorSpacing.md)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
            .background(background)
            .clipShape(Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : (isEnabled ? 1 : 0.45))
    }

    private var foreground: Color {
        switch kind {
        case .primary: return AnchorColor.onAccentStrong
        case .secondary, .quiet: return AnchorColor.accentStrong
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return AnchorColor.accentStrong
        case .secondary: return AnchorColor.accentSoft
        case .quiet: return .clear
        }
    }
}

extension ButtonStyle where Self == AnchorButtonStyle {
    static var anchorPrimary: AnchorButtonStyle { AnchorButtonStyle(kind: .primary) }
    static var anchorSecondary: AnchorButtonStyle { AnchorButtonStyle(kind: .secondary) }
    static var anchorQuiet: AnchorButtonStyle { AnchorButtonStyle(kind: .quiet) }
}

// MARK: - Section header

/// A section title with an optional quiet action on the trailing edge ("Edit", "See all").
struct AnchorSectionHeader: View {
    var title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AnchorFont.section)
                .foregroundStyle(AnchorColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: AnchorSpacing.sm)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.anchorQuiet)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Rows

/// A plain list row: optional leading icon, title, optional detail, trailing content.
/// Rows sit directly on the page separated by hairlines; they are not cards.
struct AnchorRow<Trailing: View>: View {
    var systemImage: String?
    var title: String
    var detail: String?
    var isDimmed = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: AnchorSpacing.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(AnchorFont.subheadlineEmphasized)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AnchorFont.body)
                    .foregroundStyle(isDimmed ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                if let detail {
                    Text(detail)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            Spacer(minLength: AnchorSpacing.sm)
            trailing()
        }
        .padding(.vertical, AnchorSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

extension AnchorRow where Trailing == EmptyView {
    init(systemImage: String? = nil, title: String, detail: String? = nil, isDimmed: Bool = false) {
        self.init(systemImage: systemImage, title: title, detail: detail, isDimmed: isDimmed) { EmptyView() }
    }
}

/// A checklist row: a round check on the leading edge that toggles the item.
struct AnchorCheckRow: View {
    var title: String
    var detail: String?
    var isDone: Bool
    var toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .center, spacing: AnchorSpacing.md) {
                ZStack {
                    Circle()
                        .strokeBorder(isDone ? AnchorColor.accentStrong : AnchorColor.textSecondary, lineWidth: 1.5)
                    if isDone {
                        Circle().fill(AnchorColor.accentStrong)
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AnchorColor.onAccentStrong)
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AnchorFont.body)
                        .foregroundStyle(isDone ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                        .strikethrough(isDone, color: AnchorColor.textSecondary)
                    if let detail {
                        Text(detail)
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, AnchorSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isDone ? [.isButton, .isSelected] : .isButton)
        .accessibilityValue(isDone ? "Done" : "Not done")
    }
}

// MARK: - Time blocks

enum AnchorTimeState {
    case past
    case current
    case upcoming
}

/// One timeline entry: a time column, a rail mark and the block's title.
/// Current blocks get the light-green rail; past blocks are dimmed. The state is also
/// spoken, so colour is never the only signal.
struct AnchorTimeBlockRow<Trailing: View>: View {
    var time: String
    var title: String
    var detail: String?
    var state: AnchorTimeState
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: AnchorSpacing.md) {
            Text(time)
                .font(AnchorFont.footnote.monospacedDigit())
                .foregroundStyle(AnchorColor.textSecondary)
                .frame(minWidth: 52, alignment: .leading)
                .padding(.top, 2)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(rail)
                .frame(width: 4)
                .frame(minHeight: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(state == .current ? AnchorFont.bodyEmphasized : AnchorFont.body)
                    .foregroundStyle(state == .past ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                if let detail {
                    Text(detail)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            Spacer(minLength: AnchorSpacing.sm)
            trailing()
        }
        .padding(.vertical, AnchorSpacing.xs)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(spokenState)
    }

    private var rail: Color {
        switch state {
        case .past: return AnchorColor.border
        case .current: return AnchorColor.accent
        case .upcoming: return AnchorColor.surfaceMuted
        }
    }

    private var spokenState: String {
        switch state {
        case .past: return "Earlier"
        case .current: return "Now"
        case .upcoming: return "Later"
        }
    }
}

extension AnchorTimeBlockRow where Trailing == EmptyView {
    init(time: String, title: String, detail: String? = nil, state: AnchorTimeState) {
        self.init(time: time, title: title, detail: detail, state: state) { EmptyView() }
    }
}

// MARK: - Now card

/// The one card on Today: what the user is doing now, how far through it is, and the
/// actions that matter for it. Everything else on Today is a row.
struct AnchorNowCard<Actions: View>: View {
    var eyebrow: String = "Now"
    var title: String
    var timeRange: String?
    /// 0...1, or nil when the item has no duration.
    var progress: Double?
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                Text(eyebrow)
                    .font(AnchorFont.captionEmphasized)
                    .foregroundStyle(AnchorColor.accentStrong)
                    .accessibilityAddTraits(.isHeader)
                Text(title)
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let timeRange {
                    Text(timeRange)
                        .font(AnchorFont.subheadline.monospacedDigit())
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            if let progress {
                ProgressView(value: min(max(progress, 0), 1))
                    .tint(AnchorColor.accentStrong)
                    .accessibilityLabel("Progress")
                    .accessibilityValue("\(Int((min(max(progress, 0), 1) * 100).rounded())) percent")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.sm) { actions() }
                VStack(alignment: .leading, spacing: AnchorSpacing.sm) { actions() }
            }
        }
        .padding(AnchorSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AnchorColor.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
    }
}

// MARK: - Inline notice

/// One quiet line of feedback or attention: undo, a capture result, reminders off, a
/// suggestion. Screens show at most one at a time.
struct AnchorNotice: View {
    enum Tone {
        case neutral
        case accent
        case attention
    }

    var systemImage: String
    var message: String
    var tone: Tone = .neutral
    var actionTitle: String?
    var action: (() -> Void)?
    var showsDisclosure = false

    var body: some View {
        HStack(alignment: .center, spacing: AnchorSpacing.sm) {
            Image(systemName: systemImage)
                .font(AnchorFont.captionEmphasized)
                .foregroundStyle(iconColor)
                .frame(width: 28, height: 28)
                .background(iconBackground)
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text(message)
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.anchorQuiet)
            }
            if showsDisclosure {
                Image(systemName: "chevron.right")
                    .font(AnchorFont.captionEmphasized)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, AnchorSpacing.md)
        .padding(.vertical, AnchorSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(AnchorColor.surface)
        .overlay(
            RoundedRectangle(cornerRadius: AnchorRadius.surface, style: .continuous)
                .strokeBorder(AnchorColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AnchorRadius.surface, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var iconColor: Color {
        switch tone {
        case .neutral: return AnchorColor.textSecondary
        case .accent: return AnchorColor.accentStrong
        case .attention: return AnchorColor.attention
        }
    }

    private var iconBackground: Color {
        switch tone {
        case .neutral: return AnchorColor.surfaceMuted
        case .accent: return AnchorColor.accentSoft
        case .attention: return AnchorColor.attentionSoft
        }
    }
}

// MARK: - Empty state

/// What a screen or section shows when it has nothing yet: a short title, one sentence on
/// what will appear, and at most one action.
struct AnchorEmptyState: View {
    var systemImage: String
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: AnchorSpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(AnchorColor.accentStrong)
                .frame(width: 56, height: 56)
                .background(AnchorColor.accentSoft)
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(AnchorFont.title)
                .foregroundStyle(AnchorColor.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(AnchorFont.subheadline)
                .foregroundStyle(AnchorColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.anchorSecondary)
                    .padding(.top, AnchorSpacing.xs)
            }
        }
        .padding(.vertical, AnchorSpacing.xl)
        .padding(.horizontal, AnchorSpacing.lg)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Kit") {
    ScrollView {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            AnchorNowCard(title: "Deep work: report", timeRange: "10:00 – 11:30", progress: 0.4) {
                Button("Done") {}.buttonStyle(.anchorPrimary)
                Button("Adjust") {}.buttonStyle(.anchorSecondary)
            }
            AnchorNotice(systemImage: "arrow.uturn.backward", message: "Marked done.", tone: .accent, actionTitle: "Undo") {}
            AnchorSectionHeader(title: "Next")
            AnchorTimeBlockRow(time: "11:30", title: "Lunch", state: .upcoming)
            AnchorCheckRow(title: "Vitamins", isDone: false) {}
            AnchorEmptyState(systemImage: "calendar", title: "Nothing planned", message: "Add a block to see it here.")
        }
        .padding()
    }
    .anchorScreen()
}
