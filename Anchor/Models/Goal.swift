import Foundation
import SwiftData

/// A long-term goal with a weekly target (PLAN-006, P4-A/P4-B). Its sessions are `TimeBlock`s
/// linked by `goalID` and owned by the goal's `Activity`, so Today, the planner, reminders and
/// completion treat them like any other planned work. Progress is derived from those blocks.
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

extension Goal: SyncableRecord {}

/// Something to study within a goal (P4-E). When it was studied, and how often, is derived from
/// completed sessions that target it (`TimeBlock.goalTopicID`), so undoing a completion undoes
/// the study too. Its state follows: see `RevisionSchedule`.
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

extension GoalTopic: SyncableRecord {}

/// A checkpoint within a goal, optionally with a target date.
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

extension GoalMilestone: SyncableRecord {}
