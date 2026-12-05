import Foundation
import SwiftData
import XCTest
@testable import Anchor

@MainActor
final class StreakMathTests: XCTestCase {
    private var container: ModelContainer!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: consecutiveStreak

    func testNoCompletionsIsZero() {
        XCTAssertEqual(StreakMath.consecutiveStreak(from: [], calendar: calendar), 0)
    }

    func testConsecutiveDaysCount() {
        let dates = [day(1), day(2), day(3)]
        XCTAssertEqual(StreakMath.consecutiveStreak(from: dates, calendar: calendar), 3)
    }

    func testSeveralCompletionsOnOneDayCountOnce() {
        let dates = [day(2, hour: 7), day(2, hour: 21), day(3)]
        XCTAssertEqual(StreakMath.consecutiveStreak(from: dates, calendar: calendar), 2)
    }

    func testGapStartsANewRunAtTheLatestCompletion() {
        let dates = [day(1), day(2), day(4)]
        XCTAssertEqual(StreakMath.consecutiveStreak(from: dates, calendar: calendar), 1)
    }

    func testInputOrderDoesNotMatter() {
        let dates = [day(3), day(1), day(2)]
        XCTAssertEqual(StreakMath.consecutiveStreak(from: dates, calendar: calendar), 3)
    }

    // MARK: recompute

    func testRecomputeChecklistIgnoresDeletedAndOtherItemsEvents() {
        let item = DailyChecklistItem(title: "Water", category: .gym, applicableModes: [.normal])
        let other = UUID()
        let kept = [day(1), day(2)].map {
            ChecklistCompletionEvent(checklistItemID: item.id, completedAt: $0, modeAtCompletion: .normal)
        }
        let deleted = ChecklistCompletionEvent(checklistItemID: item.id, completedAt: day(3), modeAtCompletion: .normal)
        deleted.markDeleted()
        let foreign = ChecklistCompletionEvent(checklistItemID: other, completedAt: day(5), modeAtCompletion: .normal)
        let context = container.mainContext
        context.insert(item)
        (kept + [deleted, foreign]).forEach(context.insert)

        StreakMath.recompute(item: item, events: kept + [deleted, foreign], calendar: calendar)

        XCTAssertEqual(item.streakCount, 2)
        XCTAssertEqual(item.lastCompletedDate, day(2))
    }

    func testRecomputeTaskUsesLatestLiveEvent() {
        let task = PeriodicTask(title: "Dishes", cadenceDays: 2)
        let live = PeriodicTaskCompletionEvent(periodicTaskID: task.id, completedAt: day(2))
        let deleted = PeriodicTaskCompletionEvent(periodicTaskID: task.id, completedAt: day(4))
        deleted.markDeleted()
        let context = container.mainContext
        context.insert(task)
        context.insert(live)
        context.insert(deleted)

        StreakMath.recompute(task: task, events: [live, deleted], calendar: calendar)

        XCTAssertEqual(task.lastCompletedDate, day(2))
    }

    func testRecomputeWithOnlyDeletedEventsClearsLastCompletion() {
        let task = PeriodicTask(title: "Dishes", cadenceDays: 2, lastCompletedDate: day(1))
        let deleted = PeriodicTaskCompletionEvent(periodicTaskID: task.id, completedAt: day(1))
        deleted.markDeleted()
        let context = container.mainContext
        context.insert(task)
        context.insert(deleted)

        StreakMath.recompute(task: task, events: [deleted], calendar: calendar)

        XCTAssertNil(task.lastCompletedDate)
    }

    private func day(_ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour))!
    }
}
