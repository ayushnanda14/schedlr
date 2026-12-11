import Foundation

enum ObservationKind: String, Codable, Equatable, CaseIterable, Identifiable, Sendable {
    case morningGymConsistency
    case eveningSchedulePressure
    case repeatedSnooze
    // PLAN-008 execution intelligence.
    case sessionOverrun
    case timeOfDayFit
    case workoutAfterLateWork
    case ignoredReminders

    var id: String { rawValue }

    var preferenceKey: LearnedPreferenceKey {
        switch self {
        case .morningGymConsistency: return .preferMorningGym
        case .eveningSchedulePressure: return .protectEveningBuffer
        case .repeatedSnooze: return .delayLowPriorityReminders
        case .sessionOverrun: return .longerGoalSessions
        case .timeOfDayFit: return .goalBestTime
        case .workoutAfterLateWork: return .earlierWorkouts
        case .ignoredReminders: return .fewerIgnoredReminders
        }
    }

    var displayName: String {
        switch self {
        case .morningGymConsistency: return "Morning gym"
        case .eveningSchedulePressure: return "Evening pressure"
        case .repeatedSnooze: return "Repeated snooze"
        case .sessionOverrun: return "Sessions running over"
        case .timeOfDayFit: return "Best time of day"
        case .workoutAfterLateWork: return "Workouts after late work"
        case .ignoredReminders: return "Ignored reminders"
        }
    }

    var editTarget: SuggestionEditTarget {
        switch self {
        case .morningGymConsistency: return .gymReminderTime
        case .eveningSchedulePressure: return .insightsOnly
        case .repeatedSnooze: return .notificationSettings
        case .sessionOverrun, .timeOfDayFit, .workoutAfterLateWork: return .goalSettings
        case .ignoredReminders: return .notificationSettings
        }
    }
}

enum LearnedPreferenceKey: String, Codable, Equatable, CaseIterable, Identifiable, Sendable {
    case preferMorningGym
    case protectEveningBuffer
    case delayLowPriorityReminders
    case longerGoalSessions
    case goalBestTime
    case earlierWorkouts
    case fewerIgnoredReminders

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .preferMorningGym: return "Morning gym default"
        case .protectEveningBuffer: return "Protect evening buffer"
        case .delayLowPriorityReminders: return "Quieter low-priority reminders"
        case .longerGoalSessions: return "Longer goal sessions"
        case .goalBestTime: return "Goal best time"
        case .earlierWorkouts: return "Workouts earlier in the day"
        case .fewerIgnoredReminders: return "Fewer ignored reminders"
        }
    }

    var observationKind: ObservationKind {
        switch self {
        case .preferMorningGym: return .morningGymConsistency
        case .protectEveningBuffer: return .eveningSchedulePressure
        case .delayLowPriorityReminders: return .repeatedSnooze
        case .longerGoalSessions: return .sessionOverrun
        case .goalBestTime: return .timeOfDayFit
        case .earlierWorkouts: return .workoutAfterLateWork
        case .fewerIgnoredReminders: return .ignoredReminders
        }
    }
}

enum ConfidenceBand: String, Codable, Equatable, Comparable, CaseIterable, Sendable {
    case low
    case moderate
    case high

    var displayName: String {
        switch self {
        case .low: return "Early signal"
        case .moderate: return "Repeated pattern"
        case .high: return "Consistent recently"
        }
    }

    static func < (lhs: ConfidenceBand, rhs: ConfidenceBand) -> Bool {
        lhs.rank < rhs.rank
    }

    var rank: Int {
        switch self {
        case .low: return 0
        case .moderate: return 1
        case .high: return 2
        }
    }
}

enum SuggestionResponseKind: String, Codable, Equatable, Sendable {
    case accepted
    case dismissed
    case edited
    case undone
}

enum SuggestionRecordStatus: String, Codable, Equatable, Sendable {
    case pending
    case accepted
    case dismissed
    case undone
}

enum SuggestionEditTarget: String, Equatable, Sendable {
    case gymReminderTime
    case notificationSettings
    case insightsOnly
    /// The goal the suggestion is about (PLAN-008).
    case goalSettings
}

enum SuggestionPolicy {
    static let lookbackDays = 14
    static let recentDays = 7
    static let suppressionDays = 14
    static let minGymSamples = 4
    static let morningHourExclusive = 12
    static let eveningGymHour = 16
    static let eveningPressureHour = 17
    static let minPressureDays = 3
    static let minSnoozes = 5
    static let defaultMorningGymHour = 7
    static let defaultSnoozeMinutes = 45

    // PLAN-008 execution intelligence.
    /// Time of day needs sessions in two parts of the day, so it looks back further.
    static let timeOfDayLookbackDays = 21
    static let minGoalSessions = 4
    /// A session ran over when Add time and a late Done add up to at least this.
    static let overrunMinutes = 10
    /// A Done this long after the end isn't counted as running over (probably logged late).
    static let maxLateDoneMinutes = 90
    static let maxSessionMinutes = 240
    static let minTimeOfDaySessions = 3
    static let minLateWorkouts = 3
    /// Only workouts from 17:00 count: a normal working day covers a 16:00 workout without running late.
    static let lateWorkoutHour = 17
    static let minReminderDeliveries = 6
    /// A reminder counts as answered when you responded to it, or did the thing, within this time.
    static let reminderResponseMinutes = 60
}

