import Foundation
import SwiftData

// Frozen copy of schema V7 (ADR-001 rule 2, PLAN-019 task 1).
//
// These are the 33 model definitions exactly as they were when V7 was the current schema
// (commit 6d1401d), so V7 keeps describing stores written by builds since PLAN-016. Do not edit
// them: change the live top-level models and add a new schema version instead.
extension AnchorSchemaV7 {
    // From ActivityEvents.swift
    @Model
    final class ActivityCompletionEvent {
        var kindRaw: String = ActivityEventKind.completed.rawValue
        var timeBlockID: UUID?
        var activityID: UUID?
        var planTaskID: UUID?
        var exceptionID: UUID?
        var plannedTitle: String = ""
        var actualTitle: String = ""
        var actualKindRaw: String = ""
        var occurredAt: Date = Date()
        var idempotencyKey: String = ""
        /// What you noted afterwards, e.g. how a mock interview went (PLAN-006, P4-E).
        var note: String?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var kind: ActivityEventKind {
            get { ActivityEventKind(rawValue: kindRaw) ?? .completed }
            set { kindRaw = newValue.rawValue }
        }

        var actualKind: CurrentActivityKind? {
            get { CurrentActivityKind(rawValue: actualKindRaw) }
            set { actualKindRaw = newValue?.rawValue ?? "" }
        }

        init(
            kind: ActivityEventKind,
            timeBlockID: UUID? = nil,
            activityID: UUID? = nil,
            planTaskID: UUID? = nil,
            exceptionID: UUID? = nil,
            plannedTitle: String,
            actualTitle: String,
            actualKind: CurrentActivityKind? = nil,
            occurredAt: Date = Date(),
            idempotencyKey: String = ""
        ) {
            self.kindRaw = kind.rawValue
            self.timeBlockID = timeBlockID
            self.activityID = activityID
            self.planTaskID = planTaskID
            self.exceptionID = exceptionID
            self.plannedTitle = plannedTitle
            self.actualTitle = actualTitle
            self.actualKindRaw = actualKind?.rawValue ?? ""
            self.occurredAt = occurredAt
            self.idempotencyKey = idempotencyKey
            self.createdAt = occurredAt
            self.updatedAt = occurredAt
        }
    }

    // From CompletionEvents.swift
    @Model
    final class ChecklistCompletionEvent {
        var id: UUID = UUID()
        var checklistItemID: UUID
        var completedAt: Date
        var modeAtCompletionRaw: String
        var idempotencyKey: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var modeAtCompletion: AppMode {
            get { AppMode(rawValue: modeAtCompletionRaw) ?? .normal }
            set { modeAtCompletionRaw = newValue.rawValue }
        }

        init(
            checklistItemID: UUID,
            completedAt: Date = Date(),
            modeAtCompletion: AppMode,
            idempotencyKey: String = ""
        ) {
            self.checklistItemID = checklistItemID
            self.completedAt = completedAt
            self.modeAtCompletionRaw = modeAtCompletion.rawValue
            self.idempotencyKey = idempotencyKey
        }
    }

