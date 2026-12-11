import Foundation
import SwiftData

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
    /// False turns the item off in checklist settings; its history is kept (PLAN-019, schema V8).
    var isActive: Bool = true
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

extension DailyChecklistItem: SyncableRecord {}