struct SuggestionEvidence: Equatable, Sendable {
    var supportingCount: Int
    var contraryCount: Int
    var sampleCount: Int
    var windowDays: Int
    var lastSeenAt: Date?
    var firstSeenAt: Date?
}

/// What an execution-intelligence observation is about and the change it proposes (PLAN-008).
enum ObservationSubject: Equatable, Sendable {
    case goalSessionMinutes(goalID: UUID, goalTitle: String, from: Int, to: Int)
    case goalPreferredTime(goalID: UUID, goalTitle: String, from: GoalPreferredTime, to: GoalPreferredTime)
    case reminderKind(NotificationKind)

    /// Which goal or reminder type it is about, whatever the values.
    var targetKey: String {
        switch self {
        case let .goalSessionMinutes(goalID, _, _, _), let .goalPreferredTime(goalID, _, _, _):
            return "goal:\(goalID.uuidString)"
        case let .reminderKind(kind):
            return "reminder:\(kind.rawValue)"
        }
    }
}

extension ObservationKind {
    /// The target of a suggestion with no subject, or of a record from before targets: the
    /// whole pattern.
    var wholePatternKey: String { rawValue }

    /// A pattern and its target (PLAN-008 M3: an answer silences only its own goal or reminder type).
    func targetKey(_ subject: ObservationSubject?) -> String {
        subject.map { "\(rawValue)|\($0.targetKey)" } ?? wholePatternKey
    }
}

struct RoutineObservation: Identifiable, Equatable, Sendable {
    var id: String { targetKey }
    var targetKey: String { kind.targetKey(subject) }
    var kind: ObservationKind
    var evidence: SuggestionEvidence
    var confidence: ConfidenceBand
    var reason: String
    var confidenceCopy: String
    var subject: ObservationSubject? = nil
}

struct RoutineSuggestion: Identifiable, Equatable, Sendable {
    var id: UUID
    var observationKind: ObservationKind
    var title: String
    var reason: String
    var confidence: ConfidenceBand
    var confidenceCopy: String
    var proposedAction: String
    var preferenceKey: LearnedPreferenceKey
    var editTarget: SuggestionEditTarget
    /// For the PLAN-008 kinds: what Accept changes. Not stored; recomputed from the evidence.
    var subject: ObservationSubject? = nil

    var targetKey: String { observationKind.targetKey(subject) }
}

struct ObservationFacts: Equatable, Sendable {
    var gymCompletions: [Date]
    var eveningPressureAt: [Date]
    var snoozesAt: [Date]
    var lowPriorityCompletionsAt: [Date]
    var execution: ExecutionFacts = .empty

    static let empty = ObservationFacts(
        gymCompletions: [],
        eveningPressureAt: [],
        snoozesAt: [],
        lowPriorityCompletionsAt: []
    )
}

struct SuggestionContext: Equatable, Sendable {
    var now: Date
    /// Targets you accepted a change for; a whole-pattern key silences every target of it.
    var acceptedTargets: Set<String>
    /// Not now, undone or set aside, per target (or whole pattern).
    var suppressedUntilByTarget: [String: Date]
    var enabledKinds: Set<ObservationKind>
    var gymHour: Int
    var gymMinute: Int
    var batchLowPriority: Bool
    var snoozeMinutes: Int
}

struct PreferenceRollback: Codable, Equatable, Sendable {
    var gymHour: Int?
    var gymMinute: Int?
    var batchLowPriority: Bool?
    var snoozeMinutes: Int?
    // PLAN-008: the goal or reminder type an accepted suggestion changed, and its old value.
    var goalID: UUID?
    var goalSessionMinutes: Int?
    var goalPreferredTimeRaw: String?
    var reminderKindRaw: String?
    var reminderEnabled: Bool?
    /// What accept set. Undo restores only while the value is still this, so a change you made
    /// yourself afterwards is kept.
    var appliedSessionMinutes: Int?
    var appliedPreferredTimeRaw: String?
    /// PLAN-008 M3: which pattern and target the suggestion is about, so an answer silences only
    /// that target. Not part of `isEmpty`: it records no change.
    var targetKey: String?

    var isEmpty: Bool {
        gymHour == nil && gymMinute == nil && batchLowPriority == nil && snoozeMinutes == nil
            && goalSessionMinutes == nil && goalPreferredTimeRaw == nil && reminderEnabled == nil
    }

    var json: String {
        guard let data = try? JSONEncoder().encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    static func parse(_ json: String) -> PreferenceRollback {
        guard let data = json.data(using: .utf8),
              let value = try? JSONDecoder().decode(PreferenceRollback.self, from: data) else {
            return PreferenceRollback()
        }
        return value
    }
}

enum SuggestionCopy {
    static let gymReason = "You completed gym more often before noon than later in the day."
    static let pressureReason = "Several evenings recently needed tasks moved later."
    static let snoozeReason = "Low-priority reminders were snoozed repeatedly."

