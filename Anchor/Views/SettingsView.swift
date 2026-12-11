import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(filter: #Predicate<UserProfile> { $0.isDeleted == false }) private var profiles: [UserProfile]
    @Query(filter: #Predicate<SleepSchedule> { $0.isDeleted == false }, sort: \SleepSchedule.createdAt)
    private var sleepSchedules: [SleepSchedule]
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) private var preferences: [NotificationPreferences]
    @Query(
        filter: #Predicate<GymScheduleDay> { $0.isDeleted == false },
        sort: \GymScheduleDay.weekday
    ) private var gymSchedule: [GymScheduleDay]
    @Query(
        filter: #Predicate<PeriodicTask> { $0.isDeleted == false },
        sort: \PeriodicTask.title
    ) private var periodicTasks: [PeriodicTask]

    @Query(filter: #Predicate<DailyChecklistItem> { $0.isDeleted == false }) private var checklistItems: [DailyChecklistItem]

    private var profile: UserProfile? { profiles.first }
    private var prefs: NotificationPreferences? { preferences.first }

    var body: some View {
        NavigationStack {
            AnchorForm {
                if let profile {
                    profileSection(profile)
                    targetsSection(profile)
                    modeSection(profile)
                    trainingPlaceSection(profile)
                }

                sleepSection
                usualDaySection
                checklistSection
                gymScheduleSection
                cadenceSection
                notificationsSection
                #if DEBUG
                AnchorFormSection("Debug") {
                    NavigationLink("Design gallery") { ComponentGallery() }
                }
                #endif
            }
            .navigationTitle("Settings")
            .anchorTabRoot()
            .toolbarBackground(AnchorColor.background, for: .navigationBar)
            .onAppear {
                NotificationScheduler.ensurePreferences(in: modelContext)
                _ = SuggestionCoordinator(store: store).suggestionPreferences()
            }
        }
    }

    private func profileSection(_ profile: UserProfile) -> some View {
        AnchorFormSection("Profile") {
            numberRow("Weight (kg)", value: Binding(
                get: { profile.weightKg },
                set: { profile.weightKg = $0; save(profile) }
            ), range: 40...250, step: 0.5, format: "%.1f")

            numberRow("Height (cm)", value: Binding(
                get: { profile.heightCm },
                set: { profile.heightCm = $0; save(profile) }
            ), range: 120...230, step: 1, format: "%.0f")

            Stepper("Age: \(profile.age)", value: Binding(
                get: { profile.age },
                set: { profile.age = $0; save(profile) }
            ), in: 16...80)

            Picker("Sex", selection: Binding(
                get: { profile.sex },
                set: { profile.sex = $0; save(profile) }
            )) {
                ForEach(Sex.allCases) { sex in
                    Text(sex.displayName).tag(sex)
                }
            }

            numberRow("Activity multiplier", value: Binding(
                get: { profile.activityMultiplier },
                set: { profile.activityMultiplier = $0; save(profile) }
            ), range: 1.1...1.9, step: 0.05, format: "%.2f")
        }
    }

    private func targetsSection(_ profile: UserProfile) -> some View {
        AnchorFormSection("Computed targets") {
            LabeledContent("Protein", value: String(format: "%.0f g", NutritionMath.proteinTargetG(weightKg: profile.weightKg)))
            LabeledContent("Calories", value: String(format: "%.0f kcal", NutritionMath.calorieTarget(profile: profile)))
        }
    }

    private func modeSection(_ profile: UserProfile) -> some View {
        AnchorFormSection("Mode") {
            Picker("Mode", selection: Binding(
                get: { profile.currentMode },
                set: { profile.currentMode = $0; save(profile); refreshNotifications() }
            )) {
                ForEach(AppMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .anchorSegmentedPicker()
        }
    }

    /// Home or gym program (PLAN-016). Switching only changes which exercises show; history stays.
    private func trainingPlaceSection(_ profile: UserProfile) -> some View {
        AnchorFormSection(
            "Where I train",
            footer: "Home uses a no-equipment program on your usual days. Switch to Gym when you join one — your history stays."
        ) {
            Picker("Where I train", selection: Binding(
                get: { profile.trainingPlace },
                set: { profile.trainingPlace = $0; save(profile); refreshNotifications() }
            )) {
                Text("Home").tag(TrainingPlace.home)
                Text("Gym").tag(TrainingPlace.gym)
            }
            .anchorSegmentedPicker()
            .accessibilityIdentifier("settings.trainingPlace")
        }
    }

    private var sleepSection: some View {
        AnchorFormSection("Sleep") {
            NavigationLink {
                SleepSettingsView()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sleep schedule")
                    if let sleep = sleepSchedules.first {
                        Text(sleepSummary(sleep))
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                }
            }
        }
    }

    private var usualDaySection: some View {
        AnchorFormSection("My usual day") {
            NavigationLink("My usual day") { UsualDaySettingsView() }
                .accessibilityIdentifier("settings.usualDay")
        }
    }

    private var checklistSection: some View {
        AnchorFormSection("Checklist") {
            NavigationLink {
                ChecklistSettingsView()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Checklist items")
                    Text("\(checklistItems.filter(\.isActive).count) of \(checklistItems.count) on")
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
            }
            .accessibilityIdentifier("settings.checklist")
        }
    }

    private func sleepSummary(_ sleep: SleepSchedule) -> String {
        let bed = String(format: "%02d:%02d", sleep.bedtimeHour, sleep.bedtimeMinute)
        let wake = String(format: "%02d:%02d", sleep.wakeHour, sleep.wakeMinute)
        return "\(bed)–\(wake) · at least \(TodayFormat.duration(minutes: sleep.minimumSleepMinutes))"
    }

    private var gymScheduleSection: some View {
        AnchorFormSection("Gym schedule") {
            ForEach(sortedSchedule, id: \.persistentModelID) { day in
                Picker(weekdayName(day.weekday), selection: Binding(
                    get: { day.splitDay },
                    set: {
                        day.splitDay = $0
                        save(day)
                        // The fitness goal's days follow the gym schedule (PLAN-006, P4-F).
                        store.ensureFitnessGoal()
                        store.save()
                        refreshNotifications()
                    }
                )) {
                    ForEach(SplitDay.allCases) { split in
                        Text(split.displayName).tag(split)
                    }
                }
            }
        }
    }

    private var cadenceSection: some View {
        AnchorFormSection("Periodic tasks") {
            ForEach(periodicTasks, id: \.persistentModelID) { task in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Title", text: Binding(
                        get: { task.title },
                        set: { task.title = $0 }
                    ))
                    .onSubmit {
                        save(task)
                        refreshNotifications()
                    }
                    Stepper(
                        "Every \(task.cadenceDays) day\(task.cadenceDays == 1 ? "" : "s")",
                        value: Binding(
                            get: { task.cadenceDays },
                            set: { task.cadenceDays = $0; save(task); refreshNotifications() }
                        ),
                        in: 1...30
                    )
                }
            }
        }
    }

    private var notificationsSection: some View {
        AnchorFormSection("Notifications") {
            NavigationLink {
                NotificationSettingsView()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Quiet hours and reminder types")
                    if let prefs {
                        Text(notificationSummary(prefs))
                            .font(AnchorFont.footnote)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                }
            }
        }
    }

    private func notificationSummary(_ prefs: NotificationPreferences) -> String {
        var parts: [String] = []
        if prefs.quietHoursEnabled {
            parts.append(String(
                format: "Quiet %02d:%02d–%02d:%02d",
                prefs.quietHoursStartHour,
                prefs.quietHoursStartMinute,
                prefs.quietHoursEndHour,
                prefs.quietHoursEndMinute
            ))
        }
        let enabled = [
            prefs.gymEnabled,
            prefs.movementEnabled,
            prefs.bedtimeEnabled,
            prefs.periodicTasksEnabled
        ].filter { $0 }.count
        parts.append("\(enabled) types on")
        return parts.joined(separator: " · ")
    }

    private var sortedSchedule: [GymScheduleDay] {
        gymSchedule.sorted { $0.weekday < $1.weekday }
    }

    private func weekdayName(_ weekday: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        let index = max(0, min(symbols.count - 1, weekday - 1))
        return symbols[index]
    }

    private func numberRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: String
    ) -> some View {
        let formatted = String(format: format, value.wrappedValue)
        return Stepper(value: value, in: range, step: step) {
            // At accessibility sizes a trailing value squeezes the title until it breaks
            // mid-word, so title and value share one wrapping line instead.
            if dynamicTypeSize.isAccessibilitySize {
                Text("\(title): \(formatted)")
            } else {
                LabeledContent(title, value: formatted)
            }
        }
    }

    private func save(_ record: any SyncableRecord) {
        store.persist(record)
    }

    private func refreshNotifications() {
        NotificationScheduler.refreshSoon(context: modelContext)
    }
}

#Preview {
    SettingsView()
        .anchorPreview()
}
