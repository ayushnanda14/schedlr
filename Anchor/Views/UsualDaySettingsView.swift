import SwiftUI
import SwiftData

/// Settings → My usual day (PLAN-019 task 7, gallery screen 6): one row per weekday, each
/// opening its editor. The seven defaults are made the first time this opens, not at launch.
struct UsualDaySettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<UsualDay> { $0.isDeleted == false }) private var days: [UsualDay]

    /// Monday first, as the gallery shows it.
    private var ordered: [UsualDay] {
        days.sorted { ($0.weekday + 5) % 7 < ($1.weekday + 5) % 7 }
    }

    var body: some View {
        AnchorForm {
            AnchorFormSection(footer: "Anchor uses this to suggest your day each morning. Nothing is added until you accept.") {
                ForEach(ordered, id: \.persistentModelID) { day in
                    NavigationLink {
                        UsualDayEditor(day: day)
                    } label: {
                        LabeledContent(Self.weekdayName(day.weekday), value: Self.summary(day))
                    }
                    .accessibilityIdentifier("usualDay.\(day.weekday)")
                }
            }
        }
        .navigationTitle("My usual day")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { UsualDay.ensure(in: modelContext) }
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = Calendar.current.weekdaySymbols
        return names.indices.contains(weekday - 1) ? names[weekday - 1] : ""
    }

    /// "Work 10:00 – 19:00" or "Day off", in the phone's 12/24-hour setting.
    static func summary(_ day: UsualDay) -> String {
        guard day.isWorkDay else { return "Day off" }
        let start = UsualDayEditor.date(day.workStartMinute)
        let end = UsualDayEditor.date(day.workEndMinute)
        guard end > start else { return "Work from \(start.formatted(date: .omitted, time: .shortened))" }
        return "Work \((start..<end).formatted(.interval.hour().minute()))"
    }
}

/// One weekday's usual day (gallery screen 6, "Tapping Monday").
private struct UsualDayEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var day: UsualDay
    /// Shown after a start or end that would put the end at or before the start.
    @State private var refusal: String?

    var body: some View {
        AnchorForm {
            AnchorFormSection(footer: refusal) {
                Toggle("Work day", isOn: binding(\.isWorkDay))
                    .accessibilityIdentifier("usualDay.workDay")
                if day.isWorkDay {
                    DatePicker("Start", selection: workTime(\.workStartMinute), displayedComponents: .hourAndMinute)
                    DatePicker("End", selection: workTime(\.workEndMinute), displayedComponents: .hourAndMinute)
                }
                DatePicker("Lunch", selection: time(\.lunchMinute), displayedComponents: .hourAndMinute)
                DatePicker("Dinner", selection: time(\.dinnerMinute), displayedComponents: .hourAndMinute)
                Toggle("Workout", isOn: binding(\.includesWorkout))
                Toggle("Goal sessions", isOn: binding(\.includesGoalSessions))
                Toggle("Wind down", isOn: binding(\.includesWindDown))
            }
        }
        .navigationTitle(UsualDaySettingsView.weekdayName(day.weekday))
        .navigationBarTitleDisplayMode(.inline)
    }

    static func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) ?? .now
    }

    private func binding(_ keyPath: ReferenceWritableKeyPath<UsualDay, Bool>) -> Binding<Bool> {
        Binding(get: { day[keyPath: keyPath] }, set: { day[keyPath: keyPath] = $0; save() })
    }

    private func time(_ keyPath: ReferenceWritableKeyPath<UsualDay, Int>) -> Binding<Date> {
        Binding(
            get: { Self.date(day[keyPath: keyPath]) },
            set: { day[keyPath: keyPath] = Self.minute($0); save() }
        )
    }

    /// Work start or end; work can't run past midnight, so an end at or before the start is refused.
    private func workTime(_ keyPath: ReferenceWritableKeyPath<UsualDay, Int>) -> Binding<Date> {
        Binding(
            get: { Self.date(day[keyPath: keyPath]) },
            set: { date in
                let minute = Self.minute(date)
                let start = keyPath == \UsualDay.workStartMinute ? minute : day.workStartMinute
                let end = keyPath == \UsualDay.workEndMinute ? minute : day.workEndMinute
                guard end > start else {
                    refusal = "Work has to end after it starts."
                    return
                }
                refusal = nil
                day[keyPath: keyPath] = minute
                save()
            }
        )
    }

    private static func minute(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private func save() {
        day.updatedAt = .now
        day.syncStatusRaw = SyncStatus.notSynced.rawValue
        modelContext.saveLogged()
        // The morning briefing names an unaccepted suggested day.
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}
