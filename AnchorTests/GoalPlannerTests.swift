import Foundation
import XCTest
@testable import Anchor

/// Spreading goal sessions over the week (PLAN-006 step 3). Week of Monday 7 September 2026,
/// UTC, weeks starting Monday; each day's window is the default sleep plan's 07:00–21:45.
final class GoalPlannerTests: XCTestCase {
    private let planner = GoalPlanner(calendar: GoalDomainTests.mondayFirst)

    func testSessionsAreSpreadAcrossTheWeek() {
        let plan = planner.plan(goals: [goal(sessions: 3)], days: week(from: at(7, 6)))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 7), at(10, 7), at(13, 7)], "Mon, then Sun, then Thu between them")
        XCTAssertEqual(plan.unfit, [:])
    }

    func testOneSessionPerDayWhileDaysAreLeft() {
        let plan = planner.plan(goals: [goal(sessions: 7)], days: week(from: at(7, 6)))

        let days = Set(plan.sessions.map { GoalDomainTests.mondayFirst.startOfDay(for: $0.startAt) })
        XCTAssertEqual(plan.sessions.count, 7)
        XCTAssertEqual(days.count, 7)
    }

    func testDoublesUpOnlyWhenTheTargetNeedsMoreThanTheDaysLeft() {
        let plan = planner.plan(goals: [goal(sessions: 3, minutes: 60)], days: week(from: at(12, 6)))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(12, 7), at(12, 8, 15), at(13, 7)])
    }

    func testPrefersTheChosenTimeOfDayThenFallsBack() {
        var days = week(from: at(7, 6))
        days[1].occupied = [DateInterval(start: at(8, 18), end: at(8, 21, 45))]

        let plan = planner.plan(goals: [goal(sessions: 2, preferred: .evening)], days: Array(days.prefix(2)))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 17), at(8, 7)], "Tuesday evening is taken, so earlier that day")
    }

    func testAFullDayIsSkippedAndAnotherDayDoublesUp() {
        var days = Array(week(from: at(7, 6)).prefix(2))
        days[0].occupied = [days[0].window]

        let plan = planner.plan(goals: [goal(sessions: 2)], days: days)

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(8, 7), at(8, 8, 15)])
        XCTAssertEqual(plan.unfit, [:])
    }

    func testKeepsTheGapAroundTakenTime() {
        var days = week(from: at(7, 6))
        days[0].occupied = [DateInterval(start: at(7, 7), end: at(7, 8)), DateInterval(start: at(7, 9, 30), end: at(7, 10))]

        XCTAssertEqual(
            planner.plan(goals: [goal(sessions: 1)], days: days).sessions.first?.startAt,
            at(7, 8, 15),
            "08:15–09:15 leaves exactly the 15-minute gap on both sides"
        )

        days[0].occupied[1] = DateInterval(start: at(7, 9, 20), end: at(7, 10))
        XCTAssertEqual(
            planner.plan(goals: [goal(sessions: 1)], days: days).sessions.first?.startAt,
            at(7, 10, 15),
            "Only 50 minutes between the gaps, so after the second block"
        )
    }

    func testNeverPlansIntoWindDown() {
        let plan = planner.plan(goals: [goal(sessions: 1)], days: week(from: at(7, 21)))

        XCTAssertEqual(plan.sessions.first?.startAt, at(8, 7), "21:00–21:45 is too short for 60 min, so Tuesday")
    }

    func testStartsAreRoundedUpToFiveMinutes() {
        let plan = planner.plan(goals: [goal(sessions: 1)], days: week(from: at(7, 9, 7)))

        XCTAssertEqual(plan.sessions.first?.startAt, at(7, 9, 10))
    }

    func testFixedWeekdaysLimitTheDays() {
        // Monday, Wednesday, Friday: weekdays 2, 4, 6.
        let plan = planner.plan(goals: [goal(sessions: 3, fixed: [2, 4, 6])], days: week(from: at(7, 6)))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 7), at(9, 7), at(11, 7)])
    }

    func testDaysThatAlreadyHaveASessionAreSkippedAndSpreadFrom() {
        let plan = planner.plan(
            goals: [goal(sessions: 1, daysWithSession: [at(8, 0)])],
            days: week(from: at(8, 6))
        )

        XCTAssertEqual(plan.sessions.first?.startAt, at(13, 7), "Farthest from Tuesday's session")
    }

    func testAFullWeekIsReportedNotOverfilled() {
        var days = week(from: at(7, 6))
        for index in days.indices {
            days[index].occupied = [days[index].window]
        }

        let plan = planner.plan(goals: [goal(sessions: 2)], days: days)

        XCTAssertTrue(plan.sessions.isEmpty)
        XCTAssertEqual(plan.unfit[goalID], 2)
    }

    func testTwoGoalsDontOverlapAndKeepTheGap() {
        let other = UUID()
        var second = goal(sessions: 3)
        second.goalID = other
        second.title = "Reading"

        let plan = planner.plan(goals: [goal(sessions: 3), second], days: week(from: at(7, 6)))

        XCTAssertEqual(plan.sessions.count, 6)
        let sorted = plan.sessions.sorted { $0.startAt < $1.startAt }
        for (lhs, rhs) in zip(sorted, sorted.dropFirst()) where GoalDomainTests.mondayFirst.isDate(lhs.startAt, inSameDayAs: rhs.startAt) {
            XCTAssertGreaterThanOrEqual(rhs.startAt.timeIntervalSince(lhs.endAt), 15 * 60)
        }
    }

    func testTopicsAreAssignedInOrder() {
        let first = GoalTopicAssignment(topicID: UUID(), kind: .revision)
        let second = GoalTopicAssignment(topicID: UUID(), kind: .study)
        var request = goal(sessions: 3)
        request.kind = .interviewPrep
        request.topics = [first, second]

        let plan = planner.plan(goals: [request], days: week(from: at(7, 6)))

        XCTAssertEqual(plan.sessions.map(\.topicID), [first.topicID, second.topicID, nil])
        XCTAssertEqual(plan.sessions.map(\.kind), [.revision, .study, .study])
    }

    func testNothingToPlanGivesAnEmptyPlan() {
        XCTAssertTrue(planner.plan(goals: [goal(sessions: 0)], days: week(from: at(7, 6))).isEmpty)
    }

    // MARK: - Helpers

    private let goalID = UUID()

    private func goal(
        sessions: Int,
        minutes: Int = 60,
        preferred: GoalPreferredTime = .any,
        fixed: Set<Int> = [],
        daysWithSession: Set<Date> = []
    ) -> GoalPlanningRequest {
        GoalPlanningRequest(
            goalID: goalID,
            title: "Interview prep",
            kind: .learning,
            sessionMinutes: minutes,
            sessionsToPlan: sessions,
            preferredTime: preferred,
            fixedWeekdays: fixed,
            daysWithSession: daysWithSession,
            topics: []
        )
    }

    /// The rest of the week from `now`, each day wake to wind-down (today from now).
    private func week(from now: Date) -> [GoalPlanningDay] {
        let calendar = GoalDomainTests.mondayFirst
        return GoalWeek.remainingDays(from: now, calendar: calendar).map { day in
            let window = SleepPlan.default.plannableDay(on: day, calendar: calendar)
            let start = max(window.start, now)
            return GoalPlanningDay(day: day, window: DateInterval(start: start, end: max(start, window.end)), occupied: [])
        }
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        GoalDomainTests.mondayFirst.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }
}
