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

    // MARK: - Bindings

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
