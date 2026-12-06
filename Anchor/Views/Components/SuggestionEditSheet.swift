import SwiftUI

struct SuggestionEditSheet: View {
    let suggestion: RoutineSuggestion
    let initialGymHour: Int
    let initialSnoozeMinutes: Int
    var onSave: (_ gymHour: Int?, _ snoozeMinutes: Int?) -> Void
    var onCancel: () -> Void
    /// PLAN-008 kinds: the proposed change, as edited here.
    var onSaveSubject: (ObservationSubject) -> Void = { _ in }

    @State private var gymHour: Int
    @State private var snoozeMinutes: Int
    @State private var sessionMinutes = 60
    @State private var preferredTime: GoalPreferredTime = .morning

    init(
        suggestion: RoutineSuggestion,
        initialGymHour: Int,
        initialSnoozeMinutes: Int,
        onSave: @escaping (_ gymHour: Int?, _ snoozeMinutes: Int?) -> Void,
        onCancel: @escaping () -> Void,
        onSaveSubject: @escaping (ObservationSubject) -> Void = { _ in }
    ) {
        self.suggestion = suggestion
        self.initialGymHour = initialGymHour
        self.initialSnoozeMinutes = initialSnoozeMinutes
        self.onSave = onSave
        self.onCancel = onCancel
        self.onSaveSubject = onSaveSubject
        switch suggestion.subject {
        case let .goalSessionMinutes(_, _, _, to): _sessionMinutes = State(initialValue: to)
        case let .goalPreferredTime(_, _, _, to): _preferredTime = State(initialValue: to)
        default: break
        }
        let defaultGym = initialGymHour > 9 ? SuggestionPolicy.defaultMorningGymHour : initialGymHour
        _gymHour = State(initialValue: min(11, max(5, defaultGym)))
        _snoozeMinutes = State(initialValue: max(SuggestionPolicy.defaultSnoozeMinutes, initialSnoozeMinutes))
    }

    var body: some View {
        NavigationStack {
            AnchorForm {
                Section {
                    Text(suggestion.reason)
                    Text(suggestion.confidenceCopy)
                        .font(AnchorFont.footnote)
                        .foregroundStyle(AnchorColor.textSecondary)
                }

                if let subject = suggestion.subject {
                    executionEditor(subject)
                } else {
                switch suggestion.editTarget {
                case .gymReminderTime:
                    AnchorFormSection("Gym reminder") {
                        Stepper(
                            "\(gymHour):00",
                            value: $gymHour,
                            in: 5...11
                        )
                        .accessibilityIdentifier("evidence.edit.gymHour")
                    }
                case .notificationSettings:
                    AnchorFormSection("Snooze") {
                        Stepper(
                            "\(snoozeMinutes) minutes",
                            value: $snoozeMinutes,
                            in: 15...90,
                            step: 15
                        )
                        .accessibilityIdentifier("evidence.edit.snooze")
                    }
                case .insightsOnly:
                    Section {
                        Text("This stays a preference. Anchor will not move evenings on its own.")
                            .font(AnchorFont.subheadline)
                            .foregroundStyle(AnchorColor.textSecondary)
                    }
                case .goalSettings:
                    EmptyView()
                }
                }
            }
            .navigationTitle("Edit experiment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Try it") {
                        if let subject = suggestion.subject { return onSaveSubject(edited(subject)) }
                        switch suggestion.editTarget {
                        case .gymReminderTime:
                            onSave(gymHour, nil)
                        case .notificationSettings:
                            onSave(nil, snoozeMinutes)
                        case .insightsOnly, .goalSettings:
                            onSave(nil, nil)
                        }
                    }
                    .accessibilityIdentifier("evidence.edit.save")
                }
            }
        }
    }

    // MARK: - PLAN-008

    @ViewBuilder
    private func executionEditor(_ subject: ObservationSubject) -> some View {
        switch subject {
        case let .goalSessionMinutes(_, goal, from, to):
            AnchorFormSection("\(goal) sessions") {
                // Steps from the proposal keep quarter hours; never past the 4 h cap.
                Stepper(
                    "\(sessionMinutes) min",
                    value: $sessionMinutes,
                    in: min(to, from + 15)...max(to, SuggestionPolicy.maxSessionMinutes),
                    step: 15
                )
                .accessibilityIdentifier("evidence.edit.sessionMinutes")
                Text("Now \(from) min. Only new plans use the new length.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        case let .goalPreferredTime(_, goal, from, _):
            AnchorFormSection("\(goal) best time") {
                Picker("Best time", selection: $preferredTime) {
                    ForEach([GoalPreferredTime.morning, .afternoon, .evening].filter { $0 != from }) { time in
                        Text(time.displayName).tag(time)
                    }
                }
                .anchorSegmentedPicker()
                .accessibilityIdentifier("evidence.edit.preferredTime")
                Text("Now \(from.displayName.lowercased()). Only new plans use it.")
                    .font(AnchorFont.footnote)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        case .reminderKind:
            Section {
                Text(suggestion.proposedAction)
                    .font(AnchorFont.subheadline)
                    .foregroundStyle(AnchorColor.textSecondary)
            }
        }
    }

    private func edited(_ subject: ObservationSubject) -> ObservationSubject {
        switch subject {
        case let .goalSessionMinutes(id, goal, from, _):
            return .goalSessionMinutes(goalID: id, goalTitle: goal, from: from, to: sessionMinutes)
        case let .goalPreferredTime(id, goal, from, _):
            return .goalPreferredTime(goalID: id, goalTitle: goal, from: from, to: preferredTime)
        case .reminderKind:
            return subject
        }
    }
}
