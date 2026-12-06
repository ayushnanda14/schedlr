import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Brief scenarios 1–6 and 14 as deterministic tests (PLAN-005 step 4). Each runs on an in-memory
/// store with a fixed clock on Thursday 10 September 2026 (UTC) and the default sleep schedule
/// (bedtime 22:30, wake 07:00, 45 min wind-down) unless the test changes it.
///
/// Status, Extend and Done for now arrive in M2. Until then an overrun or "still working" is the
/// occupancy those actions will produce: a day exception from now until the expected end.
@MainActor
final class ReplanningScenarioTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: - 1. Finishing early

    func testScenario1FinishingEarlyChangesNothing() throws {
        let store = store(at: 9, 0)
        let deepWork = try task("Deep work", 9, 0, minutes: 120, in: store)
        try task("Laundry", 11, 0, minutes: 30, in: store)

        let later = self.store(at: 10, 0)
        try later.updateTimeBlock(deepWork, startAt: at(9, 0), endAt: at(10, 0), reason: "Finished early", provenance: nil)

        XCTAssertNil(coordinator(later).makeProposal(now: at(10, 0)), "Free time stays free; nothing is pulled earlier")
    }

    // MARK: - 2. Taking longer than planned

    func testScenario2OverrunMovesTheNextItem() throws {
        let store = store(at: 10, 0)
        let laundry = try task("Laundry", 10, 0, minutes: 30, in: store)
        try overrun("Interview prep", until: at(10, 40), at: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(10, 0)))

        XCTAssertEqual(proposal.changes.map(\.id), [laundry.id])
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(10, 55), "After the overrun plus the 15 min gap")
    }

    func testScenario2SmallOverrunIsIgnored() throws {
        let store = store(at: 10, 0)
        try task("Laundry", 10, 15, minutes: 30, in: store)
        try overrun("Interview prep", until: at(10, 10), at: store)

        XCTAssertNil(coordinator(store).makeProposal(now: at(10, 0)), "A 10 min shift is under the 15 min threshold")
    }

    // MARK: - 3. A meeting extends

    func testScenario3MeetingExtendsThenStaysStable() throws {
        let start = store(at: 9, 0)
        let review = try commitment("Design review", 14, 0, minutes: 60, in: start)
        let gym = try task("Gym", 15, 15, minutes: 60, in: start)
        XCTAssertNil(coordinator(start).makeProposal(now: at(9, 0)))

        // At 15:00 the meeting runs to 15:45.
        let at1500 = store(at: 15, 0)
        try at1500.updateTimeBlock(review, startAt: at(14, 0), endAt: at(15, 45), reason: "Meeting extended", provenance: nil)
        let proposal = try XCTUnwrap(coordinator(at1500).makeProposal(now: at(15, 0)))
        XCTAssertEqual(proposal.changes.first?.id, gym.id)
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(16, 0))
        let applied = try coordinator(at1500).apply(proposal)

        // Undoing puts Gym back on the meeting. The meeting hasn't changed since the move,
        // so it isn't proposed again.
        let at1505 = store(at: 15, 5)
        _ = try coordinator(at1505).undo(applied)
        XCTAssertNil(coordinator(at1505).makeProposal(now: at(15, 5)), "Same trigger, already moved once today")

        // The meeting extends again: a new trigger, so Gym can move again.
        let at1530 = store(at: 15, 30)
        try at1530.updateTimeBlock(review, startAt: at(14, 0), endAt: at(16, 15), reason: "Meeting extended", provenance: nil)
        let again = try XCTUnwrap(coordinator(at1530).makeProposal(now: at(15, 30)))
        XCTAssertEqual(again.changes.first?.id, gym.id)
        XCTAssertEqual(again.changes.first?.afterStartAt, at(16, 30))
    }

    // MARK: - 4. Still working

    func testScenario4StillWorkingDefersTheWorkoutToTomorrowMorning() throws {
        // The brief's example: gym planned at 19:00, work runs late.
        let store = store(at: 18, 0)
        try commitment("Work", 9, 0, minutes: 540, in: store)
        let gym = try task("Gym", 19, 0, minutes: 60, in: store)
        try overrun("Work ran late", until: at(20, 30), at: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(18, 0)))

        let change = try XCTUnwrap(proposal.changes.first { $0.id == gym.id })
        XCTAssertEqual(change.kind, .deferred, "20:45 to the 21:45 wind-down is too short for an hour")
        XCTAssertEqual(change.afterStartAt, at(7, 0, day: 11))
        XCTAssertTrue(proposal.reason.contains("tomorrow"))
    }

    func testScenario4WorkingPastBedtimeProtectsSleepAndMovesTheMorning() throws {
        let store = store(at: 18, 0)
        let sleep = SeedData.ensureSleepSchedule(in: context)
        sleep.minimumSleepMinutes = 480
        try context.save()
        let gym = try task("Gym", 19, 0, minutes: 60, in: store)
        try overrun("Still working", until: at(23, 30), at: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(18, 0)))

        // Bedtime moves to the 00:00 cap; 8 h of sleep moves tomorrow's start to 08:00.
        let change = try XCTUnwrap(proposal.changes.first { $0.id == gym.id })
        XCTAssertEqual(change.afterStartAt, at(8, 0, day: 11))
    }

    // MARK: - 5. Competing activities

    func testScenario5HigherPriorityGetsTheRemainingSlot() throws {
        let store = store(at: 9, 0)
        try commitment("Work", 9, 0, minutes: 300, in: store)
        try commitment("Dinner", 16, 45, minutes: 300, in: store)
        let laundry = try task("Laundry", 14, 0, minutes: 45, in: store)
        let taxes = try task("Tax form", 14, 15, minutes: 45, priority: .high, in: store)
        try commitment("Dentist", 14, 0, minutes: 60, in: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(9, 0)))

        let byID = Dictionary(uniqueKeysWithValues: proposal.changes.map { ($0.id, $0) })
        XCTAssertEqual(byID[taxes.id]?.kind, .moved)
        XCTAssertEqual(byID[taxes.id]?.afterStartAt, at(15, 15))
        XCTAssertEqual(byID[laundry.id]?.kind, .deferred)
        XCTAssertEqual(byID[laundry.id]?.afterStartAt, at(7, 0, day: 11))
    }

    // MARK: - 6. A deadline gets hard to meet

    func testScenario6DeadlineKeepsTheMoveBeforeIt() throws {
        let store = store(at: 9, 0)
        let report = try task("Report", 15, 0, minutes: 60, deadline: at(18, 0), in: store)
        try overrun("Client call", from: at(14, 30), until: at(17, 30), at: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(9, 0)))

        // After the call (17:45) would end at 18:45, past the deadline, so it goes before the call.
        let change = try XCTUnwrap(proposal.changes.first { $0.id == report.id })
        XCTAssertEqual(change.afterStartAt, at(13, 15))
        XCTAssertLessThanOrEqual(try XCTUnwrap(change.afterEndAt), at(18, 0))
    }

    func testScenario6NoRoomBeforeTheDeadlineIsReported() throws {
        let store = store(at: 9, 0)
        try commitment("Workshop", 9, 0, minutes: 330, in: store)
        let report = try task("Report", 15, 0, minutes: 60, deadline: at(18, 0), in: store)
        try overrun("Client call", from: at(14, 30), until: at(17, 30), at: store)

        let proposal = try XCTUnwrap(coordinator(store).makeProposal(now: at(9, 0)))

        XCTAssertEqual(proposal.changes, [])
        XCTAssertEqual(proposal.unfit.map(\.id), [report.id], "Tomorrow has room, but it's after the deadline")
        XCTAssertEqual(proposal.reason, "Report no longer fits before its deadline.")
    }

    // MARK: - 14. The sleep schedule changes

    func testScenario14EarlierBedtimeMovesAnEveningItemOutOfWindDown() throws {
        let store = store(at: 9, 0)
        let read = try task("Read", 20, 30, minutes: 45, in: store)
        let sleep = SeedData.ensureSleepSchedule(in: context)
        sleep.updatedAt = at(8, 0)
        try context.save()
        XCTAssertNil(coordinator(store).makeProposal(now: at(9, 0)), "Wind-down starts at 21:45")

        // Bedtime 21:30: wind-down from 20:45 now covers Read.
        let at1000 = self.store(at: 10, 0)
        sleep.bedtimeHour = 21
        sleep.bedtimeMinute = 30
        sleep.updatedAt = at(10, 0)
        try context.save()
        let proposal = try XCTUnwrap(coordinator(at1000).makeProposal(now: at(10, 0)))
        XCTAssertEqual(proposal.changes.first?.id, read.id)
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(19, 45))
        XCTAssertEqual(proposal.reason, "This overlaps Sleep. I can move Read earlier today.")
        _ = try coordinator(at1000).apply(proposal)
        XCTAssertNil(coordinator(at1000).makeProposal(now: at(10, 0)))

        // Bedtime 21:00 a little later: a new trigger, so Read moves again.
        let at1100 = self.store(at: 11, 0)
        sleep.bedtimeHour = 21
        sleep.bedtimeMinute = 0
        sleep.updatedAt = at(11, 0)
        try context.save()
        let again = try XCTUnwrap(coordinator(at1100).makeProposal(now: at(11, 0)))
        XCTAssertEqual(again.changes.first?.afterStartAt, at(19, 15), "Latest slot before the 20:15 wind-down")
    }

    func testScenario14LaterBedtimeProposesNothing() throws {
        let store = store(at: 9, 0)
        try task("Read", 20, 30, minutes: 45, in: store)
        let sleep = SeedData.ensureSleepSchedule(in: context)
        sleep.bedtimeHour = 23
        sleep.bedtimeMinute = 30
        try context.save()

        XCTAssertNil(coordinator(store).makeProposal(now: at(9, 0)), "More evening room never moves anything")
    }

    // MARK: - Helpers

    private func store(at hour: Int, _ minute: Int) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(hour, minute), calendar: Self.calendar))
    }

    private func coordinator(_ store: LocalSwiftDataStore) -> ProposalCoordinator {
        ProposalCoordinator(repository: store, clock: store.clock)
    }

    @discardableResult
    private func task(
        _ title: String,
        _ hour: Int,
        _ minute: Int,
        minutes: Int,
        priority: PlanTaskPriority = .normal,
        deadline: Date? = nil,
        in store: LocalSwiftDataStore
    ) throws -> TimeBlock {
        let task = try store.createPlanTask(PlanTaskDraft(
            title: title,
            estimatedDurationMinutes: minutes,
            deadline: deadline,
            priority: priority
        ))
        return try store.createTimeBlock(TimeBlockDraft(
            startAt: at(hour, minute),
            endAt: at(hour, minute).addingTimeInterval(TimeInterval(minutes * 60)),
            kind: .task,
            planTaskID: task.id
        ))
    }

    @discardableResult
    private func commitment(_ title: String, _ hour: Int, _ minute: Int, minutes: Int, in store: LocalSwiftDataStore) throws -> TimeBlock {
        let activity = try store.createActivity(ActivityDraft(title: title))
        return try store.createTimeBlock(TimeBlockDraft(
            startAt: at(hour, minute),
            endAt: at(hour, minute).addingTimeInterval(TimeInterval(minutes * 60)),
            kind: .commitment,
            activityID: activity.id,
            isLocked: true
        ))
    }

    /// Time that is now taken until `end`, as M2's status and Extend will record it.
    private func overrun(_ title: String, from start: Date? = nil, until end: Date, at store: LocalSwiftDataStore) throws {
        try store.createException(DayExceptionDraft(
            title: title,
            kind: .workRanLate,
            startAt: start ?? store.clock.now,
            endAt: end,
            temporaryMode: nil
        ))
    }

    private func at(_ hour: Int, _ minute: Int, day: Int = 10) -> Date {
        Self.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
}
