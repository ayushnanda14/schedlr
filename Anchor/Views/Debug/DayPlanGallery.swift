#if DEBUG
import SwiftUI

/// PLAN-019 task 2: mock-ups of the large Now widget, late bedtimes, the checklist you
/// control, the workout log and the suggested day, for the user's OK before anything real is
/// built. Sample values only; it never reads or writes the store.
/// Section ids for `-anchor-gallery-scroll`: widget, bedtime, checklist, workoutCheck, log,
/// usualDay, proposal, late.
struct DayPlanGallery: View {
    @State private var checklist: [String: Bool] = [
        "AM skincare": false, "PM skincare": false, "Sunscreen": false, "Pre-workout snack": false,
        "Gym session": false, "Workout": true, "Hit protein target": true, "Movement breaks": true,
        "Posture routine": true, "Sleep by target time": true, "Vitamins": true, "Floss": true,
    ]
    @State private var renaming = "Vitamins and fish oil"
    @State private var bedtime = DayPlanGallery.date(7, 30)
    @State private var exercises: Set<String> = ["Squats · 3 × 12", "Plank · 3 × 45 s"]
    @State private var typed = ""
    @State private var readable = "3 sets of 12 squats"
    @State private var unreadable = "some cardio"
    @State private var isWorkDay = true
    @State private var workStart = DayPlanGallery.date(10, 0)
    @State private var workEnd = DayPlanGallery.date(19, 0)
    @State private var lunch = DayPlanGallery.date(13, 30)
    @State private var dinner = DayPlanGallery.date(20, 30)
    @State private var includesWorkout = true
    @State private var includesGoalSessions = true
    @State private var includesWindDown = true

