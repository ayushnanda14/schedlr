import SwiftUI

// The PLAN-004 component kit. Screens compose these instead of styling controls inline.
// Direction (docs/design-system.md): Scandinavian–Japanese editorial. Structure comes from
// typography, spacing and hairlines, not cards. Every component keeps a 44 pt touch target,
// scales with Dynamic Type and carries meaning in text or shape, not colour alone.

// MARK: - Buttons

/// Primary: the one main action on a screen, in ink. Secondary: a supporting action with a
/// hairline outline. Quiet: an inline sage text action next to the thing it affects.
struct AnchorButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case quiet
    }

    var kind: Kind = .primary
    var fullWidth = false
    /// Overrides the label colour, e.g. a quieter "Not now" or a destructive "Delete" (PLAN-006).
    var tint: Color?

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: AnchorRadius.chip, style: .continuous)
        return configuration.label
            .font(kind == .quiet ? AnchorFont.subheadlineEmphasized : AnchorFont.subheadlineEmphasized)
            .foregroundStyle(foreground)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, kind == .quiet ? AnchorSpacing.xs : AnchorSpacing.lg)
            .padding(.vertical, kind == .quiet ? AnchorSpacing.xs : AnchorSpacing.md)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
            .background(kind == .primary ? AnchorColor.textPrimary : .clear, in: shape)
            .overlay {
                if kind == .secondary {
                    shape.strokeBorder(AnchorColor.textSecondary.opacity(0.5), lineWidth: 1)
                }
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.6 : (isEnabled ? 1 : 0.4))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        if let tint { return tint }
        switch kind {
        case .primary: return AnchorColor.onInk
        case .secondary: return AnchorColor.textPrimary
        case .quiet: return AnchorColor.accentStrong
        }
    }
}

extension ButtonStyle where Self == AnchorButtonStyle {
    static var anchorPrimary: AnchorButtonStyle { AnchorButtonStyle(kind: .primary) }
    static var anchorSecondary: AnchorButtonStyle { AnchorButtonStyle(kind: .secondary) }
    static var anchorQuiet: AnchorButtonStyle { AnchorButtonStyle(kind: .quiet) }
}

// MARK: - Section header

/// A small tracked label with an optional quiet action ("Edit", "See all").
struct AnchorSectionHeader: View {
    var title: String
    var actionTitle: String?
    var action: (() -> Void)?
    /// What VoiceOver says for the action, when its title alone is unclear ("Done" for what?).
    var actionAccessibilityLabel: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AnchorFont.label)
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundStyle(AnchorColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: AnchorSpacing.sm)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.anchorQuiet)
                    .accessibilityLabel(actionAccessibilityLabel ?? actionTitle)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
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
                    .font(AnchorFont.subheadline)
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
        .padding(.vertical, AnchorSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

extension AnchorRow where Trailing == EmptyView {
    init(systemImage: String? = nil, title: String, detail: String? = nil, isDimmed: Bool = false) {
        self.init(systemImage: systemImage, title: title, detail: detail, isDimmed: isDimmed) { EmptyView() }
    }
}

/// A trailing chevron for rows that open a detail view.
struct AnchorDisclosure: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(AnchorFont.footnote)
            .foregroundStyle(AnchorColor.textSecondary.opacity(0.7))
            .accessibilityHidden(true)
    }
}

/// The round check shared by `AnchorCheckRow` and `AnchorCompleteButton`: the check scales in
/// from 0.6 and the fill fades; un-checking only fades. Reduce Motion: no movement at all.
private struct AnchorCheckMark: View {
    var isDone: Bool
    var diameter: CGFloat
    var checkSize: CGFloat
    /// Whether done fills the circle (check in ink) or only tints the ring (check in sage).
    var filled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(isDone ? AnchorColor.accentStrong : AnchorColor.textSecondary.opacity(0.6), lineWidth: 1)
                .background(Circle().fill(filled && isDone ? AnchorColor.accentStrong : .clear))
                .animation(AnchorMotion.fade(reduceMotion), value: isDone)
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: checkSize, weight: .semibold))
                    .foregroundStyle(filled ? AnchorColor.onInk : AnchorColor.accentStrong)
                    .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .opacity))
            }
        }
        .frame(width: diameter, height: diameter)
        .animation(isDone ? AnchorMotion.snappy(reduceMotion) : AnchorMotion.fade(reduceMotion), value: isDone)
    }
}

