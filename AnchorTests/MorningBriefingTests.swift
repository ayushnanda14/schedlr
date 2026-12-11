import XCTest
@testable import Anchor

/// The morning briefing composer (PLAN-007 P5-A). Thursday 10 September 2026, UTC, read at 07:00.
final class MorningBriefingTests: XCTestCase {
    private let composer = MorningBriefingComposer(calendar: briefingCalendar)
    private let wake = briefingDate(10, 7, 0)

    // MARK: - Scenario 13: a morning with many events

    func testABusyMorningKeepsSixItemsInTheFixedOrder() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.lastNight = lateNight()
        inputs.blocks = [
            block("Design review", 14, role: .commitment),
            block("Standup", 9, role: .commitment),
            block("1:1", 16, role: .commitment),
            block("Interview preparation", 18, role: .goalSession, detail: "Study · Graphs"),
            block("Interview preparation", 20, role: .goalSession, detail: "Mock interview"),
            block("Gym", 12, role: .exercise),
        ]
        inputs.deadlines = [
            BriefingDeadline(id: UUID(), title: "Tax form", deadline: briefingDate(11, 12, 0)),
            BriefingDeadline(id: UUID(), title: "Report", deadline: briefingDate(10, 17, 0)),
            BriefingDeadline(id: UUID(), title: "Next week", deadline: briefingDate(15, 12, 0)),
        ]
        inputs.dueHouseTasks = ["Laundry", "Dishes", "Plants"]
        inputs.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)

        let briefing = composer.compose(inputs)

        XCTAssertEqual(briefing.items.map(\.kind), [.night, .firstCommitment, .deadline, .deadline, .goalSession, .goalSession])
        XCTAssertEqual(briefing.items[1].title, "Standup")
        XCTAssertTrue(briefing.items[1].detail.contains("3 fixed commitments today"), briefing.items[1].detail)
        XCTAssertEqual(briefing.items[2].title, "Report", "Deadlines are in time order")
        XCTAssertEqual(briefing.items[3].title, "Tax form")
        XCTAssertEqual(briefing.items[4].detail.hasPrefix("Study · Graphs"), true)
        XCTAssertEqual(briefing.moreCount, 2, "House tasks and the gym day are left for Today")
        XCTAssertEqual(briefing.moreLine, "+2 more in Today")
        XCTAssertNil(briefing.emptyMessage)
        XCTAssertTrue(briefing.summary.hasSuffix("+5 more"), briefing.summary)
        XCTAssertEqual(briefing.summary.components(separatedBy: " · ").count, 4)
    }

    func testFewerItemsAreNotCapped() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.dueHouseTasks = ["Laundry", "Dishes", "Plants"]
        inputs.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)
        let briefing = composer.compose(inputs)
        XCTAssertEqual(briefing.items.map(\.kind), [.houseTasks, .gym])
        XCTAssertEqual(briefing.items[0].title, "3 house tasks due")
        XCTAssertEqual(briefing.items[0].detail, "Laundry and Dishes, plus 1 more.")
        XCTAssertEqual(briefing.items[1].title, "Gym day: Upper A")
        XCTAssertEqual(briefing.items[1].detail, "No time planned yet.")
        XCTAssertEqual(briefing.moreCount, 0)
        XCTAssertNil(briefing.moreLine)
        XCTAssertEqual(briefing.summary, "3 house tasks · Gym: Upper A")
    }

    /// PLAN-016: at home the briefing line says "Home workout", not "Gym day".
    func testTheWorkoutLineSaysHomeWorkoutAtHome() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false, place: .home)
        let item = composer.compose(inputs).items.first { $0.kind == .gym }
        XCTAssertEqual(item?.title, "Home workout", "No split at home since PLAN-019 task 6")
        XCTAssertEqual(item?.reason, "Today is a workout day.")
        XCTAssertEqual(composer.compose(inputs).summary, "Home workout")
    }

    // MARK: - Empty day

    func testAnEmptyDayIsCalm() {
        let briefing = composer.compose(BriefingInputs(day: wake, now: wake))
        XCTAssertTrue(briefing.items.isEmpty)
        XCTAssertEqual(briefing.emptyMessage, "A clear day.")
        XCTAssertEqual(briefing.summary, "A clear day.")
    }

    func testAnEmptyDayNamesYourGoals() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.goalTitles = ["Interview preparation", "Fitness"]
        XCTAssertEqual(composer.compose(inputs).summary, "Nothing fixed today. Your goals: Interview preparation, Fitness.")
    }

    // MARK: - Night

    func testAnUnchangedNightIsLeftOut() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.lastNight = SleepPlan.default.night(of: briefingDate(9, 12, 0), calendar: briefingCalendar)
        XCTAssertTrue(composer.compose(inputs).items.isEmpty)
    }

    func testLateWorkThatMovedWakeIsTheFirstItem() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.lastNight = lateNight()
        let item = composer.compose(inputs).items.first
        XCTAssertEqual(item?.kind, .night)
        XCTAssertEqual(item?.title.hasPrefix("Wake moved to"), true)
    }

    func testABedtimeThatMovedWithoutMovingWakeIsMentioned() {
        var inputs = BriefingInputs(day: wake, now: wake)
        // Work until 22:30 moves bedtime to 23:15; seven hours still fit before 07:00.
        inputs.lastNight = SleepPlan.default.night(of: briefingDate(9, 12, 0), workEndsAt: briefingDate(9, 22, 30), calendar: briefingCalendar)
        let item = composer.compose(inputs).items.first
        XCTAssertEqual(item?.kind, .night)
        XCTAssertEqual(item?.title.hasPrefix("Bedtime moved to"), true)
        XCTAssertEqual(item?.short, "Late night")
    }

    // MARK: - Commitments

    func testDoneAndPastCommitmentsAreSkipped() {
        var inputs = BriefingInputs(day: wake, now: briefingDate(10, 10, 0))
        inputs.blocks = [
            block("Early call", 8, role: .commitment),
            block("Done already", 11, role: .commitment, done: true),
            block("Lunch talk", 12, role: .commitment),
        ]
        let item = composer.compose(inputs).items.first
        XCTAssertEqual(item?.title, "Lunch talk")
        XCTAssertEqual(item?.detail.contains("in 2 h"), true, item?.detail ?? "")
    }

    func testACommitmentUnderwayIsNow() {
        var inputs = BriefingInputs(day: wake, now: briefingDate(10, 9, 15))
        inputs.blocks = [block("Standup", 9, role: .commitment)]
        XCTAssertEqual(composer.compose(inputs).items.first?.detail.hasPrefix("Now, until"), true)
    }

    func testAnotherDaysBlocksAreIgnored() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.blocks = [block("Tomorrow's call", 9, day: 11, role: .commitment)]
        XCTAssertTrue(composer.compose(inputs).items.isEmpty)
    }

    // MARK: - Deadlines and house tasks

    func testOnlyDeadlinesTodayOrTomorrowCount() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.deadlines = [
            BriefingDeadline(id: UUID(), title: "Yesterday", deadline: briefingDate(9, 17, 0)),
            BriefingDeadline(id: UUID(), title: "Tomorrow", deadline: briefingDate(11, 9, 0)),
            BriefingDeadline(id: UUID(), title: "Saturday", deadline: briefingDate(12, 9, 0)),
        ]
        let items = composer.compose(inputs).items
        XCTAssertEqual(items.map(\.title), ["Tomorrow"])
        XCTAssertEqual(items.first?.detail.hasPrefix("Due tomorrow"), true)
    }

    func testOneHouseTaskIsNamed() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.dueHouseTasks = ["Laundry"]
        let item = composer.compose(inputs).items.first
        XCTAssertEqual(item?.title, "Laundry is due")
        XCTAssertEqual(item?.short, "Laundry due")
    }

    // MARK: - Gym and Away mode

    func testTheGymItemFollowsTheExerciseBlock() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)
        inputs.blocks = [block("Gym", 18, role: .exercise)]
        let item = composer.compose(inputs).items.first
        XCTAssertEqual(item?.kind, .gym)
        XCTAssertEqual(item?.detail.hasPrefix("At "), true)
    }

    func testARestDayOrASettledGymDayGivesNoGymItem() {
        var rest = BriefingInputs(day: wake, now: wake)
        rest.gymDay = GymReminderDay(weekday: 5, title: "Rest", isRest: true)
        XCTAssertTrue(composer.compose(rest).items.isEmpty)

        var settled = BriefingInputs(day: wake, now: wake)
        settled.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)
        settled.gymSettled = true
        XCTAssertTrue(composer.compose(settled).items.isEmpty)
    }

    func testAwayModeLeavesOutTheGym() {
        var inputs = BriefingInputs(day: wake, now: wake)
        inputs.mode = .away
        inputs.gymDay = GymReminderDay(weekday: 5, title: "Upper A", isRest: false)
        inputs.blocks = [block("Flight", 10, role: .commitment)]
        XCTAssertEqual(composer.compose(inputs).items.map(\.kind), [.firstCommitment])
    }

    // MARK: - Today's Morning section (P5-D)

    func testTheMorningSectionShowsFromWakeUntilNoonUnlessDone() {
        let rule = MorningSectionRule(calendar: briefingCalendar)
        let wake = briefingDate(10, 7, 30)
        XCTAssertFalse(rule.isVisible(now: briefingDate(10, 7, 0), wake: wake, enabled: true, doneDay: ""))
        XCTAssertTrue(rule.isVisible(now: briefingDate(10, 7, 30), wake: wake, enabled: true, doneDay: ""))
        XCTAssertTrue(rule.isVisible(now: briefingDate(10, 11, 59), wake: wake, enabled: true, doneDay: ""))
        XCTAssertFalse(rule.isVisible(now: briefingDate(10, 12, 0), wake: wake, enabled: true, doneDay: ""))
        XCTAssertFalse(rule.isVisible(now: briefingDate(10, 9, 0), wake: wake, enabled: true, doneDay: "2026-09-10"))
        XCTAssertTrue(rule.isVisible(now: briefingDate(10, 9, 0), wake: wake, enabled: true, doneDay: "2026-09-09"), "Done yesterday doesn't count")
        XCTAssertFalse(rule.isVisible(now: briefingDate(10, 9, 0), wake: wake, enabled: false, doneDay: ""))
    }

    // MARK: - Helpers

    private func lateNight() -> SleepWindow {
        // Work until 00:30 moves bedtime to 00:30 (the 90-minute cap); seven hours of sleep move wake to 07:30.
        SleepPlan.default.night(of: briefingDate(9, 12, 0), workEndsAt: briefingDate(10, 0, 30), calendar: briefingCalendar)
    }

    private func block(_ title: String, _ hour: Int, day: Int = 10, role: BriefingBlock.Role, detail: String? = nil, done: Bool = false) -> BriefingBlock {
        BriefingBlock(
            id: UUID(),
            title: title,
            startAt: briefingDate(day, hour, 0),
            endAt: briefingDate(day, hour + 1, 0),
            role: role,
            detail: detail,
            isDone: done
        )
    }
}

let briefingCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.locale = Locale(identifier: "en_GB")
    return calendar
}()

/// A time in September 2026, UTC.
func briefingDate(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
    briefingCalendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
}
