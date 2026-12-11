import Foundation
import SwiftData

/// One day's walk: done or skipped, with the step count when step counting is on (PLAN-016, schema V7).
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

extension WalkDay: SyncableRecord {}