/// A checklist row: a thin round check on the leading edge that toggles the item.
struct AnchorCheckRow: View {
    var title: String
    var detail: String?
    /// Quiet trailing context, such as a streak length.
    var trailing: String?
    var isDone: Bool
    /// Whether an unfinished item's detail reads as attention (due, overdue) or quiet context.
    var detailIsAttention = true
    var toggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if isDone { Haptics.light() } else { Haptics.success() }
            withAnimation(AnchorMotion.fade(reduceMotion)) { toggle() }
        } label: {
            HStack(alignment: .center, spacing: AnchorSpacing.md) {
                AnchorCheckMark(isDone: isDone, diameter: 22, checkSize: 11, filled: false)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AnchorFont.body)
                        .foregroundStyle(isDone ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                    if let detail {
                        Text(detail)
                            .font(AnchorFont.footnote)
                            .foregroundStyle(isDone || !detailIsAttention ? AnchorColor.textSecondary : AnchorColor.attention)
                    }
                }
                Spacer(minLength: 0)
                if let trailing {
                    Text(trailing)
                        .font(AnchorFont.footnote.monospacedDigit())
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            .padding(.vertical, AnchorSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isDone ? [.isButton, .isSelected] : .isButton)
        .accessibilityValue(isDone ? "Done" : "Not done")
        .accessibilityHint(isDone ? "Marks as not done" : "Marks as done")
    }
}

// MARK: - Time blocks

enum AnchorTimeState {
    case past
    case current
    case upcoming
}

/// One timeline entry: a time column, a thin rail and the block's title. The current block's
/// rail is sage; past blocks are dimmed. The state is also spoken, so colour is never the
/// only signal.
struct AnchorTimeBlockRow<Trailing: View>: View {
    var time: String
    var title: String
    var detail: String?
    var state: AnchorTimeState
    /// When set, the leading content is a button (tap target and VoiceOver stop); the trailing
    /// view stays a separate element after it.
    var onSelect: (() -> Void)?
    var selectHint = "Opens edit and remove"
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        // The leading content is one spoken element; the trailing view is its own stop after it.
        HStack(alignment: .top, spacing: AnchorSpacing.md) {
            if let onSelect {
                Button(action: onSelect) { leading.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(spokenState)
                    .accessibilityHint(selectHint)
            } else {
                leading
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(spokenState)
            }
            trailing()
        }
        .padding(.vertical, AnchorSpacing.xs)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var leading: some View {
        HStack(alignment: .top, spacing: AnchorSpacing.md) {
            if dynamicTypeSize.isAccessibilitySize {
                // At accessibility sizes the time column would squeeze the title to a word
                // per line, so the time sits above the title instead.
                Rectangle()
                    .fill(rail)
                    .frame(width: state == .current ? 2 : 1)
                    .frame(minHeight: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    timeText
                    titleStack
                }
            } else {
                // As wide as the widest time, so "9:00 AM" and "10:00 AM" rows keep one rail.
                ZStack(alignment: .leading) {
                    Text(widestShortTime)
                        .font(AnchorFont.footnote.monospacedDigit())
                        .hidden()
                        .accessibilityHidden(true)
                    timeText
                }
                .frame(minWidth: 48, alignment: .leading)
                .padding(.top, 3)
                Rectangle()
                    .fill(rail)
                    .frame(width: state == .current ? 2 : 1)
                    .frame(minHeight: 28)
                    .accessibilityHidden(true)
                titleStack
            }
            Spacer(minLength: AnchorSpacing.sm)
        }
    }

    /// The widest clock time in the current 12/24-hour setting ("10:58 PM" or "22:58"); read on
    /// each render, so a change in Settings applies at once.
    private var widestShortTime: String {
        (Calendar.current.date(bySettingHour: 22, minute: 58, second: 0, of: .now) ?? .now)
            .formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale))
    }

    private var timeText: some View {
        Text(time)
            .font(AnchorFont.footnote.monospacedDigit())
            .foregroundStyle(AnchorColor.textSecondary)
    }

    private var titleStack: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AnchorFont.body)
                .foregroundStyle(state == .past ? AnchorColor.textSecondary : AnchorColor.textPrimary)
            if let detail {
                Text(detail)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }

    private var rail: Color {
        switch state {
        case .past: return AnchorColor.border
        case .current: return AnchorColor.accent
        case .upcoming: return AnchorColor.border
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
        self.init(time: time, title: title, detail: detail, state: state, onSelect: nil) { EmptyView() }
    }
}

