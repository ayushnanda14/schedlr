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

// MARK: - The checklist you control (PLAN-019)

extension DailyChecklistItem {
    /// The gym item itself, not the snack or meal around it. Found by category, so it survives a rename.
    var isWorkoutItem: Bool {
        category == .gym && !title.contains("Pre-workout") && !title.contains("Post-workout")
    }

    /// At home the gym item reads "Workout" while it still has its seeded title; a renamed one
    /// shows your name. The stored title is unchanged.
    var readsAsWorkoutAtHome: Bool { isWorkoutItem && title == "Gym session" }

    func displayTitle(trainingPlace: TrainingPlace) -> String {
        readsAsWorkoutAtHome && trainingPlace == .home ? "Workout" : title
    }

    /// Today's checklist: switched on, not deleted, and in the current mode. `isSoftDeleted`, not
    /// `isDeleted`, because a Swift read of `isDeleted` misses a soft delete (TD-019).
    static func today(_ items: [DailyChecklistItem], mode: AppMode) -> [DailyChecklistItem] {
        items.filter { !$0.isSoftDeleted && $0.isActive && $0.applicableModes.contains(mode) }
    }
}
