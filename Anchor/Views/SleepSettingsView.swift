import SwiftUI
import SwiftData

/// Sleep schedule (PLAN-005 step 2): the protected window the planner works around, and the
/// source of the bedtime reminder.
struct SleepSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LocalSwiftDataStore.self) private var store
    @Query(filter: #Predicate<SleepSchedule> { $0.isDeleted == false }, sort: \SleepSchedule.createdAt)
    private var schedules: [SleepSchedule]
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false })
    private var preferences: [NotificationPreferences]

    var body: some View {
        AnchorForm {
            if let schedule = schedules.first {
                nightSection(schedule)
                protectionSection(schedule)
                reminderSection(schedule)
                if let prefs = preferences.first {
                    wakeCheckSection(prefs)
                    sleepQuestionSection(prefs)
                }
            }
        }
        .navigationTitle("Sleep")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if schedules.isEmpty {
                SeedData.ensureSleepSchedule(in: modelContext)
                store.save()
            }
        }
    }

    private func nightSection(_ schedule: SleepSchedule) -> some View {
        AnchorFormSection(
            "Night",
            footer: "Nothing is planned from the start of wind-down until you wake."
        ) {
            DatePicker(
                "Bedtime",
                selection: timeBinding(\.bedtimeHour, \.bedtimeMinute, on: schedule),
                displayedComponents: .hourAndMinute
            )
            DatePicker(
                "Wake time",
                selection: timeBinding(\.wakeHour, \.wakeMinute, on: schedule),
                displayedComponents: .hourAndMinute
            )
        }
    }

    private func protectionSection(_ schedule: SleepSchedule) -> some View {
        AnchorFormSection(
            "Protection",
            footer: "After late work, bedtime moves later by up to \(TodayFormat.duration(minutes: schedule.maxLateShiftMinutes)). Your wake time only moves if you'd otherwise sleep less than the minimum."
        ) {
            Stepper(
                "Minimum sleep: \(TodayFormat.duration(minutes: schedule.minimumSleepMinutes))",
                value: intBinding(\.minimumSleepMinutes, on: schedule),
                in: 300...600,
                step: 30
            )
            Stepper(
                "Wind-down: \(TodayFormat.duration(minutes: schedule.windDownMinutes))",
                value: intBinding(\.windDownMinutes, on: schedule),
                in: 0...120,
                step: 15
            )
            Stepper(
                "Later after late work: up to \(TodayFormat.duration(minutes: schedule.maxLateShiftMinutes))",
                value: intBinding(\.maxLateShiftMinutes, on: schedule),
                in: 0...180,
                step: 15
            )
        }
    }

    private func reminderSection(_ schedule: SleepSchedule) -> some View {
        let start = schedule.plan.windDownStart
        let time = String(format: "%02d:%02d", start.hour, start.minute)
        let on = preferences.first?.bedtimeEnabled ?? false
        return AnchorFormSection(
            "Reminder",
            footer: on
                ? "The wind-down reminder fires at \(time). Turn it off in Notifications."
                : "The wind-down reminder is off. Turn it on in Notifications."
        ) {
            LabeledContent("Wind-down starts", value: time)
        }
    }

    private func wakeCheckSection(_ prefs: NotificationPreferences) -> some View {
        let alarmOn = prefs.briefingEnabled && prefs.briefingAlarmEnabled
        return AnchorFormSection(
            "Wake check",
            footer: "After your wake alarm, Anchor asks if you're up. If you don't answer, a second alarm rings 5 minutes later."
                + (alarmOn ? "" : " Turn on the wake alarm to use this.")
        ) {
            Toggle("Ask if I'm up", isOn: prefsBinding(\.wakeCheckEnabled, on: prefs))
                .accessibilityIdentifier("sleep.wakeCheck.toggle")
            if prefs.wakeCheckEnabled {
                Stepper(
                    "Ask after \(prefs.wakeCheckDelayMinutes) min",
                    value: prefsBinding(\.wakeCheckDelayMinutes, on: prefs),
                    in: NotificationPlanner.wakeCheckDelayRange,
                    step: 5
                )
                .accessibilityIdentifier("sleep.wakeCheck.delay")
            }
        }
        .disabled(!alarmOn)
    }

    private func sleepQuestionSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection(
            footer: "If last night's bedtime isn't logged, Anchor asks in the morning."
                + (prefs.briefingEnabled ? "" : " Turn on the morning briefing to use this.")
        ) {
            Toggle("Ask when I got to sleep", isOn: prefsBinding(\.sleepQuestionEnabled, on: prefs))
                .accessibilityIdentifier("sleep.sleepQuestion.toggle")
        }
        .disabled(!prefs.briefingEnabled)
    }

    // MARK: - Bindings

    private func prefsBinding<Value>(_ keyPath: ReferenceWritableKeyPath<NotificationPreferences, Value>, on prefs: NotificationPreferences) -> Binding<Value> {
        Binding(
            get: { prefs[keyPath: keyPath] },
            set: { value in
                prefs[keyPath: keyPath] = value
                store.persist(prefs)
                NotificationScheduler.refreshSoon(context: modelContext)
            }
        )
    }

    private func intBinding(_ keyPath: ReferenceWritableKeyPath<SleepSchedule, Int>, on schedule: SleepSchedule) -> Binding<Int> {
        Binding(
            get: { schedule[keyPath: keyPath] },
            set: { value in
                schedule[keyPath: keyPath] = value
                commit(schedule)
            }
        )
    }

    private func timeBinding(
        _ hour: ReferenceWritableKeyPath<SleepSchedule, Int>,
        _ minute: ReferenceWritableKeyPath<SleepSchedule, Int>,
        on schedule: SleepSchedule
    ) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: schedule[keyPath: hour], minute: schedule[keyPath: minute])) ?? Date()
            },
            set: { date in
                schedule[keyPath: hour] = Calendar.current.component(.hour, from: date)
                schedule[keyPath: minute] = Calendar.current.component(.minute, from: date)
                commit(schedule)
            }
        )
    }

    private func commit(_ schedule: SleepSchedule) {
        store.persist(schedule)
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}

#Preview {
    NavigationStack { SleepSettingsView() }
        .anchorPreview()
}
