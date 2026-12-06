import XCTest
@testable import Anchor

final class PlannerEngineTests: XCTestCase {
    private let now = date(year: 2026, month: 9, day: 10, hour: 9, minute: 0)
    private var engine: PlannerEngine { PlannerEngine(calendar: calendar) }

    func testMovesFlexibleTaskAfterLockedCommitment() {
        let dentist = block(
            title: "Dentist",
            startHour: 14,
            endHour: 15,
            locked: true,
            kind: .commitment
        )
        let laundry = block(
            title: "Laundry",
            startHour: 14,
            startMinute: 30,
            endHour: 15,
            locked: false,
            kind: .task
        )

        let proposal = engine.propose(now: now, blocks: [dentist, laundry])
        XCTAssertEqual(proposal?.changes.count, 1)
        XCTAssertEqual(proposal?.changes.first?.kind, .moved)
        XCTAssertEqual(proposal?.changes.first?.title, "Laundry")
        XCTAssertEqual(hour(proposal?.changes.first?.afterStartAt), 15)
        XCTAssertEqual(proposal?.reason.contains("Dentist"), true)
    }

    func testNeverMovesLockedCommitment() {
        let dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let gym = block(title: "Gym", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let proposal = engine.propose(now: now, blocks: [dentist, gym])
        XCTAssertNil(proposal)
    }

    func testDefersWhenNoRoomRemainsToday() {
        let travel = block(title: "Flight", startHour: 8, endHour: 23, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 10, endHour: 11, locked: false, kind: .task)
        let proposal = engine.propose(now: now, blocks: [travel, laundry])
        XCTAssertEqual(proposal?.changes.first?.kind, .deferred)
        XCTAssertEqual(calendar.component(.day, from: proposal?.changes.first?.afterStartAt ?? now), 11)
    }

    func testReturnsNilWhenNothingOverlaps() {
        let dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 16, endHour: 16, endMinute: 30, locked: false, kind: .task)
        XCTAssertNil(engine.propose(now: now, blocks: [dentist, laundry]))
    }

    func testThirtyMinuteTaskDoesNotFitFortyMinuteGap() {
        let dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let meeting = block(title: "Standup", startHour: 15, startMinute: 40, endHour: 16, endMinute: 40, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 14, startMinute: 30, endHour: 15, locked: false, kind: .task)
        let proposal = engine.propose(now: now, blocks: [dentist, meeting, laundry])
        XCTAssertEqual(proposal?.changes.first?.title, "Laundry")
        let start = proposal?.changes.first?.afterStartAt
        XCTAssertEqual(start, date(year: 2026, month: 9, day: 10, hour: 16, minute: 40))
    }

