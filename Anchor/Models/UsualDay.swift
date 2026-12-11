import Foundation
import SwiftData

/// What a normal day of the week looks like, for proposing that day's plan (PLAN-019, schema V8).
/// Times are minutes after midnight in the local calendar.
@Model
final class UsualDay {
    /// Calendar weekday: 1 = Sunday … 7 = Saturday
    var weekday: Int = 1
    var isWorkDay: Bool = true
    var workStartMinute: Int = 600
    var workEndMinute: Int = 1140
    var lunchMinute: Int = 810
    var dinnerMinute: Int = 1230
    var includesWorkout: Bool = true
    var includesGoalSessions: Bool = true
    var includesWindDown: Bool = true
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isDeleted: Bool = false
    var syncStatusRaw: String = SyncStatus.notSynced.rawValue

    init(
        weekday: Int,
        isWorkDay: Bool,
        workStartMinute: Int = 600,
        workEndMinute: Int = 1140,
        lunchMinute: Int = 810,
        dinnerMinute: Int = 1230,
        includesWorkout: Bool = true,
        includesGoalSessions: Bool = true,
        includesWindDown: Bool = true
    ) {
        self.weekday = weekday
        self.isWorkDay = isWorkDay
        self.workStartMinute = workStartMinute
        self.workEndMinute = workEndMinute
        self.lunchMinute = lunchMinute
        self.dinnerMinute = dinnerMinute
        self.includesWorkout = includesWorkout
        self.includesGoalSessions = includesGoalSessions
        self.includesWindDown = includesWindDown
    }

    /// Monday to Friday work 10:00–19:00; Saturday and Sunday are off with the same hours stored.
    /// Lunch 13:30, dinner 20:30, every routine included.
    static func defaults() -> [UsualDay] {
        (1...7).map { UsualDay(weekday: $0, isWorkDay: (2...6).contains($0)) }
    }

    /// Inserts the seven defaults when no usual day exists yet; does nothing otherwise.
    static func ensure(in context: ModelContext) {
        var descriptor = FetchDescriptor<UsualDay>(predicate: #Predicate<UsualDay> { $0.isDeleted == false })
        descriptor.fetchLimit = 1
        // A failed fetch inserts nothing, so it can never duplicate the week.
        guard let count = try? context.fetchCount(descriptor), count == 0 else { return }
        defaults().forEach(context.insert)
        context.saveLogged()
    }
}

extension UsualDay: SyncableRecord {}
