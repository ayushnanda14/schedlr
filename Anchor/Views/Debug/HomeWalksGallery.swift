#if DEBUG
import SwiftUI

/// PLAN-016 task 2: mock-ups of home training and daily walks, for the user's OK before
/// anything real is built. Sample values only; it never reads or writes the store.
/// Section ids for `-anchor-gallery-scroll`: train, today, workout, walkrow, walknotify,
/// walksettings, explainer, program.
struct HomeWalksGallery: View {
    @State private var place = "Home"
    @State private var workoutReminders = true
    @State private var workoutTime = HomeWalksGallery.time(18, 0)
    @State private var walkReminders = true
    @State private var stepTarget = 8000
    @State private var afterLunch = HomeWalksGallery.time(13, 30)
    @State private var evening = HomeWalksGallery.time(18, 30)
    @State private var countSteps = true

    var body: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.section) {
            whereITrain.id("train")
            todayWorkout.id("today")
            workoutScreen.id("workout")
            walkRows.id("walkrow")
            walkNotifications.id("walknotify")
            walkSettings.id("walksettings")
            motionExplainer.id("explainer")
            program.id("program")
        }
    }

    // MARK: 1. Settings → Where I train

    private var whereITrain: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("1 · Settings")
            AnchorSectionHeader(title: "Where I train")
            VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
                Text("Where I train").font(AnchorFont.body).foregroundStyle(AnchorColor.textPrimary)
                Picker("Where I train", selection: $place) {
                    Text("Home").tag("Home")
                    Text("Gym").tag("Gym")
                }
                .anchorSegmentedPicker()
            }
            .padding(.vertical, AnchorSpacing.md)
            footer("Home uses a no-equipment program on your usual days. Switch to Gym when you join one — your history stays.")
            AnchorSectionHeader(title: "Reminder types").padding(.top, AnchorSpacing.lg)
            formRow { Toggle("Workout reminders", isOn: $workoutReminders) }
            if workoutReminders {
                AnchorHairline()
                formRow { DatePicker("Workout time", selection: $workoutTime, displayedComponents: .hourAndMinute) }
            }
        }
    }

    // MARK: 2. Today, workout block at home

    private var todayWorkout: some View {
        let upperA = HomeProgram.days[0]
        return VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("2 · Today")
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                AnchorSectionHeader(title: "Later")
                AnchorTimeBlockRow(
                    time: workoutTime.formatted(date: .omitted, time: .shortened),
                    title: "Home workout · \(upperA.name)",
                    detail: upperA.exercises.map(\.name).joined(separator: ", "),
                    state: .upcoming
                ) { AnchorDisclosure() }
            }
            VStack(alignment: .leading, spacing: 0) {
                AnchorSectionHeader(title: "Workout")
                AnchorRow(systemImage: "figure.strengthtraining.functional", title: "Home workout · \(upperA.name)",
                          detail: "\(upperA.exercises.count) exercises · no equipment")
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Next set")
                            .font(AnchorFont.label)
                            .tracking(1.2)
                            .textCase(.uppercase)
                            .foregroundStyle(AnchorColor.textSecondary)
                        Text("Push-up  ·  set 1")
                            .font(AnchorFont.title)
                            .foregroundStyle(AnchorColor.textPrimary)
                        Text("last 15 reps")
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                    HStack {
                        field("15")
                        unit("reps")
                        Spacer()
                        AnchorCompactActionButton(title: "Log") {}
                    }
                }
            }
        }
    }

    // MARK: 3. Workout screen at home

    private var workoutScreen: some View {
        let upperA = HomeProgram.days[0]
        return VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("3 · Workout")
            AnchorPageHeader(eyebrow: "Thursday", title: upperA.name, detail: "Home · \(upperA.exercises.count) exercises")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(upperA.exercises) { exercise in
                    exerciseCard(exercise)
                    AnchorHairline()
                }
            }
        }
    }

    private func exerciseCard(_ exercise: HomeProgram.Exercise) -> some View {
        let isPushUp = exercise.name == "Push-up"
        return VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(AnchorFont.title)
                        .foregroundStyle(AnchorColor.textPrimary)
                    Text(isPushUp ? "\(exercise.target) · last 15, 15, 15" : exercise.target)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: AnchorSpacing.sm)
                Button("History") {}
                    .buttonStyle(.anchorQuiet)
                    .accessibilityLabel("History for \(exercise.name)")
            }
            if isPushUp {
                HStack(alignment: .center, spacing: AnchorSpacing.sm) {
                    Text("All sets at 15 — try decline push-ups next time.")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.accentStrong)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    AnchorCompactActionButton(title: "Switch") {}
                        .accessibilityLabel("Switch to decline push-ups")
                }
            }
            VStack(spacing: 0) {
                ForEach(1...exercise.sets, id: \.self) { number in
                    HStack(spacing: 8) {
                        Text("Set \(number)")
                            .font(AnchorFont.footnote.monospacedDigit())
                            .foregroundStyle(isPushUp && number == 1 ? AnchorColor.accentStrong : AnchorColor.textSecondary)
                            .frame(width: 48, alignment: .leading)
                        field(isPushUp ? "15" : nil, placeholder: exercise.isTimed ? "secs" : "reps")
                        unit(exercise.isTimed ? "s" : "reps")
                        Spacer(minLength: 0)
                        AnchorCompactActionButton(title: isPushUp && number == 1 ? "Update" : "Log",
                                                  isProminent: !(isPushUp && number == 1)) {}
                    }
                }
            }
        }
        .padding(.vertical, AnchorSpacing.lg)
    }

    // MARK: 4. Walk row on Today

    private var walkRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("4 · Today, walk")
            AnchorSectionHeader(title: "Also today")
            walkRow(title: "Walk · 5,200 of 8,000 steps", label: "Walk, 5,200 of 8,000 steps", progress: 0.65)
            AnchorHairline()
            walkRow(title: "Walk · 8,400 steps — done for today", label: "Walk, 8,400 steps, done for today", progress: 1, isDone: true)
            AnchorHairline()
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                walkTitle("Walk · aim for 8,000 steps", isDone: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Walk, aim for 8,000 steps")
                HStack(spacing: AnchorSpacing.sm) {
                    Button("Done") {}.buttonStyle(.anchorSecondary).accessibilityLabel("Walk done")
                    Button("Skip today") {}.buttonStyle(.anchorQuiet).accessibilityLabel("Skip today's walk")
                }
                .padding(.leading, 24 + AnchorSpacing.md)
            }
            .padding(.vertical, AnchorSpacing.md)
        }
    }

    private func walkRow(title: String, label: String, progress: Double, isDone: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            walkTitle(title, isDone: isDone)
            AnchorProgressLine(value: progress).padding(.leading, 24 + AnchorSpacing.md)
        }
        .padding(.vertical, AnchorSpacing.md)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func walkTitle(_ title: String, isDone: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AnchorSpacing.md) {
            Image(systemName: isDone ? "checkmark" : "figure.walk")
                .font(AnchorFont.subheadline)
                .foregroundStyle(isDone ? AnchorColor.accentStrong : AnchorColor.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(title)
                .font(AnchorFont.body)
                .foregroundStyle(isDone ? AnchorColor.textSecondary : AnchorColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 5. Walk reminders as they'd appear

    private var walkNotifications: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            caption("5 · Walk reminders")
            AnchorSectionHeader(title: "After lunch, \(afterLunch.formatted(date: .omitted, time: .shortened))")
            notification(title: "Time for a walk", body: "A 20-minute walk now covers a good part of today's 8,000 steps.")
            AnchorSectionHeader(title: "Evening, \(evening.formatted(date: .omitted, time: .shortened)), with steps")
            notification(title: "About 2,800 steps to go", body: "A 30-minute walk does it.")
            Text("Shown only if you're under your target.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }

    /// A stand-in for the system banner with its long-press actions; system font, as iOS draws it.
    private func notification(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.sm) {
            HStack(alignment: .top, spacing: AnchorSpacing.md) {
                Image(systemName: "figure.walk")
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

            VStack(spacing: 0) {
                ForEach(["Done", "Later", "Skip today"], id: \.self) { action in
                    Text(action)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, AnchorSpacing.lg)
                        .padding(.vertical, AnchorSpacing.md)
                    if action != "Skip today" { AnchorHairline() }
                }
            }
            .background(AnchorColor.surfaceMuted, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Actions: Done, Later, Skip today")
        }
        .foregroundStyle(AnchorColor.textPrimary)
    }

    // MARK: 6. Settings → Walks

    private var walkSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            caption("6 · Settings")
            AnchorSectionHeader(title: "Walks")
            formRow { Toggle("Walk reminders", isOn: $walkReminders) }
            AnchorHairline()
            formRow {
                Stepper(value: $stepTarget, in: 7000...10000, step: 500) {
                    Text("Step target: \(stepTarget.formatted())")
                }
                .accessibilityValue("\(stepTarget.formatted()) steps")
            }
            AnchorHairline()
            formRow { DatePicker("After lunch", selection: $afterLunch, displayedComponents: .hourAndMinute) }
            AnchorHairline()
            formRow { DatePicker("Evening", selection: $evening, displayedComponents: .hourAndMinute) }
            AnchorHairline()
            formRow { Toggle("Count my steps", isOn: $countSteps) }
            footer("Anchor reads today's step count from your iPhone's motion sensor. It stays on this phone.")
        }
    }

    // MARK: 7. Motion & Fitness explainer

    private var motionExplainer: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.md) {
            caption("7 · Before the system prompt")
            VStack(alignment: .leading, spacing: AnchorSpacing.md) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(AnchorColor.accentStrong)
                    .accessibilityHidden(true)
                Text("Count your steps?")
                    .font(AnchorFont.heading)
                    .foregroundStyle(AnchorColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Anchor can skip the evening nudge when you've already walked enough. Your steps stay on this phone.")
                    .font(AnchorFont.body)
                    .foregroundStyle(AnchorColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: AnchorSpacing.xs) {
                    Button("Allow") {}.buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                    Button("Not now") {}.buttonStyle(.anchorQuiet)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, AnchorSpacing.sm)
            }
            .padding(AnchorSpacing.xl)
            .background(AnchorColor.surface, in: RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: AnchorRadius.hero, style: .continuous).strokeBorder(AnchorColor.border))
        }
    }

    // MARK: 8. Program

    private var program: some View {
        VStack(alignment: .leading, spacing: AnchorSpacing.lg) {
            caption("8 · Program")
            Text("Sets × reps; timed holds in seconds. Arrows go from easier to harder.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
            ForEach(HomeProgram.days) { day in
                VStack(alignment: .leading, spacing: 0) {
                    AnchorSectionHeader(title: day.name)
                    ForEach(day.exercises) { exercise in
                        AnchorRow(title: exercise.name, detail: [exercise.target, exercise.ladder].compactMap { $0 }.joined(separator: " · "))
                        AnchorHairline()
                    }
                }
            }
        }
    }

    // MARK: Helpers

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

    private func field(_ value: String?, placeholder: String = "") -> some View {
        Text(value ?? placeholder)
            .multilineTextAlignment(.center)
            .frame(minWidth: 44)
            .anchorField()
            .foregroundStyle(value == nil ? AnchorColor.textSecondary : AnchorColor.textPrimary)
    }

    private func unit(_ text: String) -> some View {
        Text(text).font(AnchorFont.caption).foregroundStyle(AnchorColor.textSecondary)
    }

    private static func time(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }
}