    private static let seeded = ["AM skincare", "PM skincare", "Sunscreen", "Pre-workout snack", "Gym session",
                                 "Workout", "Hit protein target", "Movement breaks", "Posture routine", "Sleep by target time"]

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.section) {
            widget.id("widget")
            bedtimeSection.id("bedtime")
            checklistSettings.id("checklist")
            workoutCheck.id("workoutCheck")
            workoutLog.id("log")
            usualDay.id("usualDay")
            proposal.id("proposal")
            late.id("late")
        }
    }

    // MARK: 1. Large Now widget

    private var widget: some View {
        let now = Self.date(11, 48)
        let item = { (title: String, h: Int, m: Int) in WidgetSnapshot.Item(title: title, startAt: Self.date(h, m)) }
        let planned = WidgetSnapshot(
            generatedAt: now,
            current: .init(title: "Deep work", startAt: Self.date(10, 0), endAt: Self.date(13, 0)),
            next: item("Lunch", 13, 30)
        )
        let later = [item("DSA · Two pointers", 14, 30), item("Home workout", 19, 0), item("Dinner", 20, 30), item("Wind down", 22, 30)]
        return VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            caption("1 · Home screen, large")
            widgetBackdrop {
                largeWidget { NowLargeWidgetView(snapshot: planned, later: later, date: now) }
            }
            caption("Nothing planned")
            widgetBackdrop {
                largeWidget { NowLargeWidgetView(snapshot: nil, later: [], date: now) }
            }
        }
    }

    private func largeWidget(@ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(16)
            .frame(width: 338, height: 354)
            .background(AnchorColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func widgetBackdrop(@ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(AnchorSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGray4), in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
    }

    // MARK: 2. Going to bed after a night up

    private var bedtimeSection: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("2 · Today at \(Self.time(7, 30)), after a night up")
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Tonight")
                AnchorTimeBlockRow(time: Self.time(7, 30), title: "In bed at \(Self.time(7, 30))",
                                   detail: "Usual bed \(Self.time(0, 30))", state: .current)
            }
            AnchorNotice(systemImage: "arrow.uturn.backward", message: "Bedtime logged for last night",
                         tone: .accent, actionTitle: "Undo") {}
            caption("The bedtime question")
            VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                Text("When did you get to sleep?")
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Text("Another time").font(AnchorFont.body).foregroundStyle(AnchorColor.textPrimary)
                    Spacer(minLength: AnchorSpacing.sm)
                    DatePicker("Another time", selection: $bedtime, displayedComponents: .hourAndMinute).labelsHidden()
                }
                footer("Counts as last night's sleep.")
                Button("Save") {}.buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
            }
        }
    }

    // MARK: 3. Settings → Checklist

    private var checklistSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("3 · Settings")
            AnchorSectionHeader(title: "Checklist")
            ForEach(Self.seeded, id: \.self) { title in
                formRow { Toggle(title, isOn: binding(title)) }
                AnchorHairline()
            }
            // Your own item, mid-rename.
            formRow {
                HStack(spacing: AnchorSpacing.md) {
                    TextField("Item name", text: $renaming)
                        .anchorField()
                        .accessibilityLabel("Rename Vitamins")
                    Toggle("Vitamins", isOn: binding("Vitamins")).labelsHidden()
                }
            }
            AnchorHairline()
            // Your own item, swiped to show Delete. Seeded items have no Delete.
            HStack(spacing: 0) {
                formRow { Toggle("Floss", isOn: binding("Floss")) }
                    .padding(.trailing, AnchorSpacing.md)
                    .offset(x: -8)
                Text("Delete")
                    .font(AnchorFont.subheadlineEmphasized)
                    .foregroundStyle(.white)
                    .frame(width: 84)
                    .frame(maxHeight: .infinity)
                    .background(AnchorColor.danger)
                    .accessibilityAddTraits(.isButton)
            }
            .fixedSize(horizontal: false, vertical: true)
            AnchorHairline()
            Button {} label: {
                Label("Add item", systemImage: "plus")
                    .font(AnchorFont.body)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AnchorColor.accentStrong)
            .padding(.vertical, AnchorSpacing.sm)
            footer("Turned-off items leave Today and your streaks. Their history stays.")
        }
    }

    private func binding(_ title: String) -> Binding<Bool> {
        Binding(get: { checklist[title] ?? false }, set: { checklist[title] = $0 })
    }

    // MARK: 4. Today checklist, Workout ticked by the log

    private var workoutCheck: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("4 · Today")
            AnchorSectionHeader(title: "Also today")
            AnchorCheckRow(title: "Workout", detail: "Ticked when you log a workout", isDone: true, detailIsAttention: false) {}
            AnchorCheckRow(title: "Hit protein target", isDone: false) {}
            AnchorCheckRow(title: "Movement breaks", isDone: false) {}
        }
    }

    // MARK: 5. Workout log sheet and its notification

    private var workoutLog: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("5 · Workout log")
            Text("Log today's workout")
                .font(AnchorFont.heading)
                .foregroundStyle(AnchorColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Same as last time")
                ForEach(["Squats · 3 × 12", "Push-ups · 3 × 10", "Plank · 3 × 45 s"], id: \.self) { exercise in
                    formRow {
                        Toggle(exercise, isOn: Binding(
                            get: { exercises.contains(exercise) },
                            set: { if $0 { exercises.insert(exercise) } else { exercises.remove(exercise) } }
                        ))
                    }
                    AnchorHairline()
                }
            }
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                AnchorSectionHeader(title: "Something else")
                TextField("3 sets of 12 squats", text: $typed).anchorField()
                caption("As you type")
                TextField("3 sets of 12 squats", text: $readable).anchorField()
                parsedLine(systemImage: "checkmark", text: "Squats · 3 sets × 12 reps", isReadable: true)
                TextField("3 sets of 12 squats", text: $unreadable).anchorField()
                parsedLine(systemImage: "questionmark", text: "Couldn't read “some cardio” — try “20 min cardio” or “3 sets of 12 squats”", isReadable: false)
            }
            Button("Save") {}.buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
            caption("The reminder, as it would appear")
            notification(systemImage: "figure.strengthtraining.functional", title: "Workout time",
                         body: "Log what you did today — tick or type it.", actions: ["Log workout"])
        }
    }

    private func parsedLine(systemImage: String, text: String, isReadable: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AnchorSpacing.sm) {
            Image(systemName: systemImage)
                .foregroundStyle(isReadable ? AnchorColor.accentStrong : AnchorColor.attention)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(isReadable ? AnchorColor.textPrimary : AnchorColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(AnchorFont.footnote)
        .accessibilityElement(children: .combine)
    }

    // MARK: 6. Settings → My usual day

    private var usualDay: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("6 · Settings")
            AnchorSectionHeader(title: "My usual day")
            ForEach(["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"], id: \.self) { day in
                let isWork = !["Saturday", "Sunday"].contains(day)
                AnchorRow(title: day, detail: isWork ? "Work \(Self.range(10, 0, 19, 0))" : "Day off") { AnchorDisclosure() }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                AnchorHairline()
            }
            footer("Anchor uses this to suggest your day each morning. Nothing is added until you accept.")

            caption("Tapping Monday").padding(.top, AnchorSpacing.xl)
            AnchorSectionHeader(title: "Monday")
            formRow { Toggle("Work day", isOn: $isWorkDay) }
            AnchorHairline()
            if isWorkDay {
                formRow { DatePicker("Start", selection: $workStart, displayedComponents: .hourAndMinute) }
                AnchorHairline()
                formRow { DatePicker("End", selection: $workEnd, displayedComponents: .hourAndMinute) }
                AnchorHairline()
            }
            formRow { DatePicker("Lunch", selection: $lunch, displayedComponents: .hourAndMinute) }
            AnchorHairline()
            formRow { DatePicker("Dinner", selection: $dinner, displayedComponents: .hourAndMinute) }
            AnchorHairline()
            formRow { Toggle("Workout", isOn: $includesWorkout) }
            AnchorHairline()
            formRow { Toggle("Goal sessions", isOn: $includesGoalSessions) }
            AnchorHairline()
            formRow { Toggle("Wind down", isOn: $includesWindDown) }
        }
    }

    // MARK: 7. Today, the suggested day

    private var proposal: some View {
        let rows: [(h: Int, m: Int, title: String, detail: String?)] = [
            (10, 0, "Work", nil), (13, 30, "Lunch", nil), (14, 0, "Work", nil), (19, 0, "Home workout", "45 min"),
            (20, 30, "Dinner", nil), (21, 15, "DSA · Arrays", "60 min"), (22, 30, "Wind down", nil),
        ]
        return VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("7 · Top of Today, in the morning")
            card {
                Text("Your day, suggested")
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        AnchorTimeBlockRow(time: Self.time(row.h, row.m), title: row.title, detail: row.detail, state: .upcoming)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: AnchorSpacing.sm) { proposalActions }
                    VStack(alignment: .leading, spacing: AnchorSpacing.sm) { proposalActions }
                }
                footer("Each block gets a reminder.")
            }
            caption("No usual day yet")
            card {
                AnchorEmptyState(systemImage: "calendar", title: "Your day, suggested",
                                 message: "Tell Anchor how your days usually go, and it suggests a plan each morning.",
                                 actionTitle: "Set up my usual day") {}
            }
            caption("In the morning briefing")
            notification(systemImage: "sun.max", title: MorningBriefingComposer.notificationTitle,
                         body: "Your day is ready — 7 blocks. Review it in Anchor.", actions: [])
        }
    }

    @ViewBuilder
    private var proposalActions: some View {
        Button("Accept") {}.buttonStyle(.anchorPrimary)
        Button("Edit") {}.buttonStyle(.anchorSecondary)
        Button("Not today") {}.buttonStyle(.anchorQuiet)
    }

    // MARK: 8. Work running late

    private var late: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("8 · Today at \(Self.time(19, 5)), work running late")
            AnchorNowCard(title: "Work", timeRange: "\(Self.range(14, 0, 19, 0)) · 5 min over", progress: 1) {
                Button {} label: { Label("Still working", systemImage: "checkmark") }
                    .buttonStyle(.anchorPrimary)
                    .accessibilityAddTraits(.isSelected)
                Button("Done") {}.buttonStyle(.anchorSecondary)
            }
            AnchorNotice(
                systemImage: "arrow.triangle.swap",
                message: "Home workout moves to \(Self.time(20, 0)), Dinner to \(Self.time(21, 0)), DSA to tomorrow. Sleep stays \(Self.time(0, 30)).",
                tone: .accent,
                secondaryActionTitle: "Not now",
                secondaryAction: {},
                actionTitle: "Apply",
                action: {}
            )
        }
    }

    // MARK: Helpers

    private func card(@ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) { content() }
            .padding(AnchorSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AnchorColor.surface, in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous).strokeBorder(AnchorColor.border))
    }

    /// A stand-in for the system banner and its long-press actions; system font, as iOS draws it.
    private func notification(systemImage: String, title: String, body: String, actions: [String]) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            HStack(alignment: .top, spacing: AnchorSpacing.md) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AnchorColor.onAccentStrong)
                    .frame(width: 38, height: 38)
                    .background(AnchorColor.accentStrong, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("now").font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(body).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(AnchorSpacing.md)
            .background(AnchorColor.surfaceMuted, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .combine)

            if !actions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(actions, id: \.self) { action in
                        Text(action)
                            .font(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, AnchorSpacing.lg)
                            .padding(.vertical, AnchorSpacing.md)
                        if action != actions.last { AnchorHairline() }
                    }
                }
                .background(AnchorColor.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Actions: \(actions.joined(separator: ", "))")
            }
        }
        .foregroundStyle(AnchorColor.textPrimary)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(AnchorFont.caption)
            .foregroundStyle(AnchorColor.textSecondary)
            .padding(.bottom, AnchorSpacing.xs)
            .accessibilityHidden(true)
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(AnchorFont.footnote)
            .foregroundStyle(AnchorColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, AnchorSpacing.xs)
    }

    private func formRow(@ViewBuilder content: () -> some View) -> some View {
        content()
            .font(AnchorFont.body)
            .foregroundStyle(AnchorColor.textPrimary)
            .padding(.vertical, AnchorSpacing.sm)
            .frame(minHeight: 44)
    }

    private static func date(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    /// The phone's 12/24-hour setting, as everywhere else (COPY.md rule 7).
    private static func time(_ hour: Int, _ minute: Int) -> String {
        date(hour, minute).formatted(date: .omitted, time: .shortened)
    }

    private static func range(_ h1: Int, _ m1: Int, _ h2: Int, _ m2: Int) -> String {
        (date(h1, m1)..<date(h2, m2)).formatted(.interval.hour().minute())
    }
}

#Preview("Day plan & tracking") {
    NavigationStack { ScrollView { DayPlanGallery().padding() }.anchorScreen() }
}
#endif
