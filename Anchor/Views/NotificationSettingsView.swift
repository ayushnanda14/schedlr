import SwiftUI
import SwiftData

struct NotificationSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LocalSwiftDataStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: NotificationStatus?
    @Query(filter: #Predicate<NotificationPreferences> { $0.isDeleted == false }) private var preferences: [NotificationPreferences]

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
                quietHoursSection(prefs)
                remindersSection(prefs)
            }
            AnchorFormSection {
                Text("Local reminders only. Gym, movement, and task pings pause in Away mode. Bedtime still fires. Quiet hours delay other reminders instead of stacking them.")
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
    }

    private func quietHoursSection(_ prefs: NotificationPreferences) -> some View {
        AnchorFormSection("Quiet hours") {
            Toggle("Pause gym, movement, and task pings", isOn: boolBinding(\.quietHoursEnabled, on: prefs))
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
            Toggle("Gym day", isOn: boolBinding(\.gymEnabled, on: prefs))
            if prefs.gymEnabled {
                DatePicker(
                    "Gym time",
                    selection: timeBinding(
                        hour: intBinding(\.gymHour, on: prefs),
                        minute: intBinding(\.gymMinute, on: prefs)
                    ),
                    displayedComponents: .hourAndMinute
                )
            }

            Toggle("Planned blocks", isOn: boolBinding(\.blockRemindersEnabled, on: prefs))
                .accessibilityHint("A reminder 10 minutes before each block on your timeline")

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

#Preview {
    NavigationStack {
        NotificationSettingsView()
    }
    .anchorPreview()
}