    static let gymTitle = "Try a morning workout reminder?"
    static let pressureTitle = "Protect evenings when days run late?"
    static let snoozeTitle = "Give low-priority reminders more room?"

    // PLAN-008. Plain, specific, no guilt: what happened, and one change you can undo.

    static func overrunTitle(goal: String) -> String { "Plan longer \(goal) sessions?" }

    static func overrunReason(goal: String, supporting: Int, sample: Int, typicalMinutes: Int) -> String {
        "\(supporting) of your last \(sample) \(goal) sessions ran over, by about \(typicalMinutes) min."
    }

    static func overrunAction(goal: String, from: Int, to: Int) -> String {
        "Make \(goal) sessions \(to) min instead of \(from). Sessions already planned stay as they are. You can undo this."
    }

    static func timeOfDayTitle(goal: String, to: GoalPreferredTime) -> String {
        "Plan \(goal) in the \(to.displayName.lowercased())?"
    }

    static func timeOfDayReason(goal: String, best: GoalPreferredTime, doneBest: Int, countBest: Int,
                                weak: GoalPreferredTime, doneWeak: Int, countWeak: Int) -> String {
        "You finished \(doneBest) of \(countBest) \(goal) sessions in the \(best.displayName.lowercased()), "
            + "and \(doneWeak) of \(countWeak) in the \(weak.displayName.lowercased())."
    }

    static func timeOfDayAction(goal: String, to: GoalPreferredTime) -> String {
        "Set \(goal)'s best time to \(to.displayName.lowercased()). Only new plans use it. You can undo this."
    }

    static let lateWorkoutTitle = "Plan workouts in the morning?"
    static let nothingToChange = "Already set that way. Nothing changed."
    static let goalChanged = "Your goal changed. Check the new suggestion."

    static func lateWorkoutReason(missed: Int) -> String {
        missed == 1
            ? "An evening workout didn't happen when work ran past its start."
            : "\(missed) evening workouts didn't happen when work ran past their start."
    }

    static func lateWorkoutAction(goal: String) -> String {
        "Set \(goal)'s best time to morning, so new plans put workouts before work. You can undo this."
    }

    static func ignoredTitle(_ kind: NotificationKind) -> String { "Turn off \(reminderName(kind))?" }

    static func ignoredReason(_ kind: NotificationKind, ignored: Int, delivered: Int) -> String {
        "\(ignored) of the last \(delivered) \(reminderName(kind)) went without a response."
    }

    static func ignoredAction(_ kind: NotificationKind) -> String {
        "Turn off \(reminderName(kind)). Everything else stays as it is. You can undo this, or turn them on again in Notifications."
    }

    static func reminderName(_ kind: NotificationKind) -> String {
        switch kind {
        case .gym: return "workout reminders"
        case .movement: return "movement reminders"
        case .bedtime: return "bedtime reminders"
        case .periodicTask, .periodicTaskBatch: return "house task reminders"
        case .timeBlock: return "planned block reminders"
        case .morningBriefing: return "morning briefings"
        default: return "these reminders"
        }
    }

    static func sessionsConfidence(supporting: Int, sample: Int, weeks: Int) -> String {
        "Based on \(supporting) of \(sample) sessions in the last \(weeks) weeks."
    }

    static func remindersConfidence(delivered: Int) -> String {
        "Based on \(delivered) reminders in the last 2 weeks."
    }

    static func gymConfidence(supporting: Int, sample: Int) -> String {
        "Based on \(supporting) of \(sample) gym days in the last 2 weeks."
    }

    static func pressureConfidence(days: Int) -> String {
        if days == 1 {
            return "Based on 1 tight evening in the last 2 weeks."
        }
        return "Based on \(days) tight evenings in the last 2 weeks."
    }

    static func snoozeConfidence(count: Int) -> String {
        if count == 1 {
            return "Based on 1 snooze in the last 2 weeks."
        }
        return "Based on \(count) snoozes in the last 2 weeks."
    }

    static func gymAction(currentHour: Int, currentMinute: Int) -> String {
        if currentHour > 9 {
            return "Set the workout reminder to 7:00 AM. You can undo this."
        }
        let minute = String(format: "%02d", currentMinute)
        return "Keep the workout reminder at \(currentHour):\(minute). You can reset this in Insights."
    }

    static func pressureAction() -> String {
        "Keep evenings lighter when a day runs late. Anchor will not move items on its own."
    }

    static func snoozeAction(batchLowPriority: Bool, snoozeMinutes: Int) -> String {
        if batchLowPriority && snoozeMinutes >= SuggestionPolicy.defaultSnoozeMinutes {
            return "Keep low-priority reminders quieter. You can reset this in Insights."
        }
        return "Batch low-priority reminders and give snooze 45 minutes. You can undo this."
    }
}
