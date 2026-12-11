import SwiftUI

/// Today's Morning section (PLAN-007 P5-D): the first items of the briefing, a way into the full
/// briefing, and Done, which hides it until tomorrow.
struct MorningBriefingSection: View {
    let briefing: MorningBriefing
    var asksAboutSleep = false
    var onAskAboutSleep: () -> Void = {}
    let onOpen: () -> Void
    let onDone: () -> Void

    static let previewCount = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(
                title: "Morning",
                actionTitle: "Done",
                action: onDone,
                actionAccessibilityLabel: "Done with the morning briefing for today"
            )
            if asksAboutSleep {
                Button(action: onAskAboutSleep) {
                    AnchorRow(systemImage: "bed.double", title: "When did you get to sleep?") {
                        Image(systemName: "chevron.right")
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("When did you get to sleep?")
                .accessibilityHint("Opens choices for last night's bedtime")
                .accessibilityIdentifier("today.morning.sleepQuestion")
            }
            if briefing.items.isEmpty {
                AnchorRow(systemImage: "sun.horizon", title: briefing.emptyMessage ?? MorningBriefingComposer.clearDay)
            } else {
                ForEach(briefing.items.prefix(Self.previewCount)) { item in
                    BriefingItemRow(item: item, showsReason: false)
                }
            }
            Button(action: onOpen) {
                AnchorRow(systemImage: nil, title: openTitle) {
                    Image(systemName: "chevron.right")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.morning.open")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.morning")
    }

    private var openTitle: String {
        let hidden = max(0, briefing.items.count - Self.previewCount) + briefing.moreCount
        return hidden > 0 ? "Full briefing · \(hidden) more" : "Full briefing"
    }
}

/// "When did you get to sleep?" (PLAN-012): the usual bedtime, an hour later, or a picked time.
struct SleepQuestionSheet: View {
    let usualBedtime: Date
    /// That morning's usual wake: a picked time after it is a bedtime after a night up (P19-A).
    let usualWake: Date
    /// Set after a night up, while you're still up (P19-A): logs going to bed now as last night's.
    let onGoingToBed: (() -> Void)?
    let morning: Date
    let calendar: Calendar
    /// Returns false when nothing was logged, and the sheet says so.
    let onAnswer: (Date) -> Bool

    @State private var picked: Date
    @State private var rejection: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        usualBedtime: Date, usualWake: Date, onGoingToBed: (() -> Void)? = nil,
        morning: Date, calendar: Calendar, onAnswer: @escaping (Date) -> Bool
    ) {
        self.usualBedtime = usualBedtime
        self.usualWake = usualWake
        self.onGoingToBed = onGoingToBed
        self.morning = morning
        self.calendar = calendar
        self.onAnswer = onAnswer
        _picked = State(initialValue: usualBedtime)
    }

    var body: some View {
        let late = usualBedtime.addingTimeInterval(3600)
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            if let onGoingToBed {
                Button("Going to bed now", action: onGoingToBed)
                    .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                    .accessibilityIdentifier("sleepQuestion.goingToBed")
            }
            Button("On time (\(Self.time(usualBedtime)))") { answer(usualBedtime) }
                .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                .accessibilityIdentifier("sleepQuestion.onTime")
            Button("About an hour late (\(Self.time(late)))") { answer(late) }
                .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                .accessibilityIdentifier("sleepQuestion.late")
            // At accessibility sizes the label stacks above the picker instead of squeezing beside it.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: AnchorSpacing.xs))
                : AnyLayout(HStackLayout())
            layout {
                Text("Another time")
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: AnchorSpacing.sm) }
                DatePicker("Another time", selection: $picked, displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            if let date = pickedBedtime, date > usualWake, date <= morning {
                Text("Counts as last night's sleep.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .accessibilityIdentifier("sleepQuestion.lastNight")
            }
            Button("Save") {
                if let date = pickedBedtime { answer(date) }
            }
            .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
            .accessibilityIdentifier("sleepQuestion.save")
            if let rejection {
                Text(rejection)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .accessibilityIdentifier("sleepQuestion.rejected")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The picked clock time as a bedtime of the night before `morning`.
    private var pickedBedtime: Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: picked)
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        return LocalSwiftDataStore.bedtimeDate(hour: hour, minute: minute, morning: morning, calendar: calendar)
    }

    private func answer(_ bedtime: Date) {
        guard !onAnswer(bedtime) else { rejection = nil; return }
        // A pm time is read as the afternoon before; before the night's window, that's a nap (P19-A).
        rejection = bedtime < LocalSwiftDataStore.earliestBedtime(usualBedtime: usualBedtime)
            ? "After noon counts as a nap, not last night's sleep."
            : "That time isn't in last night. Pick another."
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

/// The full briefing, in a sheet from Today or from the morning notification. Computed fresh
/// each time it opens.
struct MorningBriefingDetail: View {
    let briefing: MorningBriefing

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            if briefing.items.isEmpty {
                Text(briefing.emptyMessage ?? MorningBriefingComposer.clearDay)
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textPrimary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(briefing.items) { item in
                        BriefingItemRow(item: item, showsReason: true)
                    }
                }
            }
            if let moreLine = briefing.moreLine {
                Text(moreLine)
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
            Text("Built on this phone from your plan, goals, house tasks and sleep schedule. It only knows what's in Anchor.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("briefing.detail")
    }
}

private struct BriefingItemRow: View {
    let item: BriefingItem
    let showsReason: Bool

    var body: some View {
        AnchorRow(systemImage: Self.symbol(item.kind), title: item.title, detail: detail)
            .accessibilityElement(children: .combine)
            .accessibilityHint(showsReason ? "" : item.reason)
    }

    private var detail: String {
        showsReason ? "\(item.detail) \(item.reason)" : item.detail
    }

    static func symbol(_ kind: BriefingItem.Kind) -> String {
        switch kind {
        case .night: return "moon.zzz"
        case .firstCommitment: return "calendar"
        case .deadline: return "flag"
        case .goalSession: return "target"
        case .houseTasks: return "house"
        case .gym: return "dumbbell"
        }
    }
}

/// The one-time alarm offer (PLAN-007 P5-B): the last setup step on a new install.
struct BriefingAlarmOfferStep: View {
    let onAnswer: (Bool) -> Void

    var body: some View {
        // Scrolls at large text sizes; the answers stay pinned at the bottom.
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Wake with an alarm?")
                    .font(AnchorFont.display)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(BriefingAlarmOfferCopy.explanation)
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: AnchorSpacing.sm) {
                Button("Allow alarm") { onAnswer(true) }
                    .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                    .accessibilityIdentifier("onboarding.alarm.allow")
                Button("Not now") { onAnswer(false) }
                    .buttonStyle(AnchorButtonStyle(kind: .secondary, fullWidth: true))
                    .accessibilityIdentifier("onboarding.alarm.notNow")
            }
            .padding(.top, AnchorSpacing.md)
            .background(AnchorScreenBackground())
        }
    }
}

enum BriefingAlarmOfferCopy {
    static let explanation = "Anchor can ring a real alarm at your wake time, with your morning briefing. "
        + "Stop is its only button; the briefing notification arrives with it. It never rings in Away mode, "
        + "and you can turn it off in Settings. Until you've checked it on this phone, keep your usual alarm as well."

    static func cardMessage(at time: Date?) -> String {
        let when = time.map { " at \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
        return "Wake with an alarm\(when)? Stop is its only button; your briefing comes with it."
    }
}
