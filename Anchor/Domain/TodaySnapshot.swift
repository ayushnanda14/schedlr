import Foundation

struct TodaySnapshot: Sendable, Equatable {
    var now: Date
    var current: TodayTimelineItem?
    var next: TodayTimelineItem?
    var later: [TodayTimelineItem]

    var hasAnyPlannedItems: Bool {
        current != nil || next != nil || !later.isEmpty
    }
}

struct TodayTimelineItem: Identifiable, Sendable, Equatable {
    enum Kind: String, Sendable {
        case fixedCommitment
        case taskBlock
        case buffer
        case dayException
    }

        var id: UUID
        var title: String
        var detail: String
        var startAt: Date? = nil
        var endAt: Date? = nil
        var kind: Kind
        var isLocked: Bool
        var timeBlockID: UUID? = nil
        var activityID: UUID? = nil
        var planTaskID: UUID? = nil
        var exceptionID: UUID? = nil
        var isCorrected: Bool = false
        var plannedTitle: String? = nil
        /// For a goal session (PLAN-006): its kind and topic, e.g. "Revision · Trees and graphs".
        var goalContext: String? = nil
        var goalSessionKind: GoalSessionKind? = nil
        /// The goal a session belongs to. Its title is the goal's, edited in Goals (PLAN-006).
        var goalID: UUID? = nil
}

extension TodayTimelineItem {
    /// How far through its time range the item is at `now`, from 0 to 1. Nil when the item
    /// has no range (an unscheduled task) or the range is empty.
    func progress(at now: Date) -> Double? {
        guard let startAt, let endAt, endAt > startAt else { return nil }
        let elapsed = now.timeIntervalSince(startAt) / endAt.timeIntervalSince(startAt)
        return min(max(elapsed, 0), 1)
    }
}

extension TodayTimelineItem {
    /// Whole minutes between start and end, or nil without a range.
    var durationMinutes: Int? {
        guard let startAt, let endAt, endAt > startAt else { return nil }
        return Int((endAt.timeIntervalSince(startAt) / 60).rounded())
    }
}

/// Short, calm wording for times on Today: "45 min", "1 h", "1 h 30 min".
/// Same wording as `DurationFormatting.string`, but unclamped: Today shows remaining time,
/// which can be a minute or two.
enum TodayFormat {
    static func duration(minutes: Int) -> String {
        let minutes = max(minutes, 0)
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder) min" }
        if remainder == 0 { return "\(hours) h" }
        return "\(hours) h \(remainder) min"
    }
}

/// The glance figures under Today's header: checklist progress and the longest current
/// streak. Pure, so it is computed outside the view and tested.
struct TodayGlance: Equatable {
    struct Item: Equatable {
        var title: String
        var isDone: Bool
        var streakDays: Int
    }

    var done: Int
    var total: Int
    var bestStreak: (title: String, days: Int)?

    var remaining: Int { total - done }

    init(items: [Item]) {
        total = items.count
        done = items.filter(\.isDone).count
        let best = items.filter { $0.streakDays > 0 }.max { lhs, rhs in
            lhs.streakDays == rhs.streakDays ? lhs.title > rhs.title : lhs.streakDays < rhs.streakDays
        }
        bestStreak = best.map { ($0.title, $0.streakDays) }
    }

    static func == (lhs: TodayGlance, rhs: TodayGlance) -> Bool {
        lhs.done == rhs.done && lhs.total == rhs.total
            && lhs.bestStreak?.title == rhs.bestStreak?.title && lhs.bestStreak?.days == rhs.bestStreak?.days
    }
}
