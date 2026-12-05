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
