import Foundation

enum NotificationKind: String, Codable, Equatable, CaseIterable {
    case gym
    case movement
    case bedtime
    case periodicTask
    case periodicTaskBatch
    /// The start of a block in the Today timeline.
    case timeBlock
    /// The morning briefing at wake (PLAN-007).
    case morningBriefing
    /// "Are you up?" after the wake alarm (PLAN-012).
    case wakeCheck
    /// "When did you get to sleep?" after waking (PLAN-012).
    case sleepCheck
    /// A daily walk nudge (PLAN-016).
    case walk
    /// A kind this build doesn't recognize (for example, written by a newer build).
    /// Never triggers a completion write.
    case unknown

    init(decoding raw: String?) {
        self = raw.flatMap(NotificationKind.init(rawValue:)) ?? .unknown
    }

    /// Reminders tied to a planned start time. Requested as time-sensitive so they can break
    /// through Focus. iOS only honours that once the Time Sensitive Notifications capability is added
    /// (PLAN-003 P1-B, after decision D-03); until then they are delivered as normal.
    var isTimeSensitive: Bool {
        self == .gym || self == .timeBlock
    }
}

enum NotificationActionID: String, Equatable {
    case done = "anchor.done"
    case snooze = "anchor.snooze"
    case view = "anchor.view"
    /// Gym: open the Workout tab.
    case start = "anchor.start"
    /// A fixed 15-minute snooze that keeps the reminder's actions.
    case plus15 = "anchor.plus15"
    /// Gym: skip today. Block: skip this block.
    case skip = "anchor.skip"
    /// Bedtime acknowledgement.
    case windDown = "anchor.winddown"
    /// Wake check: you're up.
    case imUp = "anchor.up"
    /// Wake check: ask again in 10 minutes.
    case moreTime = "anchor.more10"
    /// Sleep question: got to sleep at the usual bedtime.
    case sleptOnTime = "anchor.slept.ontime"
    /// Sleep question: about an hour after the usual bedtime.
    case sleptLate = "anchor.slept.late"
    /// Sleep question: type the time (a text-input action).
    case sleptAt = "anchor.slept.at"
    /// Walk: ask again in 30 minutes, once.
    case later = "anchor.later"
    /// Walk: no walk today.
    case skipToday = "anchor.skiptoday"
    /// The workout reminder at home: open the workout log (PLAN-019 P19-D).
    case logWorkout = "anchor.logworkout"

    /// The actions each kind offers (PLAN-003 "Actions").
    static func forKind(_ kind: NotificationKind) -> [NotificationActionID] {
        switch kind {
        case .gym: return [.start, .plus15, .skip]
        case .timeBlock: return [.done, .plus15, .skip]
        case .bedtime: return [.windDown, .plus15]
        case .periodicTask: return [.done, .snooze, .view]
        case .periodicTaskBatch, .movement, .unknown: return [.snooze, .view]
        case .morningBriefing: return [.view]
        case .wakeCheck: return [.imUp, .moreTime]
        case .sleepCheck: return [.sleptOnTime, .sleptLate, .sleptAt]
        case .walk: return [.done, .later, .skipToday]
        }
    }
}

enum NotificationCategoryID: String, Equatable, CaseIterable {
    /// Periodic task: Done, Snooze, View. Also used by requests from earlier builds.
    case actionable = "anchor.actionable"
    case viewable = "anchor.viewable"
    case gym = "anchor.gym"
    /// The workout reminder at home: Log workout (PLAN-019 P19-D).
    case gymHome = "anchor.gym.home"
    case block = "anchor.block"
    case bedtime = "anchor.bedtime"
    /// Morning briefing: View only. Snoozing a briefing isn't offered.
    case briefing = "anchor.briefing"
    /// Wake check: I'm up, 10 more minutes (PLAN-012).
    case wakeCheck = "anchor.wakecheck"
    /// Sleep question: On time, About an hour late, Enter time (PLAN-012).
    case sleepCheck = "anchor.sleepcheck"
    /// Walk: Done, Later, Skip today (PLAN-016).
    case walk = "anchor.walk"
    /// The walk nudge Later brought back: Done, Skip today. Later is offered once.
    case walkAgain = "anchor.walk.again"

    static func forKind(_ kind: NotificationKind) -> NotificationCategoryID {
        switch kind {
        case .periodicTaskBatch, .movement, .unknown: return .viewable
        case .periodicTask: return .actionable
        case .gym: return .gym
        case .timeBlock: return .block
        case .bedtime: return .bedtime
        case .morningBriefing: return .briefing
        case .wakeCheck: return .wakeCheck
        case .sleepCheck: return .sleepCheck
        case .walk: return .walk
        }
    }
}

enum NotificationOutcome: String, Codable, Equatable {
    case delivered
    case opened
    case completed
    case snoozed
    case dismissed
    case rescheduled
    /// The user chose Skip on the reminder.
    case skipped
    /// The user chose Start on the reminder.
    case started
    /// PLAN-008 M3, ledger only: a refresh scheduled this reminder for `plannedFireAt`.
    case scheduled
    /// PLAN-008 M3, ledger only: a refresh took it back before its time, or notifications were off.
    case withdrawn
}