    func testOnlyChangesTheOverlappingFlexibleItem() {
        let dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 14, endHour: 14, endMinute: 30, locked: false, kind: .task)
        let reading = block(title: "Read", startHour: 19, endHour: 20, locked: false, kind: .task)
        let proposal = engine.propose(now: now, blocks: [dentist, laundry, reading])
        XCTAssertEqual(proposal?.changes.map(\.title), ["Laundry"])
    }

    // MARK: - Sleep window and deferral (PLAN-005 step 3)

    func testItemInTonightsSleepMovesToTheLatestSlotBeforeWindDown() {
        let reading = block(title: "Read", startHour: 22, endHour: 23, locked: false, kind: .task)
        let proposal = engine.propose(now: now, blocks: [reading])

        let change = proposal?.changes.first
        XCTAssertEqual(change?.kind, .moved)
        XCTAssertEqual(proposal?.triggerTitle, "Sleep")
        XCTAssertEqual(proposal?.reason, "This overlaps Sleep. I can move Read earlier today.")
        // 60 min plus the 15 min gap must end by wind-down (21:45).
        XCTAssertEqual(change?.afterStartAt, date(year: 2026, month: 9, day: 10, hour: 20, minute: 30))
        XCTAssertEqual(change?.afterEndAt, date(year: 2026, month: 9, day: 10, hour: 21, minute: 30))
    }

    func testNothingIsProposedInsideTheSleepWindow() throws {
        let busy = block(title: "Busy", startHour: 9, endHour: 21, endMinute: 30, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 12, endHour: 13, locked: false, kind: .task)
        let proposal = engine.propose(now: now, blocks: [busy, laundry])
        let protected = SleepPlan.default.night(of: now, calendar: calendar).protected

        for change in proposal?.changes ?? [] {
            let start = try XCTUnwrap(change.afterStartAt)
            let end = try XCTUnwrap(change.afterEndAt)
            XCTAssertTrue(end <= protected.start || start >= protected.end, "\(change.title) lands in tonight's sleep")
        }
        XCTAssertEqual(proposal?.changes.first?.kind, .deferred)
    }

    func testDeferralUsesTomorrowsFirstFreeSlotAfterWake() {
        let flight = block(title: "Flight", startHour: 8, endHour: 21, endMinute: 30, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 10, endHour: 11, locked: false, kind: .task)
        let standup = PlanningBlock(
            id: UUID(), title: "Standup",
            startAt: date(year: 2026, month: 9, day: 11, hour: 7, minute: 0),
            endAt: date(year: 2026, month: 9, day: 11, hour: 9, minute: 0),
            isLocked: true, kind: .commitment, priority: .normal
        )

        let proposal = engine.propose(now: now, blocks: [flight, laundry], tomorrow: [standup])

        let change = proposal?.changes.first
        XCTAssertEqual(change?.kind, .deferred)
        XCTAssertEqual(change?.afterStartAt, date(year: 2026, month: 9, day: 11, hour: 9, minute: 0),
                       "Tomorrow at wake (07:00) is taken, so the first free slot after it")
    }

    func testLateEveningCommitmentMovesTomorrowsStart() {
        var plan = SleepPlan.default
        plan.minimumSleepMinutes = 480
        let engine = PlannerEngine(calendar: calendar, policy: PlanningPolicy(sleep: plan))
        let work = block(title: "Release", startHour: 9, endHour: 23, endMinute: 30, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 20, endHour: 21, locked: false, kind: .task)

        let proposal = engine.propose(now: now, blocks: [work, laundry])

        // Bedtime moves to the cap (00:00); 8 h minimum sleep moves wake to 08:00.
        XCTAssertEqual(proposal?.changes.first?.kind, .deferred)
        XCTAssertEqual(proposal?.changes.first?.afterStartAt, date(year: 2026, month: 9, day: 11, hour: 8, minute: 0))
    }

    func testEarlyMorningCommitmentDoesNotMoveBedtime() {
        let flight = PlanningBlock(
            id: UUID(), title: "Early flight",
            startAt: date(year: 2026, month: 9, day: 11, hour: 5, minute: 0),
            endAt: date(year: 2026, month: 9, day: 11, hour: 6, minute: 0),
            isLocked: true, kind: .commitment, priority: .normal
        )
        XCTAssertNil(engine.busyUntil(tonight: now, immovable: [flight]))
    }

    func testItemWithNoRoomTodayOrTomorrowIsListedAsUnfit() {
        let today = block(title: "Conference", startHour: 7, endHour: 21, endMinute: 45, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 10, endHour: 11, locked: false, kind: .task)
        let tomorrow = PlanningBlock(
            id: UUID(), title: "Conference day 2",
            startAt: date(year: 2026, month: 9, day: 11, hour: 7, minute: 0),
            endAt: date(year: 2026, month: 9, day: 11, hour: 21, minute: 45),
            isLocked: true, kind: .commitment, priority: .normal
        )

        let proposal = engine.propose(now: now, blocks: [today, laundry], tomorrow: [tomorrow])

        XCTAssertEqual(proposal?.changes, [])
        XCTAssertEqual(proposal?.unfit.map(\.title), ["Laundry"])
        XCTAssertEqual(proposal?.unfit.first?.kind, .unfit)
        XCTAssertNil(proposal?.unfit.first?.afterStartAt)
        XCTAssertEqual(proposal?.reason, "Laundry doesn't fit today or tomorrow.")
    }

    func testDeferredItemsDoNotStackOnTheSameSlot() {
        let flight = block(title: "Flight", startHour: 8, endHour: 21, endMinute: 30, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 10, endHour: 11, locked: false, kind: .task)
        let reading = block(title: "Read", startHour: 12, endHour: 13, locked: false, kind: .task)

        let proposal = engine.propose(now: now, blocks: [flight, laundry, reading])

        let starts = proposal?.changes.compactMap(\.afterStartAt) ?? []
        XCTAssertEqual(starts, [
            date(year: 2026, month: 9, day: 11, hour: 7, minute: 0),
            date(year: 2026, month: 9, day: 11, hour: 8, minute: 0)
        ])
    }

    func testLaterBedtimeKeepsAnEveningItemInPlace() {
        var plan = SleepPlan.default
        plan.bedtimeHour = 23
        plan.bedtimeMinute = 45
        let engine = PlannerEngine(calendar: calendar, policy: PlanningPolicy(sleep: plan))
        let reading = block(title: "Read", startHour: 22, endHour: 23, locked: false, kind: .task)
        XCTAssertNil(engine.propose(now: now, blocks: [reading]), "Wind-down starts at 23:00")
    }

    func testReasonCombinesMovesAndUnfit() {
        let moved = PlanChange(id: UUID(), title: "Laundry", kind: .moved, beforeStartAt: now, beforeEndAt: now, afterStartAt: now, afterEndAt: now)
        let unfit = PlanChange(id: UUID(), title: "A", kind: .unfit, beforeStartAt: now, beforeEndAt: now)
        let other = PlanChange(id: UUID(), title: "B", kind: .unfit, beforeStartAt: now, beforeEndAt: now)
        XCTAssertEqual(
            ExplanationFormatter.reason(triggerTitle: "Dentist", changes: [moved], unfit: [unfit, other]),
            "This overlaps Dentist. I can move Laundry later today. 2 items don't fit today or tomorrow."
        )
    }

    // MARK: - Stability (PLAN-005 step 4, P3-E)

    func testShiftUnderTheThresholdIsNotProposed() {
        let dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 14, startMinute: 50, endHour: 15, endMinute: 20, locked: false, kind: .task)
        XCTAssertNil(engine.propose(now: now, blocks: [dentist, laundry]), "Moving 10 min is churn")

        let strict = PlannerEngine(calendar: calendar, policy: PlanningPolicy(minimumShiftMinutes: 5))
        XCTAssertEqual(strict.propose(now: now, blocks: [dentist, laundry])?.changes.first?.afterStartAt,
                       date(year: 2026, month: 9, day: 10, hour: 15, minute: 0))
    }

    func testItemMovedTodayWaitsForANewTrigger() {
        var dentist = block(title: "Dentist", startHour: 14, endHour: 15, locked: true, kind: .commitment)
        let laundry = block(title: "Laundry", startHour: 14, startMinute: 30, endHour: 15, locked: false, kind: .task)
        let movedAt = date(year: 2026, month: 9, day: 10, hour: 10, minute: 0)
        let history = PlanningHistory(movedAt: [laundry.id: movedAt])

        dentist.changedAt = date(year: 2026, month: 9, day: 10, hour: 8, minute: 0)
        XCTAssertNil(engine.propose(now: now, blocks: [dentist, laundry], history: history))

        dentist.changedAt = date(year: 2026, month: 9, day: 10, hour: 11, minute: 0)
        XCTAssertEqual(engine.propose(now: now, blocks: [dentist, laundry], history: history)?.changes.first?.id, laundry.id)
    }

    private func block(
        title: String,
        startHour: Int,
        startMinute: Int = 0,
        endHour: Int,
        endMinute: Int = 0,
        locked: Bool,
        kind: TimeBlockKind
    ) -> PlanningBlock {
        PlanningBlock(
            id: UUID(),
            title: title,
            startAt: date(year: 2026, month: 9, day: 10, hour: startHour, minute: startMinute),
            endAt: date(year: 2026, month: 9, day: 10, hour: endHour, minute: endMinute),
            isLocked: locked,
            kind: kind,
            priority: .normal
        )
    }

    private func hour(_ date: Date?) -> Int? {
        guard let date else { return nil }
        return calendar.component(.hour, from: date)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
}

private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar.date(from: DateComponents(
        calendar: calendar,
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute
    ))!
}
