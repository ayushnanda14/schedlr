import Foundation
import SwiftData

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

extension NotificationPreferences: SyncableRecord {}
