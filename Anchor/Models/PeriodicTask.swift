import Foundation
import SwiftData

@Model
final class PeriodicTask {
    var title: String
    var cadenceDays: Int
    var lastCompletedDate: Date?
    var activeInModesRaw: [String]
    var pausesDuringAway: Bool
    var reminderKey: String = UUID().uuidString
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isDeleted: Bool = false
    var syncStatusRaw: String = SyncStatus.notSynced.rawValue

    var activeInModes: [AppMode] {
        get { activeInModesRaw.compactMap(AppMode.init(rawValue:)) }
        set { activeInModesRaw = newValue.map(\.rawValue) }
    }

    var nextDueDate: Date? { nextDueDate(now: Date(), calendar: .current) }

    var isOverdue: Bool { isOverdue(now: Date(), calendar: .current) }

    var daysOverdue: Int { daysOverdue(now: Date(), calendar: .current) }

    var isSeverelyOverdue: Bool { daysOverdue >= 3 }

    // Clock-injectable forms. The properties above delegate to these with the real clock.

    /// A task that was never completed is due now.
    func nextDueDate(now: Date, calendar: Calendar) -> Date? {
        guard let last = lastCompletedDate else { return now }
        return calendar.date(byAdding: .day, value: cadenceDays, to: last)
    }

    func isOverdue(now: Date, calendar: Calendar) -> Bool {
        guard let due = nextDueDate(now: now, calendar: calendar) else { return true }
        return due < calendar.startOfDay(for: now)
    }

    func isDueTodayOrOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due = nextDueDate(now: now, calendar: calendar) else { return true }
        return calendar.startOfDay(for: due) <= calendar.startOfDay(for: now)
    }

    func daysOverdue(now: Date, calendar: Calendar) -> Int {
        guard isOverdue(now: now, calendar: calendar), let due = nextDueDate(now: now, calendar: calendar) else { return 0 }
        return max(0, calendar.daysBetween(due, and: now))
    }

    func isSeverelyOverdue(now: Date, calendar: Calendar) -> Bool {
        daysOverdue(now: now, calendar: calendar) >= 3
    }

    init(
        title: String,
        cadenceDays: Int,
        lastCompletedDate: Date? = nil,
        activeInModes: [AppMode] = [.livingAlone],
        pausesDuringAway: Bool = true,
        reminderKey: String = UUID().uuidString
    ) {
        self.title = title
        self.cadenceDays = cadenceDays
        self.lastCompletedDate = lastCompletedDate
        self.activeInModesRaw = activeInModes.map(\.rawValue)
        self.pausesDuringAway = pausesDuringAway
        self.reminderKey = reminderKey
    }
}

extension PeriodicTask: SyncableRecord {}
