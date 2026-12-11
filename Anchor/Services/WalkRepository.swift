import Foundation
import SwiftData

/// Reads and writes of `WalkDay` (PLAN-016): one row per day, done or skipped, with its steps.
extension LocalSwiftDataStore {
    /// The day's walk, if you've answered it.
    func walkDay(on date: Date) -> WalkDay? {
        let day = clock.calendar.startOfDay(for: date)
        return activeWalkDays().first { $0.date == day }
    }

    /// Marks the day's walk done or skipped, replacing an earlier answer that day.
    func setWalk(_ status: WalkDayStatus, on date: Date) {
        if let existing = walkDay(on: date) {
            existing.status = status
            existing.markDirty(at: clock.now)
        } else {
            let walk = WalkDay(date: date, status: status, calendar: clock.calendar)
            walk.createdAt = clock.now
            walk.updatedAt = clock.now
            context.insert(walk)
        }
        save()
        NotificationScheduler.refreshSoon(context: context)
    }

    /// Undo: the day's walk goes back to unanswered.
    func clearWalk(on date: Date) {
        guard let walk = walkDay(on: date) else { return }
        walk.markDeleted(at: clock.now)
        save()
        NotificationScheduler.refreshSoon(context: context)
    }

    /// Today's step total from the phone (PLAN-016). Kept on a day you've already answered;
    /// reaching `target` marks an unanswered day done. No refresh here: the refresh calls this.
    func recordSteps(_ steps: Int, on date: Date, target: Int) {
        if let walk = walkDay(on: date) {
            guard walk.stepCount != steps else { return }
            walk.stepCount = steps
            walk.markDirty(at: clock.now)
        } else if steps >= target {
            let walk = WalkDay(date: date, status: .done, stepCount: steps, calendar: clock.calendar)
            walk.createdAt = clock.now
            walk.updatedAt = clock.now
            context.insert(walk)
        } else {
            return
        }
        save()
    }

    /// Days from `start` on whose walk is done or skipped: they get no more nudges.
    func walkAnsweredDays(since start: Date) -> Set<Date> {
        Set(activeWalkDays().filter { $0.date >= clock.calendar.startOfDay(for: start) }.map(\.date))
    }

    /// Days walked in the calendar week holding `date`.
    func walksDone(inWeekOf date: Date) -> Int {
        guard let week = clock.calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return activeWalkDays().filter { $0.status == .done && week.contains($0.date) }.count
    }

    private func activeWalkDays() -> [WalkDay] {
        (try? context.fetch(FetchDescriptor<WalkDay>(predicate: #Predicate { $0.isDeleted == false }))) ?? []
    }
}
