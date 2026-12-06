import SwiftUI
import SwiftData

struct InsightsView: View {
    @Environment(LocalSwiftDataStore.self) private var store
    @Query(filter: #Predicate<LearnedPreference> { $0.isDeleted == false }) private var preferenceRows: [LearnedPreference]
    @Query(filter: #Predicate<SuggestionPreferences> { $0.isDeleted == false }) private var typeRows: [SuggestionPreferences]

    @State private var observations: [RoutineObservation] = []
    @State private var confirmResetAll = false

    private var coordinator: SuggestionCoordinator { SuggestionCoordinator(store: store) }
    private var typePrefs: SuggestionPreferences {
        if let existing = typeRows.first(where: { !$0.isDeleted && $0.syncStatus != .pendingDelete }) {
            return existing
        }
        return coordinator.suggestionPreferences()
    }
    private var preferences: [LearnedPreference] {
        preferenceRows.filter { !$0.isDeleted && $0.syncStatus != .pendingDelete && $0.isEnabled }
    }

    var body: some View {
        AnchorForm {
            observationsSection
            preferencesSection
            typesSection
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            _ = coordinator.suggestionPreferences()
            observations = coordinator.currentObservations()
        }
        .alert("Reset learned assumptions?", isPresented: $confirmResetAll) {
            Button("Reset", role: .destructive) {
                coordinator.resetAllLearnedAssumptions()
                observations = coordinator.currentObservations()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Experiments you accepted will be forgotten. Reminder settings and goal times go back to what they were before, unless you've changed them yourself since.")
        }
    }

    @ViewBuilder
    private var observationsSection: some View {
        Section {
            if observations.isEmpty {
                Text("No repeating patterns yet. Anchor only suggests after enough local evidence.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            } else {
                ForEach(observations) { observation in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(observation.kind.displayName)
                            .font(AnchorFont.body)
                            .foregroundStyle(AnchorColor.textPrimary)
                        Text(observation.reason)
                            .font(AnchorFont.subheadline)
                            .foregroundStyle(AnchorColor.textPrimary)
                        Text("\(observation.confidence.displayName). \(observation.confidenceCopy)")
                            .font(AnchorFont.caption)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } header: {
            AnchorSectionHeader(title: "Current evidence")
        } footer: {
            Text("These are facts from your local history, not labels about who you are.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }

    @ViewBuilder
    private var preferencesSection: some View {
        Section {
            if preferences.isEmpty {
                Text("No accepted experiments yet.")
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            } else {
                ForEach(preferences, id: \.persistentModelID) { preference in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(preference.key.displayName)
                            .font(AnchorFont.body)
                            .foregroundStyle(AnchorColor.textPrimary)
                        if !preference.explanation.isEmpty {
                            Text(preference.explanation)
                                .font(AnchorFont.caption)
                                .foregroundStyle(AnchorColor.textSecondary)
                        }
                        Button("Reset", role: .destructive) {
                            coordinator.reset(preference)
                            observations = coordinator.currentObservations()
                        }
                        .accessibilityIdentifier("insights.reset.\(preference.key.rawValue).\(preference.id.uuidString)")
                    }
                }
            }

            if !preferences.isEmpty {
                Button("Reset all learned assumptions", role: .destructive) {
                    confirmResetAll = true
                }
                .accessibilityIdentifier("insights.resetAll")
            }
        } header: {
            AnchorSectionHeader(title: "Learned assumptions")
        } footer: {
            Text("Manual settings always win. Resetting forgets an experiment without changing the rest of your day.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }

    private var typesSection: some View {
        Section {
            Toggle("Morning gym", isOn: Binding(
                get: { typePrefs.morningGymEnabled },
                set: { typePrefs.morningGymEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            Toggle("Evening pressure", isOn: Binding(
                get: { typePrefs.eveningPressureEnabled },
                set: { typePrefs.eveningPressureEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            Toggle("Repeated snooze", isOn: Binding(
                get: { typePrefs.repeatedSnoozeEnabled },
                set: { typePrefs.repeatedSnoozeEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            // PLAN-008 execution patterns.
            Toggle(ObservationKind.sessionOverrun.displayName, isOn: Binding(
                get: { typePrefs.sessionOverrunEnabled },
                set: { typePrefs.sessionOverrunEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            .accessibilityIdentifier("insights.type.sessionOverrun")
            Toggle(ObservationKind.timeOfDayFit.displayName, isOn: Binding(
                get: { typePrefs.timeOfDayFitEnabled },
                set: { typePrefs.timeOfDayFitEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            .accessibilityIdentifier("insights.type.timeOfDayFit")
            Toggle(ObservationKind.workoutAfterLateWork.displayName, isOn: Binding(
                get: { typePrefs.workoutAfterLateWorkEnabled },
                set: { typePrefs.workoutAfterLateWorkEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            .accessibilityIdentifier("insights.type.workoutAfterLateWork")
            Toggle(ObservationKind.ignoredReminders.displayName, isOn: Binding(
                get: { typePrefs.ignoredRemindersEnabled },
                set: { typePrefs.ignoredRemindersEnabled = $0; coordinator.persistSuggestionPreferences() }
            ))
            .accessibilityIdentifier("insights.type.ignoredReminders")
        } header: {
            AnchorSectionHeader(title: "Suggestion types")
        } footer: {
            Text("Turn a type off to stop that experiment from appearing on Today.")
                .font(AnchorFont.footnote)
                .foregroundStyle(AnchorColor.textSecondary)
        }
    }
}

#Preview {
    NavigationStack {
        InsightsView()
    }
    .anchorPreview()
}