// MARK: - Now

/// Today's lead: what the user is doing now, how far through it is, and the actions that
/// matter for it. Set in type on the page, not in a container; a thin sage line shows
/// progress.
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
                HStack(spacing: AnchorSpacing.sm) {
                    Circle()
                        .fill(AnchorColor.accent)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text(eyebrow)
                        .font(AnchorFont.label)
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(AnchorColor.accentStrong)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(title)
                    .font(AnchorFont.lead)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let timeRange {
                    Text(timeRange)
                        .font(AnchorFont.subheadline.monospacedDigit())
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            if let progress {
                AnchorProgressLine(value: progress)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.sm) { actions() }
                VStack(alignment: .leading, spacing: AnchorSpacing.sm) { actions() }
            }
        }
        .padding(.vertical, AnchorSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The Now card's actions (PLAN-018): one primary button, then a row of three quiet ones.
/// A block that can't be completed (a buffer, or no block) shows only "More". No store
/// access; the screen supplies the closures and the "More" menu's content.
struct AnchorNowActions<MoreMenu: View>: View {
    var canComplete = true
    var primaryTitle = "Done"
    var isPaused = false
    /// Builds each button's identifier: `<prefix>.done`, `.add15`, `.pause`, `.more`.
    var identifierPrefix: String
    var done: () -> Void
    var add15: () -> Void
    var pause: () -> Void
    @ViewBuilder var more: () -> MoreMenu

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            if canComplete {
                Button(primaryTitle) { Haptics.success(); done() }
                    .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                    .accessibilityLabel(primaryTitle == "Done" ? "Mark this block done" : primaryTitle)
                    .accessibilityIdentifier("\(identifierPrefix).done")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: AnchorSpacing.sm) { quietButtons }
                VStack(spacing: AnchorSpacing.sm) { quietButtons }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var quietButtons: some View {
        if canComplete {
            Button("+15 min") { Haptics.light(); add15() }
                .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                .accessibilityLabel("Add 15 minutes")
                .accessibilityInputLabels(["+15 min", "Add 15 minutes"])
                .accessibilityIdentifier("\(identifierPrefix).add15")
            Button(isPaused ? "Resume" : "Pause") { Haptics.light(); pause() }
                .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                .accessibilityLabel(isPaused ? "Resume" : "Pause this block")
                .accessibilityIdentifier("\(identifierPrefix).pause")
        }
        Menu {
            more()
        } label: {
            Text("More")
        }
        .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("\(identifierPrefix).more")
    }
}

/// A 44 pt circle for a timeline row's trailing slot: tap once to mark the block done. Same
/// visual language as `AnchorCheckRow`'s mark. The screen owns `isDone`.
struct AnchorCompleteButton: View {
    var title: String
    var isDone: Bool
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if isDone { Haptics.light() } else { Haptics.success() }
            withAnimation(AnchorMotion.fade(reduceMotion)) { action() }
        } label: {
            AnchorCheckMark(isDone: isDone, diameter: 28, checkSize: 13, filled: true)
                .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mark \(title) done")
        .accessibilityValue(isDone ? "Done" : "Not done")
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}

/// A 2 pt progress line: sage over a hairline.
struct AnchorProgressLine: View {
    var value: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clamped: Double { min(max(value, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(AnchorColor.border)
                Rectangle().fill(AnchorColor.accent).frame(width: proxy.size.width * clamped)
            }
            .animation(AnchorMotion.snappy(reduceMotion), value: clamped)
        }
        .frame(height: 2)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int((clamped * 100).rounded())) percent")
    }
}