enum ActionEventSource: String, Codable, Equatable {
    case notification
    case inApp
}

struct NotificationPreferenceSnapshot: Equatable, Sendable {
    var gymEnabled: Bool
    var movementEnabled: Bool
    var bedtimeEnabled: Bool
    var periodicTasksEnabled: Bool
    var quietHoursEnabled: Bool
    var quietHoursStartHour: Int
    var quietHoursStartMinute: Int
    var quietHoursEndHour: Int
    var quietHoursEndMinute: Int
    var gymHour: Int
    var gymMinute: Int
    var bedtimeHour: Int
    var bedtimeMinute: Int
    var periodicTaskHour: Int
    var periodicTaskMinute: Int
    var movementStartHour: Int
    var movementStartMinute: Int
    var movementEndHour: Int
    var movementEndMinute: Int
    var batchLowPriority: Bool
    var snoozeMinutes: Int
    var blockRemindersEnabled: Bool = true
    /// The morning briefing notification (PLAN-007, schema V4).
    var briefingEnabled: Bool = true
    /// Whether the wake alarm is on (the wake check and the backup alarm follow it).
    var briefingAlarmEnabled: Bool = true
    /// PLAN-012 (schema V6).
    var wakeCheckEnabled: Bool = true
    var wakeCheckDelayMinutes: Int = 10
    var sleepQuestionEnabled: Bool = true
    var followUpEnabled: Bool = true
    /// PLAN-016 (schema V7): daily walk nudges. The scheduler reads `stepCountEnabled` and passes today's steps in.
    var walkEnabled: Bool = true
    var walkStepTarget: Int = 8000
    var walkFirstHour: Int = 13
    var walkFirstMinute: Int = 30
    var walkSecondHour: Int = 18
    var walkSecondMinute: Int = 30
    var stepCountEnabled: Bool = false
    /// Not stored: how long before the bedtime fields walk nudges stop. 0 when those fields
    /// already hold the wind-down start (the scheduler sets them from the sleep plan).
    var walkWindDownLeadMinutes: Int = 0

    static let `default` = NotificationPreferenceSnapshot(
        gymEnabled: true,
        movementEnabled: true,
        bedtimeEnabled: true,
        periodicTasksEnabled: true,
        quietHoursEnabled: true,
        quietHoursStartHour: 22,
        quietHoursStartMinute: 0,
        quietHoursEndHour: 6,
        quietHoursEndMinute: 0,
        gymHour: 7,
        gymMinute: 0,
        bedtimeHour: 22,
        bedtimeMinute: 30,
        periodicTaskHour: 8,
        periodicTaskMinute: 0,
        movementStartHour: 10,
        movementStartMinute: 30,
        movementEndHour: 18,
        movementEndMinute: 30,
        batchLowPriority: true,
        snoozeMinutes: 30
    )
}

/// One morning's follow-ups as the planner needs them (PLAN-012): the wake check, the sleep
/// question and the backup alarm. The wake check is the same morning's alarm plus a delay.
struct MorningFollowUp: Equatable, Sendable {
    /// Start of the morning's day.
    var day: Date
    /// That morning's briefing/alarm time (`BriefingSlot.fireAt`).
    var alarmAt: Date
    /// Times "10 more minutes" was used that morning (already capped at 2).
    var moreTimes: Int
    /// When "I'm up" was tapped, if it was.
    var wakeAnsweredAt: Date?
    /// The night before already has a bedtime.
    var bedLogged: Bool
}

/// One morning's briefing notification: when, and its one-line summary (PLAN-007).
struct BriefingReminder: Equatable, Sendable {
    var day: Date
    var fireAt: Date
    var summary: String
}

struct GymReminderDay: Equatable, Sendable {
    var weekday: Int
    var title: String
    var isRest: Bool
    /// Where you train (PLAN-016): only the wording changes at home.
    var place: TrainingPlace = .gym
}

struct TaskReminder: Equatable, Sendable {
    var id: UUID
    var reminderKey: String
    var title: String
    var isDueTodayOrOverdue: Bool
    var isOverdue: Bool
    var pausesDuringAway: Bool
    var activeInModes: [AppMode]
    var nextDueDate: Date?
}

/// A timeline block as the planner needs it: when it is, what it is, and whether it still matters.
struct TimelineBlockReminder: Equatable, Sendable {
    enum Role: Equatable, Sendable {
        /// An exercise commitment: drives the gym reminder instead of a block reminder.
        case exercise
        /// A sleep commitment: covered by the bedtime reminder, so no block reminder.
        case sleep
        /// Any other commitment or task block.
        case busy
        /// Slack time: never reminded, never suppresses anything.
        case buffer
    }

    var id: UUID
    var title: String
    var startAt: Date
    var endAt: Date
    var role: Role
    /// Completed, skipped, or its task closed: no reminder.
    var isDone: Bool
    /// From an accepted suggested day (PLAN-019): one reminder, no "Still on?" follow-up.
    var isRoutine: Bool = false

