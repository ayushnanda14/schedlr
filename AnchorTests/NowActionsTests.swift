import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Extend, Pause / Resume, Done for now and Schedule the rest, with undo (PLAN-005 step 6).
@MainActor
final class NowActionsTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: - Extend

    func testExtendMovesTheEndAndTheNextItemIsProposedLater() throws {
        let setup = store(at: 9, 0)
        let deepWork = try task("Deep work", 10, 0, minutes: 60, in: setup)
        let reading = try task("Read", 11, 0, minutes: 30, in: setup)

        let now = store(at: 10, 30)
        _ = try NowActions(store: now).extend(item(deepWork, "Deep work"), byMinutes: 30)

        XCTAssertEqual(now.timeBlock(id: deepWork.id)?.endAt, at(11, 30))
        let proposal = try XCTUnwrap(ProposalCoordinator(repository: now, clock: now.clock).makeProposal(now: at(10, 30)))
        XCTAssertEqual(proposal.changes.map(\.id), [reading.id], "The extended item stays; the next one moves")
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(11, 45))
    }

    func testUndoExtendRestoresTheEnd() throws {
        let setup = store(at: 9, 0)
        let deepWork = try task("Deep work", 10, 0, minutes: 60, in: setup)
        try task("Read", 11, 0, minutes: 30, in: setup)
        let now = store(at: 10, 30)
        let actions = NowActions(store: now)
        let change = try actions.extend(item(deepWork, "Deep work"), byMinutes: 15)

        actions.undo(change)

        XCTAssertEqual(now.timeBlock(id: deepWork.id)?.endAt, at(11, 0))
    }

    func testUndoingExtendMakesTheItemMovableAgain() throws {
        let setup = store(at: 9, 0)
        let deepWork = try task("Deep work", 10, 0, minutes: 60, in: setup)
        let actions = NowActions(store: store(at: 10, 30))
        let change = try actions.extend(item(deepWork, "Deep work"), byMinutes: 15)
        let later = store(at: 10, 31)
        NowActions(store: later).undo(change)
        try commitment("Call", 10, 45, minutes: 45, in: setup)

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: later, clock: later.clock).makeProposal(now: at(10, 31)))
        XCTAssertTrue(proposal.changes.map(\.id).contains(deepWork.id), "After Undo the item is no longer taken time")
    }

    func testExtendingAnItemNotYetStartedDoesNotLockIt() throws {
        let setup = store(at: 9, 0)
        let later = try task("Later", 14, 0, minutes: 60, in: setup)
        let commitment = try self.commitment("Call", 15, 0, minutes: 60, in: setup)
        _ = commitment
        _ = try NowActions(store: setup).extend(item(later, "Later"), byMinutes: 30)

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: setup, clock: setup.clock).makeProposal(now: at(9, 0)))
        XCTAssertEqual(proposal.changes.first?.id, later.id, "Only an item in progress becomes taken time")
    }

    // MARK: - Pause and resume

    func testPauseAndResumeReportPausedMinutes() throws {
        let setup = store(at: 9, 0)
        let deepWork = try task("Deep work", 10, 0, minutes: 60, in: setup)
        let paused = NowActions(store: store(at: 10, 10)).pause(item(deepWork, "Deep work"))

        let resumedStore = store(at: 10, 30)
        let actions = NowActions(store: resumedStore)
        XCTAssertEqual(actions.openBreak?.timeBlockID, deepWork.id)
        let resumed = try XCTUnwrap(actions.resume())
        XCTAssertEqual(resumed.pausedMinutes, 20)
        XCTAssertNil(actions.openBreak)

        actions.undo(resumed.change)
        XCTAssertNotNil(actions.openBreak, "Undoing Resume reopens the break")
        actions.undo(paused)
        XCTAssertNil(actions.openBreak, "Undoing Pause removes it")
    }

    func testResumeReportsWhichItemWasPaused() throws {
        let setup = store(at: 9, 0)
        let focus = try task("Focus", 10, 30, minutes: 30, in: setup)
        _ = NowActions(store: store(at: 10, 50)).pause(item(focus, "Focus"))

        let resumed = try XCTUnwrap(NowActions(store: store(at: 11, 20)).resume())

        XCTAssertEqual(resumed.pausedBlockID, focus.id, "The offer goes to Focus, not to what is current at 11:20")
    }

    func testDoneForNowWhilePausedEndsTheBreakAndUndoReopensIt() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 9, 0, minutes: 120, in: setup)
        _ = NowActions(store: store(at: 9, 30)).pause(item(prep, "Interview prep"))
        let actions = NowActions(store: store(at: 9, 45))

        let result = try actions.doneForNow(item(prep, "Interview prep"))

        XCTAssertNil(actions.openBreak)
        actions.undo(result.change)
        XCTAssertEqual(actions.openBreak?.timeBlockID, prep.id)
    }

    func testResumeWithoutABreakDoesNothing() {
        store(at: 9, 0).startStatus(.working, expectedMinutes: 60)
        XCTAssertNil(NowActions(store: store(at: 9, 30)).resume())
    }

    // MARK: - Done for now and the rest

    func testDoneForNowEndsTheItemAndReportsWhatIsLeft() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 9, 0, minutes: 120, in: setup)
        let now = store(at: 9, 45)
        let actions = NowActions(store: now)

        let result = try actions.doneForNow(item(prep, "Interview prep"))

        XCTAssertEqual(result.remainingMinutes, 75)
        XCTAssertEqual(now.timeBlock(id: prep.id)?.endAt, at(9, 45), "45 of 120 minutes done")
        XCTAssertTrue(now.completedTimeBlockIDs(on: at(9, 45)).contains(prep.id))

        actions.undo(result.change)
        XCTAssertEqual(now.timeBlock(id: prep.id)?.endAt, at(11, 0))
        XCTAssertFalse(now.completedTimeBlockIDs(on: at(9, 45)).contains(prep.id))
    }

    func testDoneForNowNeedsAnItemInProgress() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 9, 0, minutes: 60, in: setup)
        XCTAssertThrowsError(try NowActions(store: setup).doneForNow(item(prep, "Interview prep")))
    }

    func testTheRestGoesToTheFirstFreeSlotToday() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 9, 0, minutes: 120, in: setup)
        try commitment("Work", 10, 0, minutes: 480, in: setup)
        let now = store(at: 9, 45)
        let actions = NowActions(store: now)
        let done = try actions.doneForNow(item(prep, "Interview prep"))

        let rest = try XCTUnwrap(try actions.scheduleRest(of: item(prep, "Interview prep"), minutes: done.remainingMinutes))

        XCTAssertEqual(rest.startAt, at(18, 15), "After work and its 15 min gap")
        let created = try XCTUnwrap(rest.change.createdBlockID.flatMap { now.timeBlock(id: $0) })
        XCTAssertEqual(created.planTaskID, now.timeBlock(id: prep.id)?.planTaskID)
        XCTAssertEqual(created.endAt, at(19, 30))

        actions.undo(rest.change)
        XCTAssertNil(now.timeBlock(id: created.id))
    }

    func testTheRestStartsLaterNotStraightAway() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 14, 0, minutes: 90, in: setup)
        let now = store(at: 14, 30)
        let actions = NowActions(store: now)
        let done = try actions.doneForNow(item(prep, "Interview prep"))

        let rest = try XCTUnwrap(try actions.scheduleRest(of: item(prep, "Interview prep"), minutes: done.remainingMinutes))

        XCTAssertEqual(rest.startAt, at(15, 0), "A free afternoon still leaves the remainder gap")
    }

    func testTheRestGoesToTomorrowWhenTooLittleIsLeftToday() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 20, 30, minutes: 60, in: setup)
        let now = store(at: 21, 0)
        let actions = NowActions(store: now)
        let done = try actions.doneForNow(item(prep, "Interview prep"))

        let rest = try XCTUnwrap(try actions.scheduleRest(of: item(prep, "Interview prep"), minutes: done.remainingMinutes))

        XCTAssertEqual(rest.startAt, at(7, 0, day: 11), "Wind-down at 21:45 leaves no room after the gap; never back at 21:00")
    }

    func testTheRestGoesToTomorrowWhenTodayIsFull() throws {
        let setup = store(at: 8, 0)
        let prep = try task("Interview prep", 9, 0, minutes: 120, in: setup)
        try commitment("Workshop", 10, 0, minutes: 690, in: setup)
        let now = store(at: 9, 45)
        let actions = NowActions(store: now)
        let done = try actions.doneForNow(item(prep, "Interview prep"))

        let rest = try XCTUnwrap(try actions.scheduleRest(of: item(prep, "Interview prep"), minutes: done.remainingMinutes))

        XCTAssertEqual(rest.startAt, at(7, 0, day: 11))
    }

    // MARK: - Helpers

    private func store(at hour: Int, _ minute: Int) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(hour, minute), calendar: Self.calendar))
    }

    private func item(_ block: TimeBlock, _ title: String) -> TodayTimelineItem {
        TodayTimelineItem(
            id: block.id, title: title, detail: "", startAt: block.startAt, endAt: block.endAt,
            kind: .taskBlock, isLocked: false, timeBlockID: block.id, planTaskID: block.planTaskID
        )
    }

    @discardableResult
    private func task(_ title: String, _ hour: Int, _ minute: Int, minutes: Int, in store: LocalSwiftDataStore) throws -> TimeBlock {
        let task = try store.createPlanTask(PlanTaskDraft(title: title, estimatedDurationMinutes: minutes))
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

    private func at(_ hour: Int, _ minute: Int, day: Int = 10) -> Date {
        Self.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
}