    // From CompletionEvents.swift
    @Model
    final class PeriodicTaskCompletionEvent {
        var id: UUID = UUID()
        var periodicTaskID: UUID
        var completedAt: Date
        var idempotencyKey: String = ""
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            periodicTaskID: UUID,
            completedAt: Date = Date(),
            idempotencyKey: String = ""
        ) {
            self.periodicTaskID = periodicTaskID
            self.completedAt = completedAt
            self.idempotencyKey = idempotencyKey
        }
    }

    // From DailyChecklistItem.swift
    @Model
    final class DailyChecklistItem {
        var title: String
        var categoryRaw: String
        var applicableModesRaw: [String]
        var lastCompletedDate: Date?
        var streakCount: Int
        /// Persisted by an earlier streak implementation; no longer read or written. Kept because removing
        /// it is a schema change (ADR-001). Streaks now come from `StreakMath` over completion events.
        var streakIncrementedOn: Date?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var category: TaskCategory {
            get { TaskCategory(rawValue: categoryRaw) ?? .gym }
            set { categoryRaw = newValue.rawValue }
        }

        var applicableModes: [AppMode] {
            get { applicableModesRaw.compactMap(AppMode.init(rawValue:)) }
            set { applicableModesRaw = newValue.map(\.rawValue) }
        }

        init(
            title: String,
            category: TaskCategory,
            applicableModes: [AppMode],
            lastCompletedDate: Date? = nil,
            streakCount: Int = 0,
            streakIncrementedOn: Date? = nil
        ) {
            self.title = title
            self.categoryRaw = category.rawValue
            self.applicableModesRaw = applicableModes.map(\.rawValue)
            self.lastCompletedDate = lastCompletedDate
            self.streakCount = streakCount
            self.streakIncrementedOn = streakIncrementedOn
        }

        func isCompletedToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
            guard let lastCompletedDate else { return false }
            return calendar.isDate(lastCompletedDate, inSameDayAs: now)
        }
    }

    // From DayException.swift
    @Model
    final class DayException {
        var title: String
        var kindRaw: String
        var startAt: Date
        var endAt: Date
        var effectRaw: String
        var temporaryModeRaw: String?
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: DayExceptionKind {
            get { DayExceptionKind(rawValue: kindRaw) ?? .custom }
            set { kindRaw = newValue.rawValue }
        }

        var effect: DayExceptionEffect {
            get { DayExceptionEffect(rawValue: effectRaw) ?? .occupiesTime }
            set { effectRaw = newValue.rawValue }
        }

        var temporaryMode: AppMode? {
            get {
                guard let temporaryModeRaw else { return nil }
                return AppMode(rawValue: temporaryModeRaw)
            }
            set { temporaryModeRaw = newValue?.rawValue }
        }

        init(
            title: String,
            kind: DayExceptionKind,
            startAt: Date,
            endAt: Date,
            temporaryMode: AppMode? = nil,
            createdAt: Date = Date()
        ) {
            self.title = title
            self.kindRaw = kind.rawValue
            self.startAt = startAt
            self.endAt = endAt
            self.effectRaw = DayExceptionEffect.occupiesTime.rawValue
            self.temporaryModeRaw = temporaryMode?.rawValue
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From Exercise.swift
    @Model
    final class Exercise {
        var name: String
        var splitDayRaw: String
        var targetSetCount: Int
        var repRangeLow: Int
        var repRangeHigh: Int
        var orderIndex: Int
        /// Gym or home program (PLAN-016; schema V7). Existing exercises are gym.
        var placeRaw: String = TrainingPlace.gym.rawValue
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var splitDay: SplitDay {
            get { SplitDay(rawValue: splitDayRaw) ?? .rest }
            set { splitDayRaw = newValue.rawValue }
        }

        var place: TrainingPlace {
            get { TrainingPlace(rawValue: placeRaw) ?? .gym }
            set { placeRaw = newValue.rawValue }
        }

        init(
            name: String,
            splitDay: SplitDay,
            targetSetCount: Int,
            repRangeLow: Int,
            repRangeHigh: Int,
            orderIndex: Int
        ) {
            self.name = name
            self.splitDayRaw = splitDay.rawValue
            self.targetSetCount = targetSetCount
            self.repRangeLow = repRangeLow
            self.repRangeHigh = repRangeHigh
            self.orderIndex = orderIndex
        }

        var isRepBased: Bool { repRangeHigh > 0 }

        var targetLabel: String {
            if isRepBased {
                if repRangeLow == repRangeHigh {
                    return "\(targetSetCount)×\(repRangeLow)"
                }
                return "\(targetSetCount)×\(repRangeLow)–\(repRangeHigh)"
            }
            return "\(targetSetCount) sets"
        }
    }

    // From Goal.swift
    @Model
    final class Goal {
        var title: String
        var kindRaw: String
        var notes: String?
        /// Sessions per week and minutes per session.
        var weeklySessions: Int
        var sessionMinutes: Int
        var preferredTimeRaw: String
        /// A set start time, in minutes after midnight, tried before the preferred part of the day
        /// (the fitness goal uses your gym hour, so the gym reminder keeps its time).
        var preferredStartMinute: Int?
        /// Calendar weekdays (1 = Sunday … 7 = Saturday) sessions are limited to; empty means any day.
        var fixedWeekdays: [Int] = []
        var targetDate: Date?
        /// The `Activity` that owns the goal's time blocks (title and kind for Today and reminders).
        var activityID: UUID?
        var isArchived: Bool = false
        /// Whether Today may offer a session for this goal (P4-C).
        var todayOffersEnabled: Bool = true
        var sortOrder: Int = 0
        /// Set on a goal Anchor created itself, so it is created only once (e.g. "fitness.fromGym").
        var seedKey: String?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var kind: GoalKind {
            get { GoalKind(rawValue: kindRaw) ?? .other }
            set { kindRaw = newValue.rawValue }
        }

        var preferredTime: GoalPreferredTime {
            get { GoalPreferredTime(rawValue: preferredTimeRaw) ?? .any }
            set { preferredTimeRaw = newValue.rawValue }
        }

        var weeklyTarget: WeeklyTarget {
            WeeklyTarget(sessions: weeklySessions, minutesPerSession: sessionMinutes)
        }

        init(
            title: String,
            kind: GoalKind,
            weeklySessions: Int,
            sessionMinutes: Int,
            preferredTime: GoalPreferredTime = .any,
            fixedWeekdays: [Int] = [],
            targetDate: Date? = nil,
            notes: String? = nil,
            sortOrder: Int = 0,
            createdAt: Date = Date()
        ) {
            self.title = title
            self.kindRaw = kind.rawValue
            self.notes = notes
            self.weeklySessions = weeklySessions
            self.sessionMinutes = sessionMinutes
            self.preferredTimeRaw = preferredTime.rawValue
            self.fixedWeekdays = fixedWeekdays
            self.targetDate = targetDate
            self.sortOrder = sortOrder
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }
    }

    // From Goal.swift
    @Model
    final class GoalTopic {
        var goalID: UUID
        var milestoneID: UUID?
        var title: String
        /// Set by you; a confident topic is no longer offered for revision.
        var isConfident: Bool = false
        var sortOrder: Int = 0
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(goalID: UUID, title: String, milestoneID: UUID? = nil, sortOrder: Int = 0, createdAt: Date = Date()) {
            self.goalID = goalID
            self.title = title
            self.milestoneID = milestoneID
            self.sortOrder = sortOrder
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }
    }

    // From Goal.swift
    @Model
    final class GoalMilestone {
        var goalID: UUID
        var title: String
        var targetDate: Date?
        var completedAt: Date?
        var sortOrder: Int = 0
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(goalID: UUID, title: String, targetDate: Date? = nil, sortOrder: Int = 0, createdAt: Date = Date()) {
            self.goalID = goalID
            self.title = title
            self.targetDate = targetDate
            self.sortOrder = sortOrder
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }
    }

    // From GymScheduleDay.swift
    @Model
    final class GymScheduleDay {
        /// Calendar weekday: 1 = Sunday … 7 = Saturday
        var weekday: Int
        var splitDayRaw: String
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var splitDay: SplitDay {
            get { SplitDay(rawValue: splitDayRaw) ?? .rest }
            set { splitDayRaw = newValue.rawValue }
        }

        init(weekday: Int, splitDay: SplitDay) {
            self.weekday = weekday
            self.splitDayRaw = splitDay.rawValue
        }
    }

    // From NotificationOutcomes.swift
    @Model
    final class NotificationEvent {
        var requestIdentifier: String
        var kindRaw: String
        var title: String
        var body: String
        var reason: String
        var plannedFireAt: Date
        var relatedRecordID: UUID?
        var outcomeRaw: String
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: NotificationKind {
            get { NotificationKind(decoding: kindRaw) }
            set { kindRaw = newValue.rawValue }
        }

        var outcome: NotificationOutcome {
            get { NotificationOutcome(rawValue: outcomeRaw) ?? .delivered }
            set { outcomeRaw = newValue.rawValue }
        }

        init(
            requestIdentifier: String,
            kind: NotificationKind,
            title: String,
            body: String,
            reason: String = "",
            plannedFireAt: Date,
            relatedRecordID: UUID? = nil,
            outcome: NotificationOutcome,
            createdAt: Date = Date()
        ) {
            self.requestIdentifier = requestIdentifier
            self.kindRaw = kind.rawValue
            self.title = title
            self.body = body
            self.reason = reason
            self.plannedFireAt = plannedFireAt
            self.relatedRecordID = relatedRecordID
            self.outcomeRaw = outcome.rawValue
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From NotificationOutcomes.swift
    @Model
    final class ActionEvent {
        var notificationEventID: UUID?
        var kindRaw: String
        var sourceRaw: String
        var relatedRecordID: UUID?
        var relatedRecordType: String
        var occurredAt: Date
        var snoozeMinutes: Int
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: NotificationOutcome {
            get { NotificationOutcome(rawValue: kindRaw) ?? .opened }
            set { kindRaw = newValue.rawValue }
        }

        var source: ActionEventSource {
            get { ActionEventSource(rawValue: sourceRaw) ?? .inApp }
            set { sourceRaw = newValue.rawValue }
        }

        init(
            notificationEventID: UUID? = nil,
            kind: NotificationOutcome,
            source: ActionEventSource,
            relatedRecordID: UUID? = nil,
            relatedRecordType: String = "",
            occurredAt: Date = Date(),
            snoozeMinutes: Int = 0
        ) {
            self.notificationEventID = notificationEventID
            self.kindRaw = kind.rawValue
            self.sourceRaw = source.rawValue
            self.relatedRecordID = relatedRecordID
            self.relatedRecordType = relatedRecordType
            self.occurredAt = occurredAt
            self.snoozeMinutes = snoozeMinutes
            self.id = UUID()
            self.createdAt = occurredAt
            self.updatedAt = occurredAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From NotificationPreferences.swift
    @Model
    final class NotificationPreferences {
        var gymEnabled: Bool = true
        var movementEnabled: Bool = true
        var bedtimeEnabled: Bool = true
        var periodicTasksEnabled: Bool = true
        /// Start reminders for planned timeline blocks (TD-014; schema V2).
        var blockRemindersEnabled: Bool = true
        var quietHoursEnabled: Bool = true
        var quietHoursStartHour: Int = 22
        var quietHoursStartMinute: Int = 0
        var quietHoursEndHour: Int = 6
        var quietHoursEndMinute: Int = 0
        var gymHour: Int = 7
        var gymMinute: Int = 0
        var bedtimeHour: Int = 22
        var bedtimeMinute: Int = 30
        var periodicTaskHour: Int = 8
        var periodicTaskMinute: Int = 0
        var movementStartHour: Int = 10
        var movementStartMinute: Int = 30
        var movementEndHour: Int = 18
        var movementEndMinute: Int = 30
        var batchLowPriority: Bool = true
        /// Unused since PLAN-003: the planner caps pending requests with `NotificationPlanner.pendingCap`.
        /// Kept because removing a stored property needs a schema version (ADR-001).
        var maxPendingRequests: Int = 24
        var snoozeMinutes: Int = 30
        /// Morning briefing notification at wake (PLAN-007; schema V4).
        var briefingEnabled: Bool = true
        /// Minutes after wake the briefing arrives, 0–60 (PLAN-007 P5-C).
        var briefingOffsetMinutes: Int = 0
        /// Wake alarm at briefing time. On by default (P5-B); it only rings once AlarmKit is allowed.
        var briefingAlarmEnabled: Bool = true
        /// Set when you answer the one-time alarm card, so Anchor never asks again unprompted.
        var briefingAlarmCardAnswered: Bool = false
        /// Wake check: an "Are you up?" notification a few minutes after the wake alarm, with a backup
        /// alarm if you don't answer (PLAN-012; schema V6).
        var wakeCheckEnabled: Bool = true
        /// Minutes after the wake alarm the wake check fires (clamped to 5...30).
        var wakeCheckDelayMinutes: Int = 10
        /// The "When did you get to sleep?" question after waking, while last night has no bedtime (PLAN-012; schema V6).
        var sleepQuestionEnabled: Bool = true
        /// One "Still on?" follow-up for a gym or block reminder you didn't respond to (PLAN-012; schema V6).
        var followUpEnabled: Bool = true
        /// Daily walk nudges (PLAN-016; schema V7).
        var walkEnabled: Bool = true
        var walkStepTarget: Int = 8000
        var walkFirstHour: Int = 13
        var walkFirstMinute: Int = 30
        var walkSecondHour: Int = 18
        var walkSecondMinute: Int = 30
        /// Read today's step count from the motion coprocessor (PLAN-016 option B). Off until you turn it on.
        var stepCountEnabled: Bool = false
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            gymEnabled: Bool = true,
            movementEnabled: Bool = true,
            bedtimeEnabled: Bool = true,
            periodicTasksEnabled: Bool = true,
            quietHoursEnabled: Bool = true,
            quietHoursStartHour: Int = 22,
            quietHoursStartMinute: Int = 0,
            quietHoursEndHour: Int = 6,
            quietHoursEndMinute: Int = 0,
            gymHour: Int = 7,
            gymMinute: Int = 0,
            bedtimeHour: Int = 22,
            bedtimeMinute: Int = 30,
            periodicTaskHour: Int = 8,
            periodicTaskMinute: Int = 0,
            movementStartHour: Int = 10,
            movementStartMinute: Int = 30,
            movementEndHour: Int = 18,
            movementEndMinute: Int = 30,
            batchLowPriority: Bool = true,
            maxPendingRequests: Int = 24,
            snoozeMinutes: Int = 30
        ) {
            self.gymEnabled = gymEnabled
            self.movementEnabled = movementEnabled
            self.bedtimeEnabled = bedtimeEnabled
            self.periodicTasksEnabled = periodicTasksEnabled
            self.quietHoursEnabled = quietHoursEnabled
            self.quietHoursStartHour = quietHoursStartHour
            self.quietHoursStartMinute = quietHoursStartMinute
            self.quietHoursEndHour = quietHoursEndHour
            self.quietHoursEndMinute = quietHoursEndMinute
            self.gymHour = gymHour
            self.gymMinute = gymMinute
            self.bedtimeHour = bedtimeHour
            self.bedtimeMinute = bedtimeMinute
            self.periodicTaskHour = periodicTaskHour
            self.periodicTaskMinute = periodicTaskMinute
            self.movementStartHour = movementStartHour
            self.movementStartMinute = movementStartMinute
            self.movementEndHour = movementEndHour
            self.movementEndMinute = movementEndMinute
            self.batchLowPriority = batchLowPriority
            self.maxPendingRequests = maxPendingRequests
            self.snoozeMinutes = snoozeMinutes
        }

        var anyEnabled: Bool {
            gymEnabled || movementEnabled || bedtimeEnabled || periodicTasksEnabled || briefingEnabled || walkEnabled
        }

        var briefing: BriefingSettings {
            BriefingSettings(
                enabled: briefingEnabled,
                offsetMinutes: briefingOffsetMinutes,
                alarmEnabled: briefingAlarmEnabled,
                alarmCardAnswered: briefingAlarmCardAnswered,
                wakeCheckEnabled: wakeCheckEnabled,
                wakeCheckDelayMinutes: wakeCheckDelayMinutes
            )
        }

        var snapshot: NotificationPreferenceSnapshot {
            NotificationPreferenceSnapshot(
                gymEnabled: gymEnabled,
                movementEnabled: movementEnabled,
                bedtimeEnabled: bedtimeEnabled,
                periodicTasksEnabled: periodicTasksEnabled,
                quietHoursEnabled: quietHoursEnabled,
                quietHoursStartHour: quietHoursStartHour,
                quietHoursStartMinute: quietHoursStartMinute,
                quietHoursEndHour: quietHoursEndHour,
                quietHoursEndMinute: quietHoursEndMinute,
                gymHour: gymHour,
                gymMinute: gymMinute,
                bedtimeHour: bedtimeHour,
                bedtimeMinute: bedtimeMinute,
                periodicTaskHour: periodicTaskHour,
                periodicTaskMinute: periodicTaskMinute,
                movementStartHour: movementStartHour,
                movementStartMinute: movementStartMinute,
                movementEndHour: movementEndHour,
                movementEndMinute: movementEndMinute,
                batchLowPriority: batchLowPriority,
                snoozeMinutes: max(5, snoozeMinutes),
                blockRemindersEnabled: blockRemindersEnabled,
                briefingEnabled: briefingEnabled,
                briefingAlarmEnabled: briefingAlarmEnabled,
                wakeCheckEnabled: wakeCheckEnabled,
                wakeCheckDelayMinutes: wakeCheckDelayMinutes,
                sleepQuestionEnabled: sleepQuestionEnabled,
                followUpEnabled: followUpEnabled,
                walkEnabled: walkEnabled,
                walkStepTarget: walkStepTarget,
                walkFirstHour: walkFirstHour,
                walkFirstMinute: walkFirstMinute,
                walkSecondHour: walkSecondHour,
                walkSecondMinute: walkSecondMinute,
                stepCountEnabled: stepCountEnabled
            )
        }
    }

    // From PeriodicTask.swift
    @Model
    final class PeriodicTask {
        var title: String
        var cadenceDays: Int
        var lastCompletedDate: Date?
        var activeInModesRaw: [String]
        var pausesDuringAway: Bool
        var reminderKey: String = UUID().uuidString
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var activeInModes: [AppMode] {
            get { activeInModesRaw.compactMap(AppMode.init(rawValue:)) }
            set { activeInModesRaw = newValue.map(\.rawValue) }
        }

        var nextDueDate: Date? { nextDueDate(now: Date(), calendar: .current) }

        var isOverdue: Bool { isOverdue(now: Date(), calendar: .current) }

        var daysOverdue: Int { daysOverdue(now: Date(), calendar: .current) }

        var isSeverelyOverdue: Bool { daysOverdue >= 3 }

        // Clock-injectable forms. The properties above delegate to these with the real clock.

        /// A task that was never completed is due now.
        func nextDueDate(now: Date, calendar: Calendar) -> Date? {
            guard let last = lastCompletedDate else { return now }
            return calendar.date(byAdding: .day, value: cadenceDays, to: last)
        }

        func isOverdue(now: Date, calendar: Calendar) -> Bool {
            guard let due = nextDueDate(now: now, calendar: calendar) else { return true }
            return due < calendar.startOfDay(for: now)
        }

        func isDueTodayOrOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
            guard let due = nextDueDate(now: now, calendar: calendar) else { return true }
            return calendar.startOfDay(for: due) <= calendar.startOfDay(for: now)
        }

        func daysOverdue(now: Date, calendar: Calendar) -> Int {
            guard isOverdue(now: now, calendar: calendar), let due = nextDueDate(now: now, calendar: calendar) else { return 0 }
            return max(0, calendar.daysBetween(due, and: now))
        }

        func isSeverelyOverdue(now: Date, calendar: Calendar) -> Bool {
            daysOverdue(now: now, calendar: calendar) >= 3
        }

        init(
            title: String,
            cadenceDays: Int,
            lastCompletedDate: Date? = nil,
            activeInModes: [AppMode] = [.livingAlone],
            pausesDuringAway: Bool = true,
            reminderKey: String = UUID().uuidString
        ) {
            self.title = title
            self.cadenceDays = cadenceDays
            self.lastCompletedDate = lastCompletedDate
            self.activeInModesRaw = activeInModes.map(\.rawValue)
            self.pausesDuringAway = pausesDuringAway
            self.reminderKey = reminderKey
        }
    }

    // From RoutineEvents.swift
    @Model
    final class RoutineStep {
        var key: String = ""
        var title: String = ""
        var categoryRaw: String = TaskCategory.skincareAM.rawValue
        var sortIndex: Int = 0
        var isOptional: Bool = false
        var lastCompletedDate: Date?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var category: TaskCategory {
            get { TaskCategory(rawValue: categoryRaw) ?? .skincareAM }
            set { categoryRaw = newValue.rawValue }
        }

        init(
            key: String,
            title: String,
            category: TaskCategory,
            sortIndex: Int,
            isOptional: Bool = false,
            lastCompletedDate: Date? = nil,
            createdAt: Date = Date()
        ) {
            self.key = key
            self.title = title
            self.categoryRaw = category.rawValue
            self.sortIndex = sortIndex
            self.isOptional = isOptional
            self.lastCompletedDate = lastCompletedDate
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }

        func isCompleted(on day: Date, calendar: Calendar) -> Bool {
            guard let lastCompletedDate else { return false }
            return calendar.isDate(lastCompletedDate, inSameDayAs: day)
        }
    }

    // From RoutineEvents.swift
    @Model
    final class RoutineCompletionEvent {
        var routineStepID: UUID = UUID()
        var completedAt: Date = Date()
        var idempotencyKey: String = ""
        var sourceRaw: String = "user"
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            routineStepID: UUID,
            completedAt: Date = Date(),
            idempotencyKey: String = "",
            sourceRaw: String = "user"
        ) {
            self.routineStepID = routineStepID
            self.completedAt = completedAt
            self.idempotencyKey = idempotencyKey
            self.sourceRaw = sourceRaw
            self.createdAt = completedAt
            self.updatedAt = completedAt
        }
    }

    // From ScheduleModels.swift
    @Model
    final class Activity {
        var title: String
        var kindRaw: String
        var notes: String?
        var isFixed: Bool
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: ActivityKind {
            get { ActivityKind(rawValue: kindRaw) ?? .personal }
            set { kindRaw = newValue.rawValue }
        }

        init(
            title: String,
            kind: ActivityKind = .personal,
            notes: String? = nil,
            isFixed: Bool = true,
            createdAt: Date = Date()
        ) {
            self.title = title
            self.kindRaw = kind.rawValue
            self.notes = notes
            self.isFixed = isFixed
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From ScheduleModels.swift
    @Model
    final class PlanTask {
        var title: String
        var estimatedDurationMinutes: Int
        var deadline: Date?
        var earliestStartAt: Date?
        var preferredStartAt: Date?
        var priorityRaw: String
        var flexibilityRaw: String
        var statusRaw: String
        var notes: String?
        var completedAt: Date?
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var priority: PlanTaskPriority {
            get { PlanTaskPriority(rawValue: priorityRaw) ?? .normal }
            set { priorityRaw = newValue.rawValue }
        }

        var flexibility: PlanTaskFlexibility {
            get { PlanTaskFlexibility(rawValue: flexibilityRaw) ?? .flexible }
            set { flexibilityRaw = newValue.rawValue }
        }

        var status: PlanTaskStatus {
            get { PlanTaskStatus(rawValue: statusRaw) ?? .open }
            set { statusRaw = newValue.rawValue }
        }

        init(
            title: String,
            estimatedDurationMinutes: Int,
            deadline: Date? = nil,
            earliestStartAt: Date? = nil,
            preferredStartAt: Date? = nil,
            priority: PlanTaskPriority = .normal,
            flexibility: PlanTaskFlexibility = .flexible,
            notes: String? = nil,
            createdAt: Date = Date()
        ) {
            self.title = title
            self.estimatedDurationMinutes = estimatedDurationMinutes
            self.deadline = deadline
            self.earliestStartAt = earliestStartAt
            self.preferredStartAt = preferredStartAt
            self.priorityRaw = priority.rawValue
            self.flexibilityRaw = flexibility.rawValue
            self.statusRaw = PlanTaskStatus.open.rawValue
            self.notes = notes
            self.completedAt = nil
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From ScheduleModels.swift
    @Model
    final class TimeBlock {
        var startAt: Date
        var endAt: Date
        var kindRaw: String
        var activityID: UUID?
        var planTaskID: UUID?
        var isLocked: Bool
        var provenanceRaw: String
        /// A goal session (PLAN-006): the goal, the topic it targets and the session kind.
        var goalID: UUID?
        var goalTopicID: UUID?
        var goalSessionKindRaw: String?
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: TimeBlockKind {
            get { TimeBlockKind(rawValue: kindRaw) ?? .buffer }
            set { kindRaw = newValue.rawValue }
        }

        var provenance: TimeBlockProvenance {
            get { TimeBlockProvenance(rawValue: provenanceRaw) ?? .manual }
            set { provenanceRaw = newValue.rawValue }
        }

        var goalSessionKind: GoalSessionKind? {
            get { goalSessionKindRaw.flatMap(GoalSessionKind.init(rawValue:)) }
            set { goalSessionKindRaw = newValue?.rawValue }
        }

        init(
            startAt: Date,
            endAt: Date,
            kind: TimeBlockKind,
            activityID: UUID? = nil,
            planTaskID: UUID? = nil,
            isLocked: Bool = false,
            provenance: TimeBlockProvenance = .manual,
            goalID: UUID? = nil,
            goalTopicID: UUID? = nil,
            goalSessionKind: GoalSessionKind? = nil,
            createdAt: Date = Date()
        ) {
            self.startAt = startAt
            self.endAt = endAt
            self.kindRaw = kind.rawValue
            self.activityID = activityID
            self.planTaskID = planTaskID
            self.isLocked = isLocked
            self.provenanceRaw = provenance.rawValue
            self.goalID = goalID
            self.goalTopicID = goalTopicID
            self.goalSessionKindRaw = goalSessionKind?.rawValue
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From ScheduleModels.swift
    @Model
    final class ScheduleConstraint {
        var title: String
        var kindRaw: String
        var startAt: Date
        var endAt: Date
        var isHard: Bool
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: ScheduleConstraintKind {
            get { ScheduleConstraintKind(rawValue: kindRaw) ?? .availability }
            set { kindRaw = newValue.rawValue }
        }

        init(
            title: String,
            kind: ScheduleConstraintKind,
            startAt: Date,
            endAt: Date,
            isHard: Bool = true,
            createdAt: Date = Date()
        ) {
            self.title = title
            self.kindRaw = kind.rawValue
            self.startAt = startAt
            self.endAt = endAt
            self.isHard = isHard
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From ScheduleModels.swift
    @Model
    final class ScheduleChangeEvent {
        var timeBlockID: UUID
        var kindRaw: String
        var beforeStartAt: Date?
        var beforeEndAt: Date?
        var afterStartAt: Date?
        var afterEndAt: Date?
        var reason: String?
        var id: UUID
        var createdAt: Date
        var updatedAt: Date
        var isDeleted: Bool
        var syncStatusRaw: String

        var kind: ScheduleChangeKind {
            get { ScheduleChangeKind(rawValue: kindRaw) ?? .created }
            set { kindRaw = newValue.rawValue }
        }

        init(
            timeBlockID: UUID,
            kind: ScheduleChangeKind,
            beforeStartAt: Date? = nil,
            beforeEndAt: Date? = nil,
            afterStartAt: Date? = nil,
            afterEndAt: Date? = nil,
            reason: String? = nil,
            createdAt: Date = Date()
        ) {
            self.timeBlockID = timeBlockID
            self.kindRaw = kind.rawValue
            self.beforeStartAt = beforeStartAt
            self.beforeEndAt = beforeEndAt
            self.afterStartAt = afterStartAt
            self.afterEndAt = afterEndAt
            self.reason = reason
            self.id = UUID()
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.isDeleted = false
            self.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
    }

    // From SetLog.swift
    @Model
    final class SetLog {
        var exerciseName: String
        var weightKg: Double
        var reps: Int
        var setNumber: Int
        var session: WorkoutSession?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            exerciseName: String,
            weightKg: Double,
            reps: Int,
            setNumber: Int,
            session: WorkoutSession? = nil
        ) {
            self.exerciseName = exerciseName
            self.weightKg = weightKg
            self.reps = reps
            self.setNumber = setNumber
            self.session = session
        }
    }

    // From SkincareNightLog.swift
    @Model
    final class SkincareNightLog {
        var date: Date
        var activeUsed: String?
        var irritationFlag: Bool
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(date: Date = Date(), activeUsed: String? = nil, irritationFlag: Bool = false) {
            self.date = date
            self.activeUsed = activeUsed
            self.irritationFlag = irritationFlag
        }
    }

    // From SleepSchedule.swift
    @Model
    final class SleepSchedule {
        var bedtimeHour: Int = 22
        var bedtimeMinute: Int = 30
        var wakeHour: Int = 7
        var wakeMinute: Int = 0
        var minimumSleepMinutes: Int = 420
        /// Quiet time before bedtime: nothing is planned in it, and the bedtime reminder fires at its start.
        var windDownMinutes: Int = 45
        /// How much later sleep may start after late work before the wake time moves instead.
        var maxLateShiftMinutes: Int = 90
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            bedtimeHour: Int = 22,
            bedtimeMinute: Int = 30,
            wakeHour: Int = 7,
            wakeMinute: Int = 0,
            minimumSleepMinutes: Int = 420,
            windDownMinutes: Int = 45,
            maxLateShiftMinutes: Int = 90
        ) {
            self.bedtimeHour = bedtimeHour
            self.bedtimeMinute = bedtimeMinute
            self.wakeHour = wakeHour
            self.wakeMinute = wakeMinute
            self.minimumSleepMinutes = minimumSleepMinutes
            self.windDownMinutes = windDownMinutes
            self.maxLateShiftMinutes = maxLateShiftMinutes
        }
    }

    // From StatusEvent.swift
    @Model
    final class StatusEvent {
        var kindRaw: String = StatusKind.working.rawValue
        /// Title for a custom status; empty otherwise.
        var customTitle: String = ""
        var startedAt: Date = Date()
        var expectedEndAt: Date?
        var endedAt: Date?
        /// The time block the status was reported against, when there was one (a pause, for example).
        var timeBlockID: UUID?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var kind: StatusKind {
            get { StatusKind(rawValue: kindRaw) ?? .custom }
            set { kindRaw = newValue.rawValue }
        }

        init(
            kind: StatusKind,
            customTitle: String = "",
            startedAt: Date,
            expectedEndAt: Date? = nil,
            timeBlockID: UUID? = nil
        ) {
            self.kindRaw = kind.rawValue
            self.customTitle = customTitle
            self.startedAt = startedAt
            self.expectedEndAt = expectedEndAt
            self.timeBlockID = timeBlockID
            self.createdAt = startedAt
            self.updatedAt = startedAt
        }
    }

    // From SuggestionModels.swift
    @Model
    final class RoutineSuggestionRecord {
        var observationKindRaw: String = ObservationKind.morningGymConsistency.rawValue
        var title: String = ""
        var reason: String = ""
        var confidenceRaw: String = ConfidenceBand.low.rawValue
        var confidenceCopy: String = ""
        var proposedAction: String = ""
        var preferenceKeyRaw: String = LearnedPreferenceKey.preferMorningGym.rawValue
        var statusRaw: String = SuggestionRecordStatus.pending.rawValue
        var supportingCount: Int = 0
        var contraryCount: Int = 0
        var sampleCount: Int = 0
        var windowDays: Int = 14
        var rollbackJSON: String = ""
        var suppressedUntil: Date?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var observationKind: ObservationKind {
            get { ObservationKind(rawValue: observationKindRaw) ?? .morningGymConsistency }
            set { observationKindRaw = newValue.rawValue }
        }

        var confidence: ConfidenceBand {
            get { ConfidenceBand(rawValue: confidenceRaw) ?? .low }
            set { confidenceRaw = newValue.rawValue }
        }

        var preferenceKey: LearnedPreferenceKey {
            get { LearnedPreferenceKey(rawValue: preferenceKeyRaw) ?? .preferMorningGym }
            set { preferenceKeyRaw = newValue.rawValue }
        }

        var status: SuggestionRecordStatus {
            get { SuggestionRecordStatus(rawValue: statusRaw) ?? .pending }
            set { statusRaw = newValue.rawValue }
        }

        init(
            id: UUID = UUID(),
            observationKind: ObservationKind,
            title: String,
            reason: String,
            confidence: ConfidenceBand,
            confidenceCopy: String,
            proposedAction: String,
            preferenceKey: LearnedPreferenceKey,
            status: SuggestionRecordStatus = .pending,
            supportingCount: Int = 0,
            contraryCount: Int = 0,
            sampleCount: Int = 0,
            windowDays: Int = SuggestionPolicy.lookbackDays,
            createdAt: Date = Date()
        ) {
            self.id = id
            self.observationKindRaw = observationKind.rawValue
            self.title = title
            self.reason = reason
            self.confidenceRaw = confidence.rawValue
            self.confidenceCopy = confidenceCopy
            self.proposedAction = proposedAction
            self.preferenceKeyRaw = preferenceKey.rawValue
            self.statusRaw = status.rawValue
            self.supportingCount = supportingCount
            self.contraryCount = contraryCount
            self.sampleCount = sampleCount
            self.windowDays = windowDays
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }

        func asSuggestion() -> RoutineSuggestion {
            RoutineSuggestion(
                id: id,
                observationKind: observationKind,
                title: title,
                reason: reason,
                confidence: confidence,
                confidenceCopy: confidenceCopy,
                proposedAction: proposedAction,
                preferenceKey: preferenceKey,
                editTarget: observationKind.editTarget
            )
        }
    }

    // From SuggestionModels.swift
    @Model
    final class SuggestionResponseEvent {
        var suggestionID: UUID = UUID()
        var kindRaw: String = SuggestionResponseKind.dismissed.rawValue
        var occurredAt: Date = Date()
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var kind: SuggestionResponseKind {
            get { SuggestionResponseKind(rawValue: kindRaw) ?? .dismissed }
            set { kindRaw = newValue.rawValue }
        }

        init(
            suggestionID: UUID,
            kind: SuggestionResponseKind,
            occurredAt: Date = Date()
        ) {
            self.suggestionID = suggestionID
            self.kindRaw = kind.rawValue
            self.occurredAt = occurredAt
            self.createdAt = occurredAt
            self.updatedAt = occurredAt
        }
    }

    // From SuggestionModels.swift
    @Model
    final class LearnedPreference {
        var keyRaw: String = LearnedPreferenceKey.preferMorningGym.rawValue
        var isEnabled: Bool = true
        var rollbackJSON: String = ""
        var sourceSuggestionID: UUID?
        var explanation: String = ""
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var key: LearnedPreferenceKey {
            get { LearnedPreferenceKey(rawValue: keyRaw) ?? .preferMorningGym }
            set { keyRaw = newValue.rawValue }
        }

        init(
            key: LearnedPreferenceKey,
            isEnabled: Bool = true,
            rollbackJSON: String = "",
            sourceSuggestionID: UUID? = nil,
            explanation: String = "",
            createdAt: Date = Date()
        ) {
            self.keyRaw = key.rawValue
            self.isEnabled = isEnabled
            self.rollbackJSON = rollbackJSON
            self.sourceSuggestionID = sourceSuggestionID
            self.explanation = explanation
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }
    }

    // From SuggestionModels.swift
    @Model
    final class SuggestionPreferences {
        var morningGymEnabled: Bool = true
        var eveningPressureEnabled: Bool = true
        var repeatedSnoozeEnabled: Bool = true
        // V5 (PLAN-008): execution-intelligence patterns, each on by default.
        var sessionOverrunEnabled: Bool = true
        var timeOfDayFitEnabled: Bool = true
        var workoutAfterLateWorkEnabled: Bool = true
        var ignoredRemindersEnabled: Bool = true
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(
            morningGymEnabled: Bool = true,
            eveningPressureEnabled: Bool = true,
            repeatedSnoozeEnabled: Bool = true,
            createdAt: Date = Date()
        ) {
            self.morningGymEnabled = morningGymEnabled
            self.eveningPressureEnabled = eveningPressureEnabled
            self.repeatedSnoozeEnabled = repeatedSnoozeEnabled
            self.createdAt = createdAt
            self.updatedAt = createdAt
        }

        var enabledKinds: Set<ObservationKind> {
            var kinds: Set<ObservationKind> = []
            if morningGymEnabled { kinds.insert(.morningGymConsistency) }
            if eveningPressureEnabled { kinds.insert(.eveningSchedulePressure) }
            if repeatedSnoozeEnabled { kinds.insert(.repeatedSnooze) }
            if sessionOverrunEnabled { kinds.insert(.sessionOverrun) }
            if timeOfDayFitEnabled { kinds.insert(.timeOfDayFit) }
            if workoutAfterLateWorkEnabled { kinds.insert(.workoutAfterLateWork) }
            if ignoredRemindersEnabled { kinds.insert(.ignoredReminders) }
            return kinds
        }
    }

    // From UserProfile.swift
    @Model
    final class UserProfile {
        var weightKg: Double
        var heightCm: Double
        var age: Int
        var sexRaw: String
        var activityMultiplier: Double
        var currentModeRaw: String
        var lateNightModeActiveToday: Bool
        var lateNightActivatedOn: Date?
        /// Where you train (PLAN-016; schema V7). Starts on gym so nothing changes until you switch.
        var trainingPlaceRaw: String = TrainingPlace.gym.rawValue
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var sex: Sex {
            get { Sex(rawValue: sexRaw) ?? .male }
            set { sexRaw = newValue.rawValue }
        }

        var currentMode: AppMode {
            get { AppMode(rawValue: currentModeRaw) ?? .normal }
            set { currentModeRaw = newValue.rawValue }
        }

        var trainingPlace: TrainingPlace {
            get { TrainingPlace(rawValue: trainingPlaceRaw) ?? .gym }
            set { trainingPlaceRaw = newValue.rawValue }
        }

        init(
            weightKg: Double = 85,
            heightCm: Double = 179,
            age: Int = 25,
            sex: Sex = .male,
            activityMultiplier: Double = 1.4,
            currentMode: AppMode = .normal,
            lateNightModeActiveToday: Bool = false,
            lateNightActivatedOn: Date? = nil
        ) {
            self.weightKg = weightKg
            self.heightCm = heightCm
            self.age = age
            self.sexRaw = sex.rawValue
            self.activityMultiplier = activityMultiplier
            self.currentModeRaw = currentMode.rawValue
            self.lateNightModeActiveToday = lateNightModeActiveToday
            self.lateNightActivatedOn = lateNightActivatedOn
        }

        func resetLateNightIfNeeded(now: Date = Date(), calendar: Calendar = .current) {
            guard lateNightModeActiveToday else { return }
            guard let activatedOn = lateNightActivatedOn else {
                lateNightModeActiveToday = false
                return
            }
            if !calendar.isDate(activatedOn, inSameDayAs: now) {
                lateNightModeActiveToday = false
                lateNightActivatedOn = nil
                markDirty(at: now)
            }
        }

        func activateLateNightMode(at now: Date = Date()) {
            lateNightModeActiveToday = true
            lateNightActivatedOn = now
            markDirty(at: now)
        }
    }

    // From WalkDay.swift
    @Model
    final class WalkDay {
        /// Start of the day the walk belongs to (`init` normalizes it).
        var date: Date = Date()
        var statusRaw: String = WalkDayStatus.done.rawValue
        var stepCount: Int?
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var status: WalkDayStatus {
            get { WalkDayStatus(rawValue: statusRaw) ?? .done }
            set { statusRaw = newValue.rawValue }
        }

        init(date: Date, status: WalkDayStatus, stepCount: Int? = nil, calendar: Calendar = .current) {
            self.date = calendar.startOfDay(for: date)
            self.statusRaw = status.rawValue
            self.stepCount = stepCount
        }
    }

    // From WeightEntry.swift
    @Model
    final class WeightEntry {
        var date: Date
        var weightKg: Double
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        init(date: Date = Date(), weightKg: Double) {
            self.date = date
            self.weightKg = weightKg
        }
    }

    // From WorkoutSession.swift
    @Model
    final class WorkoutSession {
        var date: Date
        var splitDayRaw: String
        var notes: String?
        var isDeload: Bool = false
        @Relationship(deleteRule: .cascade, inverse: \SetLog.session)
        var setLogs: [SetLog]
        var id: UUID = UUID()
        var createdAt: Date = Date()
        var updatedAt: Date = Date()
        var isDeleted: Bool = false
        var syncStatusRaw: String = SyncStatus.notSynced.rawValue

        var splitDay: SplitDay {
            get { SplitDay(rawValue: splitDayRaw) ?? .rest }
            set { splitDayRaw = newValue.rawValue }
        }

        init(
            date: Date = Date(),
            splitDay: SplitDay,
            notes: String? = nil,
            isDeload: Bool = false,
            setLogs: [SetLog] = []
        ) {
            self.date = date
            self.splitDayRaw = splitDay.rawValue
            self.notes = notes
            self.isDeload = isDeload
            self.setLogs = setLogs
        }
    }
}

// The frozen UserProfile's methods call `markDirty`, so it keeps the protocol conformance it had.
// Conformances add no stored properties and don't change the schema.
extension AnchorSchemaV7.UserProfile: SyncableRecord {}
