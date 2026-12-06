import Foundation
import XCTest
@testable import Anchor

/// The protected sleep window (PLAN-005 step 2, P3-D).
final class SleepWindowTests: XCTestCase {
    private let plan = SleepPlan.default

    func testNormalNightProtectsWindDownToWake() {
        let night = plan.night(of: at(2026, 9, 10, 12, 0), calendar: Self.utc)

        XCTAssertEqual(night.windDownStart, at(2026, 9, 10, 21, 45))
        XCTAssertEqual(night.bedtime, at(2026, 9, 10, 22, 30))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 7, 0))
        XCTAssertFalse(night.bedtimeMoved)
        XCTAssertFalse(night.wakeMoved)
        XCTAssertEqual(night.protected.duration, 9.25 * 3600)
    }

    func testLateWorkWithinTheCapMovesBedtimeNotWake() {
        let night = plan.night(of: at(2026, 9, 10, 12, 0), workEndsAt: at(2026, 9, 10, 22, 30), calendar: Self.utc)

        XCTAssertEqual(night.windDownStart, at(2026, 9, 10, 22, 30))
        XCTAssertEqual(night.bedtime, at(2026, 9, 10, 23, 15))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 7, 0))
        XCTAssertTrue(night.bedtimeMoved)
        XCTAssertFalse(night.wakeMoved, "23:15 to 07:00 is still more than 7 h")
    }

    func testLateWorkBeyondTheCapShortensWindDown() {
        // Cap is 22:30 + 90 min = 00:00. Work ends 23:40, so wind-down gets 20 min, not 45.
        let night = plan.night(of: at(2026, 9, 10, 12, 0), workEndsAt: at(2026, 9, 10, 23, 40), calendar: Self.utc)

        XCTAssertEqual(night.windDownStart, at(2026, 9, 10, 23, 40))
        XCTAssertEqual(night.bedtime, at(2026, 9, 11, 0, 0))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 7, 0), "Exactly 7 h, so the wake time holds")
        XCTAssertFalse(night.wakeMoved)
    }

    func testWakeMovesOnlyToKeepMinimumSleep() {
        var strict = plan
        strict.minimumSleepMinutes = 480
        let night = strict.night(of: at(2026, 9, 10, 12, 0), workEndsAt: at(2026, 9, 10, 23, 30), calendar: Self.utc)

        XCTAssertEqual(night.bedtime, at(2026, 9, 11, 0, 0))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 8, 0))
        XCTAssertTrue(night.wakeMoved)
    }

    func testWorkEndingPastTheCapNeverPutsBedtimeBeforeWorkEnds() {
        let night = plan.night(of: at(2026, 9, 10, 12, 0), workEndsAt: at(2026, 9, 11, 1, 0), calendar: Self.utc)

        XCTAssertEqual(night.bedtime, at(2026, 9, 11, 1, 0))
        XCTAssertEqual(night.windDownStart, at(2026, 9, 11, 1, 0))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 8, 0))
    }

    func testEarlyWorkEndLeavesTheNightAlone() {
        let night = plan.night(of: at(2026, 9, 10, 12, 0), workEndsAt: at(2026, 9, 10, 21, 0), calendar: Self.utc)
        XCTAssertFalse(night.bedtimeMoved)
        XCTAssertEqual(night.windDownStart, at(2026, 9, 10, 21, 45))
    }

    func testBedtimeAfterMidnightBelongsToTheFollowingEarlyHours() {
        var owl = plan
        owl.bedtimeHour = 0
        owl.bedtimeMinute = 30
        owl.wakeHour = 8
        let night = owl.night(of: at(2026, 9, 10, 12, 0), calendar: Self.utc)

        XCTAssertEqual(night.windDownStart, at(2026, 9, 10, 23, 45))
        XCTAssertEqual(night.bedtime, at(2026, 9, 11, 0, 30))
        XCTAssertEqual(night.wake, at(2026, 9, 11, 8, 0))
        XCTAssertEqual(owl.windDownStart.hour, 23)
        XCTAssertEqual(owl.windDownStart.minute, 45)
    }

    func testWindDownStartWrapsBeforeMidnight() {
        var early = plan
        early.bedtimeHour = 0
        early.bedtimeMinute = 15
        early.windDownMinutes = 60
        XCTAssertEqual(early.windDownStart.hour, 23)
        XCTAssertEqual(early.windDownStart.minute, 15)
    }

    func testSpringForwardNightIsAnHourShorterInRealTime() {
        // Europe/London: clocks go 01:00 → 02:00 on 29 March 2026.
        let london = Self.calendar("Europe/London")
        let night = plan.night(of: at(2026, 3, 28, 12, 0, calendar: london), calendar: london)

        XCTAssertEqual(night.bedtime, at(2026, 3, 28, 22, 30, calendar: london))
        XCTAssertEqual(night.wake, at(2026, 3, 29, 7, 0, calendar: london))
        XCTAssertEqual(night.wake.timeIntervalSince(night.bedtime), 7.5 * 3600)
        XCTAssertFalse(night.wakeMoved, "7.5 h of real sleep still meets the 7 h minimum")
    }

    func testPlannableDayRunsFromWakeToWindDown() {
        let day = plan.plannableDay(on: at(2026, 9, 10, 12, 0), calendar: Self.utc)
        XCTAssertEqual(day.start, at(2026, 9, 10, 7, 0))
        XCTAssertEqual(day.end, at(2026, 9, 10, 21, 45))
    }

    func testPlannableDayStartsLaterAfterLateWorkLastNight() {
        var strict = plan
        strict.minimumSleepMinutes = 480
        let day = strict.plannableDay(
            on: at(2026, 9, 10, 12, 0),
            lastNightWorkEndedAt: at(2026, 9, 9, 23, 30),
            calendar: Self.utc
        )
        XCTAssertEqual(day.start, at(2026, 9, 10, 8, 0))
    }

    // MARK: - Helpers

    private static let utc: Calendar = calendar("UTC")

    private static func calendar(_ identifier: String) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: identifier)!
        return value
    }

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, calendar: Calendar = SleepWindowTests.utc) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
