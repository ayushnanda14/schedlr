import SwiftUI
import SwiftData

struct NotificationSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: NotificationStatus?
    @State private var alarmAuthorization: AlarmAuthorization = BriefingAlarmScheduler.systemClient?.authorization ?? .notDetermined
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) private var preferences: [NotificationPreferences]
    /// "Count my steps" asks here first, then iOS asks for Motion & Fitness (PLAN-016 task 5).
    @State private var showStepsExplainer = false
    /// Nil where there's no real pedometer (tests).
    @State private var stepsAccess: StepCountAccess?

    @Query(filter: #Predicate<SleepSchedule> { $0.isDeleted == false }, sort: \SleepSchedule.createdAt)
    private var sleepSchedules: [SleepSchedule]

    private var prefs: NotificationPreferences? { preferences.first }

    private var windDownTime: String {
        let start = (sleepSchedules.first?.plan ?? SleepPlan.default).windDownStart
        return String(format: "%02d:%02d", start.hour, start.minute)
    }

    var body: some View {
        AnchorForm {
            statusSection
            if let prefs {
                briefingSection(prefs)
                quietHoursSection(prefs)
                remindersSection(prefs)
                walksSection(prefs)
            }
            AnchorFormSection {
                Text("Local reminders only. Workout, movement, walk, and task pings pause in Away mode. Bedtime and the morning briefing still come. Quiet hours delay other reminders instead of stacking them.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(AnchorColor.background, for: .navigationBar)
        .onAppear {
            NotificationScheduler.ensurePreferences(in: modelContext)
        }
        .sheet(isPresented: $showStepsExplainer) {
            StepCountExplainer(
                onAllow: { Task { await allowStepCounting() } },
                onNotNow: { showStepsExplainer = false }
            )
            .presentationDetents([.medium, .large])
        }
        .task { await loadStatus() }
        .onChange(of: scenePhase) { _, phase in
            // Returning from iOS Settings may have changed permission.
            if phase == .active { Task { await loadStatus() } }
        }
    }

    // MARK: - Status

    @ViewBuilder
    private var statusSection: some View {
        AnchorFormSection("Status") {
            if let status {
                VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                    Text(statusTitle(status.state))
                    Text(statusDetail(status))
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
                switch status.state {
                case .deniedInSettings:
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                case .notAskedYet:
                    Button("Allow reminders") {
                        Task {
                            await NotificationScheduler.requestAuthorization(context: modelContext)
                            await loadStatus()
                        }
                    }
                case .on, .allRemindersOff:
                    EmptyView()
                }
            } else {
                Text("Checking…")
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }

    private func statusTitle(_ state: NotificationStatus.State) -> String {
        switch state {
        case .on: return "Reminders are on"
        case .notAskedYet: return "Reminders aren't set up yet"
        case .deniedInSettings: return "Reminders are off in iOS Settings"
        case .allRemindersOff: return "All reminder types are off"
        }
    }

    private func statusDetail(_ status: NotificationStatus) -> String {
        switch status.state {
        case .on:
            guard let next = status.nextReminderAt else { return "Nothing is scheduled right now." }
            return "Next reminder: \(next.formatted(.dateTime.weekday(.abbreviated).hour().minute()))."
        case .notAskedYet:
            return "Anchor needs permission before it can remind you."
        case .deniedInSettings:
            return "Anchor can't remind you until notifications are allowed for it."
        case .allRemindersOff:
            return "Turn on a reminder type below to get reminders."
        }
    }

    private func loadStatus() async {
        status = await NotificationScheduler.status(context: modelContext)
        alarmAuthorization = BriefingAlarmScheduler.systemClient?.authorization ?? .notDetermined
        stepsAccess = MotionStepCounter.system?.access
        // Motion & Fitness turned off in iOS Settings since: step counting goes back off.
        if stepsAccess == .denied || stepsAccess == .unavailable, let prefs, prefs.stepCountEnabled {
            prefs.stepCountEnabled = false
            save(prefs)
        }
    }

    /// Allow on the explainer: the first query shows the iOS prompt. No steps, no step counting.
    private func allowStepCounting() async {
        showStepsExplainer = false
        let steps = await MotionStepCounter.system?.stepsToday(now: Date(), calendar: .current)
        stepsAccess = MotionStepCounter.system?.access
        guard let prefs else { return }
        prefs.stepCountEnabled = steps != nil
        save(prefs)
    }

    // MARK: - Morning briefing (PLAN-007)

    static let briefingOffsets = [0, 10, 15, 20, 30, 45, 60]

    private func briefingSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection("Morning briefing") {
            Toggle("Morning briefing", isOn: boolBinding(\.briefingEnabled, on: prefs))
                .accessibilityHint("One notification at wake with what today holds")
            if prefs.briefingEnabled {
                Picker("Arrives", selection: intBinding(\.briefingOffsetMinutes, on: prefs)) {
                    ForEach(Self.briefingOffsets, id: \.self) { minutes in
                        Text(minutes == 0 ? "At wake" : "\(minutes) min after wake").tag(minutes)
                    }
                }
                Toggle("Wake alarm", isOn: alarmBinding(prefs))
                    .accessibilityHint("A real alarm at briefing time")
                    .accessibilityIdentifier("settings.wakeAlarm")
                if prefs.briefingAlarmEnabled {
                    alarmStatus
                }
            }
            Text(briefingFootnote)
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }

    @ViewBuilder
    private var alarmStatus: some View {
        switch alarmAuthorization {
        case .authorized:
            Text("The alarm rings at your briefing time. iOS says alarms sound in silent mode and during a Focus; until you've checked that on this phone, keep your usual alarm as well.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        case .notDetermined:
            Button("Allow alarms") {
                Task { await allowAlarms() }
            }
        case .denied:
            VStack(alignment: .leading, spacing: AnchorSpacing.xs) {
                Text("Alarms are off for Anchor in iOS Settings")
                Text("The briefing notification still comes.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Button("Open iOS Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
        }
    }

    private var briefingFootnote: String {
        "The briefing follows your wake time and moves later after late work, never earlier. Quiet hours don't move it. "
            + "It only knows what's in Anchor. In Away mode the briefing still comes; the alarm doesn't. "
            + "Times move when Anchor runs, so a change made overnight with the app closed can't move them."
    }

    /// Choosing in Settings counts as answering the one-time card, so it won't ask again.
    private func alarmBinding(_ prefs: NotificationPreferences) -> Binding<Bool> {
        Binding(
            get: { prefs.briefingAlarmEnabled },
            set: { value in
                prefs.briefingAlarmEnabled = value
                prefs.briefingAlarmCardAnswered = true
                save(prefs)
                if value, alarmAuthorization == .notDetermined {
                    Task { await allowAlarms() }
                }
            }
        )
    }

    private func allowAlarms() async {
        guard let client = BriefingAlarmScheduler.systemClient else { return }
        alarmAuthorization = await BriefingAlarmScheduler.requestAuthorization(client: client)
        await NotificationScheduler.refresh(context: modelContext)
        await loadStatus()
    }

    private func quietHoursSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection("Quiet hours") {
            Toggle("Pause workout, movement, and task pings", isOn: boolBinding(\.quietHoursEnabled, on: prefs))
            if prefs.quietHoursEnabled {
                DatePicker(
                    "Starts",
                    selection: timeBinding(
                        hour: intBinding(\.quietHoursStartHour, on: prefs),
                        minute: intBinding(\.quietHoursStartMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
                DatePicker(
                    "Ends",
                    selection: timeBinding(
                        hour: intBinding(\.quietHoursEndHour, on: prefs),
                        minute: intBinding(\.quietHoursEndMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
            }
        }
    }

    private func remindersSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection("Reminder types") {
            Toggle("Workout reminders", isOn: boolBinding(\.gymEnabled, on: prefs))
            if prefs.gymEnabled {
                DatePicker(
                    "Workout time",
                    selection: timeBinding(
                        hour: intBinding(\.gymHour, on: prefs),
                        minute: intBinding(\.gymMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
            }

            Toggle("Planned blocks", isOn: boolBinding(\.blockRemindersEnabled, on: prefs))
                .accessibilityHint("A reminder 10 minutes before each block on your timeline")

            Toggle("Remind me once more", isOn: boolBinding(\.followUpEnabled, on: prefs))
                .accessibilityIdentifier("notifications.followUp.toggle")
            Text("If you don't respond to a workout or block reminder, Anchor asks once more after 20 minutes.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)

            Toggle("Movement breaks", isOn: boolBinding(\.movementEnabled, on: prefs))
            Toggle("Batch low-priority reminders", isOn: boolBinding(\.batchLowPriority, on: prefs))

            Toggle("Bedtime wind-down", isOn: boolBinding(\.bedtimeEnabled, on: prefs))
            if prefs.bedtimeEnabled {
                // One source of bedtime (PLAN-005): the reminder follows the sleep schedule.
                NavigationLink {
                    SleepSettingsView()
                } label: {
                    LabeledContent("Fires at wind-down", value: windDownTime)
                }
            }

            Toggle("Periodic tasks", isOn: boolBinding(\.periodicTasksEnabled, on: prefs))
            if prefs.periodicTasksEnabled {
                DatePicker(
                    "Task reminder",
                    selection: timeBinding(
                        hour: intBinding(\.periodicTaskHour, on: prefs),
                        minute: intBinding(\.periodicTaskMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
            }
        }
    }

    // MARK: - Walks (PLAN-016)

    private func walksSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection("Walks", footer: prefs.walkEnabled ? stepsFootnote : nil) {
            Toggle("Walk reminders", isOn: boolBinding(\.walkEnabled, on: prefs))
                .accessibilityIdentifier("notifications.walk.toggle")
            if prefs.walkEnabled {
                Stepper(value: intBinding(\.walkStepTarget, on: prefs), in: 7000...10000, step: 500) {
                    Text("Step target: \(prefs.walkStepTarget.formatted())")
                }
                .accessibilityValue("\(prefs.walkStepTarget.formatted()) steps")
                DatePicker(
                    "After lunch",
                    selection: timeBinding(
                        hour: intBinding(\.walkFirstHour, on: prefs),
                        minute: intBinding(\.walkFirstMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
                DatePicker(
                    "Evening",
                    selection: timeBinding(
                        hour: intBinding(\.walkSecondHour, on: prefs),
                        minute: intBinding(\.walkSecondMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
                Toggle("Count my steps", isOn: Binding(
                    get: { prefs.stepCountEnabled },
                    set: { value in
                        if value {
                            showStepsExplainer = true
                        } else {
                            prefs.stepCountEnabled = false
                            save(prefs)
                        }
                    }
                ))
                .accessibilityIdentifier("notifications.walk.steps")
                if stepsAccess == .denied {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }
        }
    }

    private var stepsFootnote: String {
        switch stepsAccess {
        case .denied: "Turn on Motion & Fitness for Anchor in Settings to count steps."
        case .unavailable: "This iPhone can't count steps."
        case .authorized, .notDetermined, nil:
            "Anchor reads today's step count from your iPhone's motion sensor. It stays on this phone."
        }
    }

    private func boolBinding(
        _ keyPath: ReferenceWritableKeyPath<NotificationPreferences, Bool>,
        on prefs: NotificationPreferences
    ) -> Binding<Bool> {
        Binding(
            get: { prefs[keyPath: keyPath] },
            set: { value in
                prefs[keyPath: keyPath] = value
                save(prefs)
            }
        )
    }

    private func intBinding(
        _ keyPath: ReferenceWritableKeyPath<NotificationPreferences, Int>,
        on prefs: NotificationPreferences
    ) -> Binding<Int> {
        Binding(
            get: { prefs[keyPath: keyPath] },
            set: { value in
                prefs[keyPath: keyPath] = value
                save(prefs)
            }
        )
    }

    private func timeBinding(hour: Binding<Int>, minute: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: hour.wrappedValue, minute: minute.wrappedValue))
                    ?? Date()
            },
            set: { date in
                hour.wrappedValue = Calendar.current.component(.hour, from: date)
                minute.wrappedValue = Calendar.current.component(.minute, from: date)
            }
        )
    }

    private func save(_ prefs: NotificationPreferences) {
        store.persist(prefs)
        Task {
            await NotificationScheduler.refresh(context: modelContext)
            await loadStatus()
        }
    }
}

/// Before the iOS Motion & Fitness prompt (PLAN-016 gallery screen 7).
private struct StepCountExplainer: View {
    let onAllow: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        ScrollView {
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
                    Button("Allow", action: onAllow)
                        .buttonStyle(AnchorButtonStyle(kind: .primary, fullWidth: true))
                        .accessibilityIdentifier("steps.allow")
                    Button("Not now", action: onNotNow)
                        .buttonStyle(.anchorQuiet)
                        .accessibilityIdentifier("steps.notNow")
                }
                .frame(maxWidth: .infinity)
                .padding(.top, AnchorSpacing.sm)
            }
            .padding(AnchorSpacing.xl)
        }
        .background(AnchorColor.surface)
    }
}

#Preview {
    NavigationStack {
        NotificationSettingsView()
    }
    .anchorPreview()
}
