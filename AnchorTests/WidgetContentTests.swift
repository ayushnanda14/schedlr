import Foundation
import XCTest
@testable import Anchor

/// The widget lines (PLAN-018 step 12). Monday 7 September 2026, UTC.
final class WidgetContentTests: XCTestCase {
    private let calendar = GoalDomainTests.mondayFirst
    private let lunch = WidgetSnapshot.Item(title: "Lunch", startAt: nil, endAt: nil)

    func testABlockInProgressShowsUntilAndProgress() {
        let snapshot = WidgetSnapshot(
            generatedAt: at(10, 30),
            current: .init(title: "Deep work", startAt: at(10), endAt: at(11)),
            next: .init(title: "Lunch", startAt: at(12), endAt: at(13)),
            status: .init(title: "Working", since: at(9))
        )
        let content = WidgetContent(snapshot, at: at(10, 30), calendar: calendar)
        XCTAssertEqual(content.title, "Deep work", "The block wins over the status")
        XCTAssertEqual(content.detail, "until \(time(at(11)))")
        XCTAssertEqual(content.progress ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(content.line, "Deep work until \(time(at(11)))")
        XCTAssertEqual(content.nextLine, "Next \(time(at(12))) · Lunch")
        XCTAssertFalse(content.isQuiet)
    }

    func testStatusOnlyReadsLikeToday() {
        let snapshot = WidgetSnapshot(generatedAt: at(10, 30), status: .init(title: "Cleaning", since: at(10, 15)))
        let content = WidgetContent(snapshot, at: at(10, 30), calendar: calendar)
        XCTAssertEqual(content.line, "Cleaning since \(time(at(10, 15)))")
        XCTAssertNil(content.progress)
        XCTAssertNil(content.nextLine)
    }

    func testEmptyAndMissing() {
        for snapshot in [nil, WidgetSnapshot(generatedAt: at(10))] {
            let content = WidgetContent(snapshot, at: at(10), calendar: calendar)
            XCTAssertEqual(content.line, "Nothing planned right now")
            XCTAssertTrue(content.isQuiet)
        }
        let open = WidgetContent(WidgetSnapshot(generatedAt: at(10), next: lunch), at: at(10), calendar: calendar)
        XCTAssertEqual(open.nextLine, "Next · Lunch", "No start time")
    }

    func testAwayHidesNext() {
        var snapshot = WidgetSnapshot(generatedAt: at(10), isAway: true)
        snapshot.next = lunch
        let content = WidgetContent(snapshot, at: at(10), calendar: calendar)
        XCTAssertEqual(content.line, "Away mode")
        XCTAssertTrue(content.isAway)
        XCTAssertNil(content.nextLine)
    }

    func testAnEarlierDaysStatusOrAwayShowsTheEmptyState() {
        let nextDay = calendar.date(byAdding: .minute, value: 90, to: at(23))!
        let status = WidgetSnapshot(generatedAt: at(23), status: .init(title: "Cleaning", since: at(22)))
        XCTAssertEqual(WidgetContent(status, at: nextDay, calendar: calendar).line, "Nothing planned right now", "00:30 next day")
        let away = WidgetContent(WidgetSnapshot(generatedAt: at(23), isAway: true), at: nextDay, calendar: calendar)
        XCTAssertEqual(away.line, "Nothing planned right now")
        XCTAssertFalse(away.isAway)
    }

    func testGoalTotals() {
        XCTAssertNil(WidgetContent.goalTotals(nil, at: at(10), calendar: calendar))
        XCTAssertNil(WidgetContent.goalTotals(WidgetSnapshot(generatedAt: at(10)), at: at(10), calendar: calendar))
        let totals = WidgetContent.goalTotals(WidgetSnapshot(generatedAt: at(10), goals: [
            .init(title: "Read", done: 1, target: 3), .init(title: "Gym", done: 4, target: 4),
        ]), at: at(10), calendar: calendar)
        XCTAssertEqual(totals?.done, 5)
        XCTAssertEqual(totals?.target, 7)
    }

    private func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: hour, minute: minute))!
    }
}
