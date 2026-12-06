import Foundation
import XCTest
@testable import Anchor

/// Goal weeks, revision and week progress (PLAN-006 step 2).
final class GoalDomainTests: XCTestCase {
    // MARK: - Weeks (P4-B)

    func testWeekStartsOnTheCalendarsFirstWeekday() {
        let monday = GoalWeek.interval(containing: at(10, 15), calendar: Self.mondayFirst)
        XCTAssertEqual(monday.start, at(7, 0))
        XCTAssertEqual(monday.end, at(14, 0))

        let sunday = GoalWeek.interval(containing: at(10, 15), calendar: Self.sundayFirst)
        XCTAssertEqual(sunday.start, at(6, 0))
        XCTAssertEqual(sunday.end, at(13, 0))
    }

    func testRemainingDaysRunFromTodayToTheEndOfTheWeek() {
        let days = GoalWeek.remainingDays(from: at(10, 15), calendar: Self.mondayFirst)
        XCTAssertEqual(days, [at(10, 0), at(11, 0), at(12, 0), at(13, 0)])
        XCTAssertEqual(GoalWeek.remainingDays(from: at(13, 23), calendar: Self.mondayFirst), [at(13, 0)])
    }

    // MARK: - Revision (P4-E)

    func testRevisionComesBackAfterThreeSevenAndTwentyOneDays() {
        var topic = snapshot(studied: at(7, 18), count: 1)
        XCTAssertEqual(RevisionSchedule.dueDate(for: topic, calendar: Self.mondayFirst), at(10, 0))
        topic.studyCount = 2
        XCTAssertEqual(RevisionSchedule.dueDate(for: topic, calendar: Self.mondayFirst), at(14, 0))
        topic.studyCount = 3
        XCTAssertEqual(RevisionSchedule.dueDate(for: topic, calendar: Self.mondayFirst), at(28, 0))
        topic.studyCount = 9
        XCTAssertEqual(RevisionSchedule.dueDate(for: topic, calendar: Self.mondayFirst), at(28, 0), "21 days stays the longest interval")
    }

    func testTopicStates() {
        let calendar = Self.mondayFirst
        XCTAssertEqual(RevisionSchedule.state(of: snapshot(studied: nil, count: 0), now: at(10, 9), calendar: calendar), .notStarted)
        XCTAssertEqual(RevisionSchedule.state(of: snapshot(studied: at(8, 9), count: 1), now: at(10, 9), calendar: calendar), .learning)
        XCTAssertEqual(RevisionSchedule.state(of: snapshot(studied: at(7, 9), count: 1), now: at(10, 9), calendar: calendar), .revise)
        var confident = snapshot(studied: at(1, 9), count: 1)
        confident.isConfident = true
        XCTAssertEqual(RevisionSchedule.state(of: confident, now: at(10, 9), calendar: calendar), .confident)
        XCTAssertNil(RevisionSchedule.dueDate(for: confident, calendar: calendar), "Confident topics don't come back")
    }

    func testNextTopicsPutDueRevisionFirstThenNewThenLearning() {
        let learning = snapshot(title: "Learning", studied: at(9, 9), count: 1, order: 0)
        let newSecond = snapshot(title: "New B", studied: nil, count: 0, order: 2)
        let newFirst = snapshot(title: "New A", studied: nil, count: 0, order: 1)
        let dueLater = snapshot(title: "Due later", studied: at(7, 9), count: 1, order: 3)
        let dueEarlier = snapshot(title: "Due earlier", studied: at(6, 9), count: 1, order: 4)
        var confident = snapshot(title: "Confident", studied: at(1, 9), count: 1, order: 5)
        confident.isConfident = true

        let picked = RevisionSchedule.nextTopics(
            [learning, newSecond, newFirst, dueLater, dueEarlier, confident],
            count: 10,
            now: at(10, 9),
            calendar: Self.mondayFirst
        )

        XCTAssertEqual(picked.map(\.topicID), [dueEarlier.id, dueLater.id, newFirst.id, newSecond.id, learning.id])
        XCTAssertEqual(picked.map(\.kind), [.revision, .revision, .study, .study, .study])
        XCTAssertEqual(RevisionSchedule.nextTopics([learning], count: 0, now: at(10, 9), calendar: Self.mondayFirst), [])
    }

    // MARK: - Week progress (P4-D)

    func testAMissedSessionLeavesNoBacklog() {
        let target = WeeklyTarget(sessions: 3, minutesPerSession: 60)
        let progress = GoalWeekProgress(
            target: target,
            sessions: [
                record(start: at(7, 9), minutes: 45, done: true),
                record(start: at(8, 9), minutes: 60, done: false),
            ],
            now: at(10, 9)
        )

        XCTAssertEqual(progress.completedSessions, 1)
        XCTAssertEqual(progress.completedMinutes, 45, "Actual minutes, e.g. after Done for now")
        XCTAssertEqual(progress.upcomingSessions, 0)
        XCTAssertEqual(progress.sessionsToPlan, 2, "The target, not the target plus what was missed")
        XCTAssertEqual(progress.lapsedBlockIDs.count, 1)
        XCTAssertTrue(progress.isBehind)
    }

