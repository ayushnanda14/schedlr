#if DEBUG
import SwiftUI

/// PLAN-016 task 2: mock-ups of home training and daily walks, for the user's OK before
/// anything real is built. Sample values only; it never reads or writes the store.
/// Section ids for `-anchor-gallery-scroll`: train, walkrow, walknotify, walksettings, explainer.
/// The home program sections (2, 3, 8) went with the program in PLAN-019 task 6.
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
            walkRows.id("walkrow")
            walkNotifications.id("walknotify")
            walkSettings.id("walksettings")
            motionExplainer.id("explainer")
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

    private static func time(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }
}

#Preview("Home & walks") {
    NavigationStack { ScrollView { HomeWalksGallery().padding() }.anchorScreen() }
}
#endif
