import Foundation
import SwiftData

/// The protected sleep window the planner works around (PLAN-005, schema V2). One live record,
/// created on first launch after the update from the bedtime reminder setting.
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

extension SleepSchedule: SyncableRecord {}

extension SleepSchedule {
    var plan: SleepPlan {
        SleepPlan(
            bedtimeHour: bedtimeHour,
            bedtimeMinute: bedtimeMinute,
            wakeHour: wakeHour,
            wakeMinute: wakeMinute,
            minimumSleepMinutes: max(240, minimumSleepMinutes),
            windDownMinutes: max(0, windDownMinutes),
            maxLateShiftMinutes: max(0, maxLateShiftMinutes)
        )
    }
}