    /// Blocks that make a movement break unwelcome.
    var isOccupied: Bool { role != .buffer }

    func contains(_ date: Date) -> Bool { startAt <= date && date < endAt }
}

struct PlannedNotification: Equatable, Identifiable, Sendable {
    var id: String { identifier }
    var identifier: String
    var kind: NotificationKind
    var title: String
    var body: String
    var reason: String
    var fireAt: Date
    var relatedRecordIDs: [UUID]
    var actions: [NotificationActionID]
    var threadIdentifier: String
    var categoryID: NotificationCategoryID
}

extension PlannedNotification {
    var scheduled: ScheduledNotification {
        ScheduledNotification(
            identifier: identifier,
            title: title,
            body: body,
            threadIdentifier: threadIdentifier,
            payload: NotificationPayload(
                kind: kind,
                reason: reason,
                relatedIDs: relatedRecordIDs,
                plannedAt: fireAt,
                categoryID: categoryID.rawValue
            ),
            fireAt: fireAt
        )
    }
}

/// Metadata carried in a notification's `userInfo`, so any later handler (an action, a snooze,
/// delivery history) knows what the reminder was for and when it was planned to fire.
struct NotificationPayload: Equatable, Sendable {
    enum Key {
        static let kind = "kind"
        static let reason = "reason"
        static let relatedIDs = "relatedIDs"
        static let plannedAt = "plannedAt"
        static let category = "category"
    }

    var kind: NotificationKind
    var reason: String
    var relatedIDs: [UUID]
    /// When the original reminder was planned to fire. Nil for requests scheduled by older builds.
    var plannedAt: Date?
    var categoryID: String

    /// Property-list values only, as `userInfo` requires.
    var userInfo: [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [
            Key.kind: kind.rawValue,
            Key.reason: reason,
            Key.relatedIDs: relatedIDs.map(\.uuidString).joined(separator: ","),
            Key.category: categoryID
        ]
        if let plannedAt {
            info[Key.plannedAt] = plannedAt.timeIntervalSince1970
        }
        return info
    }

    /// Decodes leniently: unknown kinds become `.unknown`, malformed IDs are dropped, and a missing
    /// category falls back to the one the request was posted with.
    init(userInfo: [AnyHashable: Any], fallbackCategoryID: String) {
        kind = NotificationKind(decoding: userInfo[Key.kind] as? String)
        reason = userInfo[Key.reason] as? String ?? ""
        relatedIDs = (userInfo[Key.relatedIDs] as? String ?? "")
            .split(separator: ",")
            .compactMap { UUID(uuidString: String($0)) }
        plannedAt = (userInfo[Key.plannedAt] as? Double).map(Date.init(timeIntervalSince1970:))
        let category = userInfo[Key.category] as? String ?? ""
        categoryID = category.isEmpty ? fallbackCategoryID : category
    }

    init(kind: NotificationKind, reason: String, relatedIDs: [UUID], plannedAt: Date?, categoryID: String) {
        self.kind = kind
        self.reason = reason
        self.relatedIDs = relatedIDs
        self.plannedAt = plannedAt
        self.categoryID = categoryID
    }
}

/// A notification request as Anchor schedules it, independent of UserNotifications types.
struct ScheduledNotification: Equatable, Sendable {
    var identifier: String
    var title: String
    var body: String
    var threadIdentifier: String
    var payload: NotificationPayload
    /// Next fire date. Nil when a pending system request has no calendar trigger.
    var fireAt: Date?
}

/// What `NotificationPlanner.reconcile` decided: identifiers to remove, and requests to add or replace.
struct NotificationReconciliation: Equatable, Sendable {
    var remove: [String]
    var add: [PlannedNotification]
}

struct NotificationActionRequest: Equatable, Sendable {
    var actionIdentifier: String
    var kind: NotificationKind
    var relatedIDs: [UUID]
    var requestIdentifier: String
    var title: String
    var body: String
    var reason: String = ""
    var categoryID: String = NotificationCategoryID.viewable.rawValue
    /// When the reminder was planned to fire; recorded as the outcome's planned time.
    var plannedAt: Date? = nil
    /// What was typed into a text-input action ("I slept at...").
    var userText: String? = nil
}

enum NotificationActionResult: Equatable, Sendable {
    case ignored
    case completed(title: String)
    case snoozed(ScheduledNotification)
    case skipped
    /// Gym Start: the app should open on the Workout tab.
    case openWorkout
    case opened
    case dismissed
}

enum CompletionWriteResult: Equatable {
    case completed
    case alreadyCompleted
    case notFound
}

enum ScheduleShift: Equatable {
    case snooze
    case tonight
    case tomorrow
}

enum CompletionIdempotency {
    static func key(kind: String, recordID: UUID, day: Date, calendar: Calendar) -> String {
        let start = calendar.startOfDay(for: day)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "\(kind).\(recordID.uuidString).\(formatter.string(from: start))"
    }
}