/// The proposed no-equipment program (PLAN-016), as sample data for the mock-ups.
private enum HomeProgram {
    struct Exercise: Identifiable {
        let name: String
        let sets: Int
        let range: String
        var isTimed = false
        var perSide: String? = nil
        var ladder: String? = nil
        var id: String { name }

        var target: String {
            ["\(sets) × \(range)\(isTimed ? " s" : "")", perSide].compactMap { $0 }.joined(separator: " ")
        }
    }

    struct Day: Identifiable {
        let name: String
        let exercises: [Exercise]
        var id: String { name }
    }

    static let days: [Day] = [
        Day(name: "Upper A", exercises: [
            Exercise(name: "Push-up", sets: 3, range: "8–15", ladder: "incline → push-up → decline → archer"),
            Exercise(name: "Pike push-up", sets: 3, range: "6–12", ladder: "pike → elevated pike"),
            Exercise(name: "Chair dip", sets: 3, range: "8–15", ladder: "bent knees → straight legs"),
            Exercise(name: "Doorway towel row", sets: 3, range: "8–12", ladder: "upright → leaning further back"),
            Exercise(name: "Plank", sets: 3, range: "30–60", isTimed: true),
        ]),
        Day(name: "Lower A", exercises: [
            Exercise(name: "Squat", sets: 3, range: "12–20", ladder: "squat → pause squat → jump squat"),
            Exercise(name: "Reverse lunge", sets: 3, range: "8–12", perSide: "each leg"),
            Exercise(name: "Glute bridge", sets: 3, range: "12–20", ladder: "both legs → single leg"),
            Exercise(name: "Calf raise", sets: 3, range: "15–25", ladder: "both → single leg"),
            Exercise(name: "Dead bug", sets: 3, range: "8–12", perSide: "each side"),
        ]),
        Day(name: "Upper B", exercises: [
            Exercise(name: "Diamond push-up", sets: 3, range: "6–12", ladder: "incline → floor"),
            Exercise(name: "Doorway towel row", sets: 3, range: "8–12"),
            Exercise(name: "Pike push-up", sets: 3, range: "6–12"),
            Exercise(name: "Superman", sets: 3, range: "10–15"),
            Exercise(name: "Side plank", sets: 2, range: "20–40", isTimed: true, perSide: "each side"),
        ]),
        Day(name: "Lower B", exercises: [
            Exercise(name: "Split squat, back foot on a chair", sets: 3, range: "8–12", perSide: "each leg"),
            Exercise(name: "Single-leg Romanian deadlift", sets: 3, range: "8–12", perSide: "each leg"),
            Exercise(name: "Wall sit", sets: 3, range: "30–60", isTimed: true),
            Exercise(name: "Single-leg glute bridge", sets: 3, range: "8–12", perSide: "each leg"),
            Exercise(name: "Hollow hold", sets: 3, range: "20–40", isTimed: true),
        ]),
    ]
}

#Preview("Home & walks") {
    NavigationStack { ScrollView { HomeWalksGallery().padding() }.anchorScreen() }
}
#endif