// MARK: - Inline notice

/// One quiet line of feedback or attention: undo, a capture result, reminders off, a
/// suggestion. Set between hairlines rather than in a box. Screens show at most one.
struct AnchorNotice: View {
    enum Tone {
        case neutral
        case accent
        case attention
    }

    var systemImage: String
    var message: String
    var tone: Tone = .neutral
    /// A second, quieter choice, such as "Not now" (PLAN-006). Declared before `action` so a
    /// trailing closure at existing call sites still binds to the primary action.
    var secondaryActionTitle: String?
    var secondaryAction: (() -> Void)?
    var actionTitle: String?
    var action: (() -> Void)?
    var showsDisclosure = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Any action beside the message leaves it a word per line at accessibility sizes, so
        // there the actions go on their own row (PLAN-006 review; TD-017 for a single action).
        let stacksActions = (actionTitle != nil || secondaryActionTitle != nil) && dynamicTypeSize.isAccessibilitySize
        VStack(spacing: 0) {
            AnchorHairline()
            HStack(alignment: .center, spacing: AnchorSpacing.md) {
                Image(systemName: systemImage)
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(iconColor)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(message)
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !stacksActions {
                    actions
                }
                if showsDisclosure {
                    AnchorDisclosure()
                }
            }
            .padding(.vertical, AnchorSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            if stacksActions {
                HStack(spacing: AnchorSpacing.md) {
                    actions
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.bottom, AnchorSpacing.sm)
            }
            AnchorHairline()
        }
        // With an action, keep the button separately reachable (VoiceOver, UI tests);
        // without one, read the notice as a single element.
        .accessibilityElement(children: actionTitle == nil ? .combine : .contain)
    }

    @ViewBuilder
    private var actions: some View {
        if let secondaryActionTitle, let secondaryAction {
            Button(secondaryActionTitle, action: secondaryAction)
                .buttonStyle(AnchorButtonStyle(kind: .quiet, tint: AnchorColor.textSecondary))
        }
        if let actionTitle, let action {
            Button(actionTitle, action: action)
                .buttonStyle(.anchorQuiet)
        }
    }

    private var iconColor: Color {
        switch tone {
        case .neutral: return AnchorColor.textSecondary
        case .accent: return AnchorColor.accentStrong
        case .attention: return AnchorColor.attention
        }
    }
}

// MARK: - Metrics

