import Foundation
import XCTest
@testable import Anchor

/// The suggested day (PLAN-019 task 7). Monday 7 September 2026, UTC; the default sleep plan's
/// window 07:00–21:45; the default usual day (work 10:00–19:00, lunch 13:30, dinner 20:30).
final class DayProposerTests: XCTestCase {
    private let calendar = GoalDomainTests.mondayFirst
    private var proposer: DayProposer { DayProposer(calendar: calendar) }

    func testDefaultWorkDaySplitsWorkAroundLunch() throws {
        let proposal = try XCTUnwrap(proposer.propose(inputs()))

        XCTAssertEqual(summary(proposal), ["Work 10:00–13:30", "Lunch 13:30–14:00", "Work 14:00–19:00", "Dinner 20:30–21:15"])
        XCTAssertEqual(proposal.didntFit, [])
        XCTAssertEqual(proposal.windDown, at(21, 45))
    }

    func testDayOffHasMealsOnly() throws {
        let proposal = try XCTUnwrap(proposer.propose(inputs(usual: UsualDay(weekday: 2, isWorkDay: false))))

        XCTAssertEqual(summary(proposal), ["Lunch 13:30–14:00", "Dinner 20:30–21:15"])
    }

    func testLunchOutsideWorkLeavesWorkWhole() throws {
        let proposal = try XCTUnwrap(proposer.propose(inputs(usual: UsualDay(weekday: 2, isWorkDay: true, lunchMinute: 9 * 60))))

        XCTAssertEqual(summary(proposal), ["Lunch 09:00–09:30", "Work 10:00–19:00", "Dinner 20:30–21:15"])
    }

    func testExistingBlockSplitsWorkAndBumpsAMeal() throws {
        let taken = [DateInterval(start: at(11), end: at(12)), DateInterval(start: at(20), end: at(21))]

        let proposal = try XCTUnwrap(proposer.propose(inputs(occupied: taken)))

        XCTAssertEqual(summary(proposal), ["Work 10:00–11:00", "Work 12:00–13:30", "Lunch 13:30–14:00", "Work 14:00–19:00"])
        XCTAssertEqual(proposal.didntFit, ["Dinner"])
    }

    func testWorkoutAtItsReminderTimeOtherwiseAfterWork() throws {
        let early = try XCTUnwrap(proposer.propose(inputs(workout: ProposedWorkout(title: "Home workout", startMinute: 7 * 60))))
        XCTAssertEqual(summary(early).first, "Home workout 07:00–07:45")

        let duringWork = try XCTUnwrap(proposer.propose(inputs(workout: ProposedWorkout(title: "Home workout", startMinute: 11 * 60))))
        XCTAssertTrue(summary(duringWork).contains("Home workout 19:00–19:45"), "\(summary(duringWork))")
        XCTAssertTrue(summary(duringWork).contains("Work 10:00–13:30"), "Work is never moved for the workout")
    }

    func testRestDayOrWorkoutSwitchedOffHasNoWorkout() throws {
        let rest = try XCTUnwrap(proposer.propose(inputs(workout: nil)))
        XCTAssertFalse(rest.rows.contains { $0.role == .workout })

        let off = UsualDay(weekday: 2, isWorkDay: true, includesWorkout: false)
        let switchedOff = try XCTUnwrap(proposer.propose(inputs(usual: off, workout: ProposedWorkout(title: "Gym: Upper A", startMinute: 7 * 60))))
        XCTAssertFalse(switchedOff.rows.contains { $0.role == .workout })
    }

    func testGoalSessionsGoInFreeTimeAndWhatDoesntFitIsNamed() throws {
        let dsa = goal("DSA", minutes: 60, preferred: .evening)
        let big = goal("Long read", minutes: 200, preferred: .evening)

        let proposal = try XCTUnwrap(proposer.propose(inputs(goals: [dsa, big])))

        XCTAssertTrue(summary(proposal).contains("DSA 19:00–20:00"), "\(summary(proposal))")
        XCTAssertEqual(proposal.didntFit, ["Long read"])
        guard case .goal(let session)? = proposal.rows.first(where: { $0.title == "DSA" })?.role else {
            return XCTFail("DSA is a goal session")
        }
        XCTAssertEqual(session.goalID, dsa.goalID)
        XCTAssertEqual(session.kind, .study)
    }

    func testGoalSessionsSwitchedOffAreLeftOut() throws {
        let usual = UsualDay(weekday: 2, isWorkDay: true, includesGoalSessions: false, includesWindDown: false)

        let proposal = try XCTUnwrap(proposer.propose(inputs(usual: usual, goals: [goal("DSA", minutes: 60, preferred: .evening)])))

        XCTAssertFalse(proposal.rows.contains { $0.title == "DSA" })
        XCTAssertNil(proposal.windDown)
    }