    func testPlannedSessionsCountTowardsTheWeek() {
        let progress = GoalWeekProgress(
            target: WeeklyTarget(sessions: 3, minutesPerSession: 60),
            sessions: [
                record(start: at(10, 8), minutes: 120, done: false),
                record(start: at(11, 9), minutes: 60, done: false),
                record(start: at(7, 9), minutes: 60, done: true),
                record(start: at(9, 9), minutes: 60, done: true),
            ],
            now: at(10, 9)
        )

        XCTAssertEqual(progress.upcomingSessions, 2, "Including the one in progress")
        XCTAssertEqual(progress.sessionsToPlan, 0, "Over target is fine; nothing more to plan")
        XCTAssertFalse(progress.isBehind)
    }

    func testPreferredTimeIsClippedToTheWindow() {
        let window = DateInterval(start: at(10, 7), end: at(10, 21))
        let calendar = Self.mondayFirst
        XCTAssertEqual(
            GoalPreferredTime.morning.interval(within: window, day: at(10, 0), calendar: calendar),
            DateInterval(start: at(10, 7), end: at(10, 12))
        )
        XCTAssertEqual(
            GoalPreferredTime.evening.interval(within: window, day: at(10, 0), calendar: calendar),
            DateInterval(start: at(10, 17), end: at(10, 21))
        )
        XCTAssertNil(GoalPreferredTime.evening.interval(
            within: DateInterval(start: at(10, 7), end: at(10, 16)),
            day: at(10, 0),
            calendar: calendar
        ))
        XCTAssertEqual(GoalPreferredTime.any.interval(within: window, day: at(10, 0), calendar: calendar), window)
    }

    func testPreferredTimeKeepsWallClockHoursOnADaylightSavingDay() {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London")!
        // Clocks go forward at 01:00 on 29 March 2026.
        let day = london.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let window = DateInterval(start: day, duration: 23 * 3600)
        let morning = GoalPreferredTime.morning.interval(within: window, day: day, calendar: london)
        XCTAssertEqual(morning?.end, london.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12)))
    }

    func testNotNowLastsUntilTheEndOfTheDay() {
        let calendar = Self.mondayFirst
        let morning = calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: 8))!
        let night = calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: 23, minute: 59))!
        let tomorrow = calendar.date(from: DateComponents(year: 2026, month: 9, day: 8, hour: 0, minute: 1))!
        let first = UUID(), second = UUID()

        var stored = GoalOfferDismissals.adding(first, to: "", on: morning, calendar: calendar)
        stored = GoalOfferDismissals.adding(second, to: stored, on: night, calendar: calendar)

        XCTAssertEqual(GoalOfferDismissals.dismissed(in: stored, on: night, calendar: calendar), [first, second])
        XCTAssertEqual(GoalOfferDismissals.dismissed(in: stored, on: tomorrow, calendar: calendar), [])
        XCTAssertEqual(GoalOfferDismissals.adding(first, to: stored, on: tomorrow, calendar: calendar).hasPrefix("2026-09-08|"), true, "Yesterday's entries are dropped")
        XCTAssertEqual(GoalOfferDismissals.dismissed(in: "garbage", on: night, calendar: calendar), [])
    }

    func testFitnessGoalsAreExercise() {
        XCTAssertEqual(GoalKind.fitness.activityKind, .exercise)
        XCTAssertEqual(GoalKind.interviewPrep.activityKind, .personal)
        XCTAssertEqual(GoalKind.fitness.defaultSessionKind, .workout)
        XCTAssertTrue(GoalKind.interviewPrep.usesTopics)
        XCTAssertFalse(GoalKind.fitness.usesTopics)
    }

    // MARK: - Helpers

    static let mondayFirst: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "UTC")!
        value.firstWeekday = 2
        return value
    }()

    static let sundayFirst: Calendar = {
        var value = mondayFirst
        value.firstWeekday = 1
        return value
    }()

    /// September 2026; the 7th is a Monday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Self.mondayFirst.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private func snapshot(title: String = "Topic", studied: Date?, count: Int, order: Int = 0) -> GoalTopicSnapshot {
        GoalTopicSnapshot(id: UUID(), title: title, sortOrder: order, lastStudiedAt: studied, studyCount: count, isConfident: false)
    }

    private func record(start: Date, minutes: Int, done: Bool) -> GoalSessionRecord {
        GoalSessionRecord(blockID: UUID(), startAt: start, endAt: start.addingTimeInterval(TimeInterval(minutes * 60)), isCompleted: done)
    }
}