/// A glanceable statistic: a small tracked label, a large numeral and one line of context.
/// Pair with `anchorDetailSheet` so tapping it reveals the breakdown.
struct AnchorMetric: View {
    var label: String
    var value: String
    var unit: String?
    var context: String?
    var contextTone: AnchorNotice.Tone = .neutral

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            Text(label)
                .font(AnchorFont.label)
                .tracking(1.2)
                .textCase(.uppercase)
                .foregroundStyle(AnchorColor.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(AnchorFont.metric.monospacedDigit())
                    .foregroundStyle(AnchorColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .animation(AnchorMotion.fade(reduceMotion), value: value)
                if let unit {
                    Text(unit)
                        .font(AnchorFont.subheadline)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            if let context {
                Text(context)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(contextColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var contextColor: Color {
        switch contextTone {
        case .neutral: return AnchorColor.textSecondary
        case .accent: return AnchorColor.accentStrong
        case .attention: return AnchorColor.attention
        }
    }
}

/// Metrics side by side, divided by vertical hairlines. Falls back to a stack at large
/// Dynamic Type sizes.
struct AnchorMetricStrip<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: AnchorSpacing.lg) {
                Group(subviews: content()) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.offset) { index, subview in
                        if index > 0 {
                            Rectangle().fill(AnchorColor.border).frame(width: 1)
                        }
                        subview
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: AnchorSpacing.lg) { content() }
        }
    }
}

// MARK: - Progressive disclosure

extension View {
    /// The detail pattern: a glanceable summary opens a sheet with the breakdown, history
    /// and explanation. Medium first, expandable to large.
    func anchorDetailSheet<Detail: View>(
        isPresented: Binding<Bool>,
        title: String,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder detail: @escaping () -> Detail
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            NavigationStack {
                ScrollView {
                    detail()
                        .padding(.horizontal, AnchorSpacing.lg)
                        .padding(.vertical, AnchorSpacing.md)
                }
                .anchorScreen()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isPresented.wrappedValue = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Page header

/// The top of a pushed screen: a tracked eyebrow, a heading in Lato Regular and an optional
/// line of context. The navigation bar keeps the short title; this carries the day's meaning.
struct AnchorPageHeader<Accessory: View>: View {
    var eyebrow: String?
    var title: String
    var detail: String?
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
            if let eyebrow {
                Text(eyebrow)
                    .font(AnchorFont.label)
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
            Text(title)
                .font(AnchorFont.lead)
                .foregroundStyle(AnchorColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail)
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            accessory()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// For screens whose `AnchorPageHeader` repeats the navigation title: hides the small
    /// centred bar title so the name isn't shown twice. `navigationTitle` still names the
    /// screen for VoiceOver and the back button.
    func anchorHeaderOwnsTitle() -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension AnchorPageHeader where Accessory == EmptyView {
    init(eyebrow: String? = nil, title: String, detail: String? = nil) {
        self.init(eyebrow: eyebrow, title: title, detail: detail) { EmptyView() }
    }
}

// MARK: - Settings-style forms

/// A native `Form` in the editorial style: rows sit on the page background (no white cards)
/// with hairline separators. Controls stay native for accessibility and familiarity.
struct AnchorForm<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Form {
            Group { content() }
                .listRowBackground(AnchorColor.background)
                .listRowSeparatorTint(AnchorColor.border)
        }
        .scrollContentBackground(.hidden)
        .background(AnchorScreenBackground())
        .listSectionSpacing(AnchorSpacing.lg)
    }
}

/// A form section with the tracked section label and an optional quiet footer.
struct AnchorFormSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder var content: () -> Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content
    }

    var body: some View {
        Section {
            content()
        } header: {
            if let title {
                AnchorSectionHeader(title: title)
            }
        } footer: {
            if let footer {
                Text(footer)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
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
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(AnchorColor.textSecondary)
                .accessibilityHidden(true)
            Text(title)
                .font(AnchorFont.title)
                .foregroundStyle(AnchorColor.textPrimary)
            Text(message)
                .font(AnchorFont.subheadline)
                .foregroundStyle(AnchorColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.anchorQuiet)
                    .padding(.leading, -AnchorSpacing.xs)
            }
        }
        .padding(.vertical, AnchorSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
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
            AnchorMetricStrip {
                AnchorMetric(label: "Streak", value: "12", unit: "days")
                AnchorMetric(label: "Today", value: "6/9", context: "3 left")
            }
            AnchorSectionHeader(title: "Next")
            AnchorTimeBlockRow(time: "11:30", title: "Lunch", state: .upcoming)
            AnchorCheckRow(title: "Vitamins", isDone: false) {}
            AnchorEmptyState(systemImage: "calendar", title: "Nothing planned", message: "Add a block to see it here.")
        }
        .padding()
    }
    .anchorScreen()
}