    func testAwayOrNoUsualDayProposesNothing() {
        XCTAssertNil(proposer.propose(inputs(mode: .away)))
        XCTAssertNil(proposer.propose(inputs(usual: nil)))
    }

    func testOpenedMidMorningStartsFromNow() throws {
        let proposal = try XCTUnwrap(proposer.propose(inputs(now: at(11, 2))))

        XCTAssertEqual(summary(proposal), ["Work 11:05–13:30", "Lunch 13:30–14:00", "Work 14:00–19:00", "Dinner 20:30–21:15"])

        let afternoon = try XCTUnwrap(proposer.propose(inputs(now: at(13, 40))))
        XCTAssertEqual(summary(afternoon), ["Work 14:00–19:00", "Dinner 20:30–21:15"], "Lunch is past, not 'didn't fit'")
        XCTAssertEqual(afternoon.didntFit, [])
    }

    func testSleepIsNeverOverlapped() throws {
        let late = UsualDay(weekday: 2, isWorkDay: true, workStartMinute: 6 * 60, workEndMinute: 23 * 60, dinnerMinute: 21 * 60 + 30)

        let proposal = try XCTUnwrap(proposer.propose(inputs(usual: late, workout: ProposedWorkout(title: "Home workout", startMinute: 22 * 60))))

        XCTAssertTrue(proposal.rows.allSatisfy { $0.startAt >= at(7) && $0.endAt <= at(21, 45) }, "\(summary(proposal))")
        XCTAssertEqual(proposal.didntFit, ["Dinner", "the end of Work", "Home workout"])
        XCTAssertEqual(summary(proposal).last, "Work 14:00–21:45")
    }

    func testOverlapIsReported() {
        let work = ProposedDayRow(id: "work.0", title: "Work", startAt: at(10), endAt: at(13), role: .work)
        let lunch = ProposedDayRow(id: "lunch", title: "Lunch", startAt: at(12, 30), endAt: at(13), role: .meal)

        XCTAssertEqual(DayProposer.overlap(in: [lunch, work], occupied: []), "Lunch overlaps Work.")
        XCTAssertEqual(DayProposer.overlap(in: [work], occupied: [DateInterval(start: at(9), end: at(10, 30))]), "Work overlaps something already planned.")
        XCTAssertNil(DayProposer.overlap(in: [work], occupied: [DateInterval(start: at(9), end: at(10))]))
    }

    func testRefusalOfPastOrSleepRows() {
        let window = DateInterval(start: at(7), end: at(21, 45))
        let work = ProposedDayRow(id: "work.0", title: "Work", startAt: at(10), endAt: at(13), role: .work)
        let dinner = ProposedDayRow(id: "dinner", title: "Dinner", startAt: at(21, 30), endAt: at(22, 15), role: .meal)

        XCTAssertNil(DayProposer.refusal(of: [work], now: at(10, 4), window: window, occupied: []), "Within 5 minutes")
        XCTAssertEqual(DayProposer.refusal(of: [work], now: at(10, 6), window: window, occupied: []), "Work starts before now.")
        XCTAssertEqual(DayProposer.refusal(of: [dinner], now: at(9), window: window, occupied: []), "Dinner runs into your sleep.")
    }

    func testNothingFitsStillNamesIt() throws {
        let proposal = try XCTUnwrap(proposer.propose(inputs(usual: UsualDay(weekday: 2, isWorkDay: false), occupied: [DateInterval(start: at(7), end: at(21, 45))])))

        XCTAssertTrue(proposal.rows.isEmpty)
        XCTAssertEqual(proposal.didntFit, ["Lunch", "Dinner"])
    }

    // MARK: - Helpers

    private func inputs(
        now: Date? = nil,
        mode: AppMode = .normal,
        usual: UsualDay? = UsualDay(weekday: 2, isWorkDay: true),
        occupied: [DateInterval] = [],
        workout: ProposedWorkout? = nil,
        goals: [GoalPlanningRequest] = []
    ) -> DayProposalInputs {
        DayProposalInputs(
            now: now ?? at(6),
            mode: mode,
            usualDay: usual,
            window: DateInterval(start: at(7), end: at(21, 45)),
            occupied: occupied,
            workout: workout,
            goals: goals
        )
    }

    private func goal(_ title: String, minutes: Int, preferred: GoalPreferredTime) -> GoalPlanningRequest {
        GoalPlanningRequest(
            goalID: UUID(), title: title, kind: .learning, sessionMinutes: minutes, sessionsToPlan: 1,
            preferredTime: preferred, fixedWeekdays: [], daysWithSession: [], topics: []
        )
    }

    private func summary(_ proposal: DayProposal) -> [String] {
        let format = { (date: Date) -> String in
            let parts = self.calendar.dateComponents([.hour, .minute], from: date)
            return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
        return proposal.rows.map { "\($0.title) \(format($0.startAt))–\(format($0.endAt))" }
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: hour, minute: minute))!
    }
}
