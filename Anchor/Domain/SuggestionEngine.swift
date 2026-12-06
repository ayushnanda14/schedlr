import Foundation

/// Maps qualifying observations to one reversible experiment. Does not change the schedule.
struct SuggestionEngine {
    func suggest(observations: [RoutineObservation], context: SuggestionContext) -> RoutineSuggestion? {
        let ranked = observations.enumerated()
            .filter { _, observation in Self.isEligible(observation, context: context) }
            .sorted { lhs, rhs in
                if lhs.element.confidence != rhs.element.confidence {
                    return lhs.element.confidence > rhs.element.confidence
                }
                if lhs.element.kind != rhs.element.kind {
                    return kindRank(lhs.element.kind) < kindRank(rhs.element.kind)
                }
                // Within a pattern, keep the engine's best-first order.
                return lhs.offset < rhs.offset
            }

        guard let observation = ranked.first?.element else { return nil }
        return makeSuggestion(from: observation, context: context)
    }

    /// Switched on, and neither its target nor its whole pattern accepted or set aside.
    static func isEligible(_ observation: RoutineObservation, context: SuggestionContext) -> Bool {
        guard context.enabledKinds.contains(observation.kind) else { return false }
        let keys = [observation.targetKey, observation.kind.wholePatternKey]
        if keys.contains(where: context.acceptedTargets.contains) { return false }
        return !keys.contains { key in (context.suppressedUntilByTarget[key]).map { $0 > context.now } ?? false }
    }

    private func makeSuggestion(from observation: RoutineObservation, context: SuggestionContext) -> RoutineSuggestion {
        let kind = observation.kind
        let title: String
        let proposedAction: String
        switch kind {
        case .morningGymConsistency:
            title = SuggestionCopy.gymTitle
            proposedAction = SuggestionCopy.gymAction(currentHour: context.gymHour, currentMinute: context.gymMinute)
        case .eveningSchedulePressure:
            title = SuggestionCopy.pressureTitle
            proposedAction = SuggestionCopy.pressureAction()
        case .repeatedSnooze:
            title = SuggestionCopy.snoozeTitle
            proposedAction = SuggestionCopy.snoozeAction(
                batchLowPriority: context.batchLowPriority,
                snoozeMinutes: context.snoozeMinutes
            )
        case .sessionOverrun, .timeOfDayFit, .workoutAfterLateWork, .ignoredReminders:
            let copy = Self.executionCopy(observation)
            title = copy.title
            proposedAction = copy.action
        }

        return RoutineSuggestion(
            id: UUID(),
            observationKind: kind,
            title: title,
            reason: observation.reason,
            confidence: observation.confidence,
            confidenceCopy: observation.confidenceCopy,
            proposedAction: proposedAction,
            preferenceKey: kind.preferenceKey,
            editTarget: kind.editTarget,
            subject: observation.subject
        )
    }

    /// Title and action for the PLAN-008 kinds, from what the observation proposes.
    static func executionCopy(_ observation: RoutineObservation) -> (title: String, action: String) {
        switch observation.subject {
        case let .goalSessionMinutes(_, goal, from, to):
            return (SuggestionCopy.overrunTitle(goal: goal), SuggestionCopy.overrunAction(goal: goal, from: from, to: to))
        case let .goalPreferredTime(_, goal, _, to):
            if observation.kind == .workoutAfterLateWork {
                return (SuggestionCopy.lateWorkoutTitle, SuggestionCopy.lateWorkoutAction(goal: goal))
            }
            return (SuggestionCopy.timeOfDayTitle(goal: goal, to: to), SuggestionCopy.timeOfDayAction(goal: goal, to: to))
        case let .reminderKind(kind):
            return (SuggestionCopy.ignoredTitle(kind), SuggestionCopy.ignoredAction(kind))
        case nil:
            return (observation.kind.displayName, observation.reason)
        }
    }

    private func kindRank(_ kind: ObservationKind) -> Int {
        switch kind {
        case .morningGymConsistency: return 0
        case .eveningSchedulePressure: return 1
        case .repeatedSnooze: return 2
        // Patterns about your goals before the one about reminders.
        case .workoutAfterLateWork: return 3
        case .sessionOverrun: return 4
        case .timeOfDayFit: return 5
        case .ignoredReminders: return 6
        }
    }
}
