import Foundation
import XCTest
@testable import Anchor

final class PeriodicTaskDueTests: XCTestCase {
    private var calendar: Calendar!

    override func setUp() {
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
    }

    func testNeverCompletedIsDueNowButNotOverdue() {
        let task = PeriodicTask(title: "Laundry", cadenceDays: 3)
        let now = day(10)
        XCTAssertEqual(task.nextDueDate(now: now, calendar: calendar), now)
        XCTAssertTrue(task.isDueTodayOrOverdue(now: now, calendar: calendar))
        XCTAssertFalse(task.isOverdue(now: now, calendar: calendar))
        XCTAssertEqual(task.daysOverdue(now: now, calendar: calendar), 0)
    }

    func testNotDueBeforeCadenceElapses() {
        let task = PeriodicTask(title: "Laundry", cadenceDays: 3, lastCompletedDate: day(1))
        XCTAssertFalse(task.isDueTodayOrOverdue(now: day(3), calendar: calendar))
        XCTAssertFalse(task.isOverdue(now: day(3), calendar: calendar))
    }

    func testDueOnTheCadenceDayButNotOverdue() {
        let task = PeriodicTask(title: "Laundry", cadenceDays: 3, lastCompletedDate: day(1))
        let now = day(4, hour: 20)
        XCTAssertTrue(task.isDueTodayOrOverdue(now: now, calendar: calendar))
        XCTAssertFalse(task.isOverdue(now: now, calendar: calendar))
        XCTAssertEqual(task.daysOverdue(now: now, calendar: calendar), 0)
    }

    func testOverdueDayCountAndSeverity() {
        let task = PeriodicTask(title: "Laundry", cadenceDays: 3, lastCompletedDate: day(1))
        XCTAssertTrue(task.isOverdue(now: day(5), calendar: calendar))
        XCTAssertEqual(task.daysOverdue(now: day(5), calendar: calendar), 1)
        XCTAssertFalse(task.isSeverelyOverdue(now: day(6), calendar: calendar))
        XCTAssertEqual(task.daysOverdue(now: day(7), calendar: calendar), 3)
        XCTAssertTrue(task.isSeverelyOverdue(now: day(7), calendar: calendar))
    }

    func testDayBoundaryUsesCalendarDaysNotHours() {
        // Completed late at night; next due is computed from that timestamp, compared by calendar day.
        let task = PeriodicTask(title: "Dishes", cadenceDays: 1, lastCompletedDate: day(1, hour: 23))
        XCTAssertFalse(task.isDueTodayOrOverdue(now: day(1, hour: 23), calendar: calendar))
        XCTAssertTrue(task.isDueTodayOrOverdue(now: day(2, hour: 0), calendar: calendar))
    }

    private func day(_ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour))!
    }
}
