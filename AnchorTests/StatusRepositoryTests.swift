import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Status start, end, extend, check-in and undo, and statuses as planning occupancy
/// (PLAN-005 step 5).
@MainActor
final class StatusRepositoryTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    func testStartingAStatusRecordsStartAndEstimate() throws {
        let store = store(at: 9, 0)
        store.startStatus(.working, expectedMinutes: 90)

        let current = try XCTUnwrap(store.currentStatus())
        XCTAssertEqual(current.kind, .working)
        XCTAssertEqual(current.startedAt, at(9, 0))
        XCTAssertEqual(current.expectedEndAt, at(10, 30))
        XCTAssertNil(current.endedAt)
    }

    func testNotSureIsAnHourAndIsCheckedInOnAfterIt() {
        store(at: 9, 0).startStatus(.studying, expectedMinutes: nil)

        XCTAssertEqual(store(at: 9, 0).currentStatus()?.expectedEndAt, at(10, 0))
        XCTAssertFalse(store(at: 9, 59).currentStatusNeedsCheckIn())
        XCTAssertTrue(store(at: 10, 0).currentStatusNeedsCheckIn())
    }

    func testBreakHasNoEstimateAndIsNotBusyTime() throws {
        let store = store(at: 9, 0)
        store.startStatus(.onBreak, expectedMinutes: 30)
        let current = try XCTUnwrap(store.currentStatus())
        XCTAssertNil(current.expectedEndAt)
        XCTAssertNil(current.busyInterval(now: at(9, 30)))
        XCTAssertFalse(store.currentStatusNeedsCheckIn())
    }

    func testCustomStatusKeepsItsTitle() {
        let store = store(at: 9, 0)
        store.startStatus(.custom, customTitle: "  Vet visit ", expectedMinutes: 60)
        XCTAssertEqual(store.currentStatus()?.title, "Vet visit")
    }

    func testNewStatusEndsThePreviousAndUndoRestoresIt() throws {
        store(at: 9, 0).startStatus(.working, expectedMinutes: 120)
        let meeting = store(at: 10, 0).startStatus(.meeting, expectedMinutes: 30)

        let all = try context.fetch(FetchDescriptor<StatusEvent>())
        XCTAssertEqual(all.first { $0.kind == .working }?.endedAt, at(10, 0))
        XCTAssertEqual(store(at: 10, 0).currentStatus()?.kind, .meeting)

        store(at: 10, 1).undoStatusChange(meeting)
        let current = try XCTUnwrap(store(at: 10, 1).currentStatus())
        XCTAssertEqual(current.kind, .working, "Undo reopens what the new status ended")
        XCTAssertNil(current.endedAt)
    }

    func testEndAndUndoReopen() {
        store(at: 9, 0).startStatus(.working, expectedMinutes: 60)
        let ended = store(at: 9, 40).endCurrentStatus()
        XCTAssertNil(store(at: 9, 40).currentStatus())

        store(at: 9, 41).undoStatusChange(ended)
        XCTAssertEqual(store(at: 9, 41).currentStatus()?.kind, .working)
    }

    func testStillGoingExtendsFromNowOnceTheEstimateHasPassed() {
        store(at: 9, 0).startStatus(.working, expectedMinutes: 60)
        let late = store(at: 10, 20)
        let extended = late.extendCurrentStatus(byMinutes: 30)
        XCTAssertEqual(late.currentStatus()?.expectedEndAt, at(10, 50))
        XCTAssertFalse(late.currentStatusNeedsCheckIn())

        late.undoStatusChange(extended)
        XCTAssertEqual(late.currentStatus()?.expectedEndAt, at(10, 0))
    }

    func testExercisingAgainstAGymBlockCompletesItAndUndoReverts() throws {
        let store = store(at: 18, 0)
        let gym = try store.createActivity(ActivityDraft(title: "Gym", kind: .exercise))
        let block = try store.createTimeBlock(TimeBlockDraft(
            startAt: at(18, 0), endAt: at(19, 0), kind: .commitment, activityID: gym.id, isLocked: true
        ))
        let item = TodayTimelineItem(
            id: block.id, title: "Gym", detail: "", startAt: block.startAt, endAt: block.endAt,
            kind: .fixedCommitment, isLocked: true, timeBlockID: block.id, activityID: gym.id
        )

        let change = store.startStatus(.exercising, expectedMinutes: 60, item: item)

        XCTAssertNotNil(change.completionEventID)
        XCTAssertTrue(store.completedTimeBlockIDs(on: at(18, 0)).contains(block.id))
        store.undoStatusChange(change)
        XCTAssertFalse(store.completedTimeBlockIDs(on: at(18, 0)).contains(block.id))
        XCTAssertNil(store.currentStatus())
    }

    func testExercisingAgainstAnotherBlockCompletesNothing() throws {
        let store = store(at: 18, 0)
        let work = try store.createActivity(ActivityDraft(title: "Write", kind: .work))
        let block = try store.createTimeBlock(TimeBlockDraft(
            startAt: at(18, 0), endAt: at(19, 0), kind: .commitment, activityID: work.id, isLocked: true
        ))
        let item = TodayTimelineItem(
            id: block.id, title: "Write", detail: "", kind: .fixedCommitment, isLocked: true,
            timeBlockID: block.id, activityID: work.id
        )
        XCTAssertNil(store.startStatus(.exercising, expectedMinutes: 60, item: item).completionEventID)
    }

    // MARK: - Occupancy

    func testWorkingStatusIsBusyTimeForTheNextItem() throws {
        let store = store(at: 10, 0)
        let laundry = try task("Laundry", 10, 30, minutes: 30, in: store)
        store.startStatus(.working, expectedMinutes: 60)

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: store, clock: store.clock).makeProposal(now: at(10, 0)))
        XCTAssertEqual(proposal.changes.first?.id, laundry.id)
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(11, 15))
        XCTAssertEqual(proposal.triggerTitle, "Working")
    }

    func testWorkingOnTheItemInNowKeepsItAndMovesWhatComesNext() throws {
        let setup = store(at: 9, 0)
        let focus = try task("Focus block", 10, 0, minutes: 90, in: setup)
        let read = try task("Read", 11, 30, minutes: 30, in: setup)
        let now = store(at: 10, 30)
        now.startStatus(.working, expectedMinutes: 60, item: current(focus, "Focus block"))

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: now, clock: now.clock).makeProposal(now: at(10, 30)))
        XCTAssertFalse(proposal.changes.map(\.id).contains(focus.id), "Working on Focus block doesn't move it")
        XCTAssertEqual(proposal.changes.first?.id, read.id)
    }

    func testAMeetingDuringTheItemInNowCanMoveIt() throws {
        let setup = store(at: 9, 0)
        let focus = try task("Focus block", 10, 0, minutes: 90, in: setup)
        let now = store(at: 10, 30)
        now.startStatus(.meeting, expectedMinutes: 60, item: current(focus, "Focus block"))

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: now, clock: now.clock).makeProposal(now: at(10, 30)))
        XCTAssertTrue(proposal.changes.map(\.id).contains(focus.id), "A meeting replaces Focus block, so it may move")
    }

    private func current(_ block: TimeBlock, _ title: String) -> TodayTimelineItem {
        TodayTimelineItem(
            id: block.id, title: title, detail: "", startAt: block.startAt, endAt: block.endAt,
            kind: .taskBlock, isLocked: false, timeBlockID: block.id, planTaskID: block.planTaskID
        )
    }

    func testRunningLateMovesTheNextFlexibleItem() throws {
        let store = store(at: 10, 0)
        let call = try task("Call mum", 10, 0, minutes: 30, in: store)
        store.startStatus(.runningLate, expectedMinutes: 30)

        let proposal = try XCTUnwrap(ProposalCoordinator(repository: store, clock: store.clock).makeProposal(now: at(10, 0)))
        XCTAssertEqual(proposal.changes.first?.id, call.id)
        XCTAssertEqual(proposal.changes.first?.afterStartAt, at(10, 45))
    }

    func testOpenStatusPastItsEstimateStaysBusyUntilNow() throws {
        store(at: 9, 0).startStatus(.working, expectedMinutes: 60)
        let status = try XCTUnwrap(store(at: 10, 30).currentStatus())
        XCTAssertEqual(status.busyInterval(now: at(10, 30))?.end, at(10, 30))
    }

    func testEndedStatusStopsBeingBusy() throws {
        let store = store(at: 10, 0)
        try task("Laundry", 10, 30, minutes: 30, in: store)
        store.startStatus(.working, expectedMinutes: 120)
        self.store(at: 10, 5).endCurrentStatus()

        XCTAssertNil(ProposalCoordinator(repository: self.store(at: 10, 5), clock: self.store(at: 10, 5).clock).makeProposal(now: at(10, 5)),
                     "Finished at 10:05; with the 15 min gap Laundry at 10:30 is clear")
    }

    func testExtendingAStatusIsANewTriggerAfterAnAcceptedMove() throws {
        let start = store(at: 10, 0)
        let laundry = try task("Laundry", 10, 30, minutes: 30, in: start)
        start.startStatus(.working, expectedMinutes: 60)
        let first = try XCTUnwrap(ProposalCoordinator(repository: start, clock: start.clock).makeProposal(now: at(10, 0)))
        _ = try ProposalCoordinator(repository: start, clock: start.clock).apply(first)

        let later = store(at: 10, 30)
        XCTAssertNil(ProposalCoordinator(repository: later, clock: later.clock).makeProposal(now: at(10, 30)))
        later.extendCurrentStatus(byMinutes: 60)
        let again = try XCTUnwrap(ProposalCoordinator(repository: later, clock: later.clock).makeProposal(now: at(10, 30)))
        XCTAssertEqual(again.changes.first?.id, laundry.id)
        XCTAssertEqual(again.changes.first?.afterStartAt, at(12, 15))
    }

    // MARK: - Helpers

    // MARK: TD-018, a forgotten status ends at wind-down

    func testForgottenStatusEndsAtTheUsualWindDownWithUndo() throws {
        let defaults = try freshDefaults()
        store(at: 17, 0).startStatus(.working, expectedMinutes: 60)
        XCTAssertNil(store(at: 21, 40).endForgottenStatusIfNeeded(defaults: defaults), "Before wind-down it stays open")

        let ended = try XCTUnwrap(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertEqual(ended.endedAt, at(21, 45), "Usual wind-down: 22:30 bedtime minus 45 min")
        XCTAssertNil(store(at: 23, 0).currentStatus())
        let busy = try XCTUnwrap(ended.busyInterval(now: at(23, 0)))
        XCTAssertEqual(busy.end, at(21, 45), "No longer busy until now, so bedtime doesn't move")

        let notice = try XCTUnwrap(store(at: 23, 0).takeAutoEndedStatusNotice(defaults: defaults))
        XCTAssertEqual(notice.id, ended.id)
        XCTAssertNil(store(at: 23, 0).takeAutoEndedStatusNotice(defaults: defaults), "Shown once")

        store(at: 23, 1).keepAutoEndedStatus(id: ended.id, defaults: defaults)
        XCTAssertEqual(store(at: 23, 1).currentStatus()?.id, ended.id)
        XCTAssertNil(store(at: 23, 30).endForgottenStatusIfNeeded(defaults: defaults), "Kept after Undo")
        XCTAssertTrue(store(at: 23, 30).currentStatusNeedsCheckIn(), "The check-in still applies")
    }

    func testAStatusPlannedPastWindDownEndsAtItsEstimate() throws {
        let defaults = try freshDefaults()
        store(at: 21, 0).startStatus(.working, expectedMinutes: 90)
        XCTAssertNil(store(at: 22, 15).endForgottenStatusIfNeeded(defaults: defaults), "Its estimate is still ahead")
        let ended = try XCTUnwrap(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertEqual(ended.endedAt, at(22, 30))
    }

    func testAStatusStartedAfterWindDownIsLeftToTheCheckIn() throws {
        let defaults = try freshDefaults()
        store(at: 22, 0).startStatus(.working, expectedMinutes: 30)
        XCTAssertNil(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertTrue(store(at: 23, 0).currentStatusNeedsCheckIn())
    }

    func testAStatusStartedAfterMidnightBelongsToTheNightBefore() throws {
        let defaults = try freshDefaults()
        let started = at(0, 30)
        let early = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: started, calendar: Self.calendar))
        early.startStatus(.working, expectedMinutes: 30)
        // Started after last night's wind-down: deliberate late work, not ended at tonight's.
        XCTAssertNil(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertNotNil(store(at: 23, 0).currentStatus())
    }

    func testUndoingAManualEndKeepsTheStatusOpen() throws {
        let defaults = try freshDefaults()
        store(at: 17, 0).startStatus(.working, expectedMinutes: 60)
        let change = store(at: 22, 0).endCurrentStatus()
        store(at: 22, 1).undoStatusChange(change, defaults: defaults)
        XCTAssertNil(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertNotNil(store(at: 23, 0).currentStatus())
    }

    func testStatusesWithoutEstimatesAreLeftAlone() throws {
        let defaults = try freshDefaults()
        store(at: 20, 0).startStatus(.onBreak, expectedMinutes: nil)
        XCTAssertNil(store(at: 23, 0).endForgottenStatusIfNeeded(defaults: defaults))
        XCTAssertNotNil(store(at: 23, 0).currentStatus())
    }

    func testForgottenStatusRule() {
        let windDown = at(21, 45)
        XCTAssertNil(ForgottenStatus.endAt(startedAt: at(9, 0), expectedEndAt: at(10, 0), occupiesTime: true,
                                           usualWindDownStart: windDown, now: at(21, 44)))
        XCTAssertEqual(ForgottenStatus.endAt(startedAt: at(9, 0), expectedEndAt: at(10, 0), occupiesTime: true,
                                             usualWindDownStart: windDown, now: at(21, 45)), windDown)
        XCTAssertNil(ForgottenStatus.endAt(startedAt: at(9, 0), expectedEndAt: at(10, 0), occupiesTime: false,
                                           usualWindDownStart: windDown, now: at(23, 0)))
        XCTAssertNil(ForgottenStatus.endAt(startedAt: at(9, 0), expectedEndAt: nil, occupiesTime: true,
                                           usualWindDownStart: windDown, now: at(23, 0)))
        XCTAssertNil(ForgottenStatus.endAt(startedAt: at(22, 0), expectedEndAt: at(22, 30), occupiesTime: true,
                                           usualWindDownStart: windDown, now: at(23, 0)), "Started after wind-down")
    }

    // MARK: Going to bed (PLAN-010)

    func testGoingToBedEndsTheOpenStatusAndUndoRestoresIt() throws {
        store(at: 20, 0).startStatus(.working, expectedMinutes: 60)
        let change = store(at: 22, 40).goToBed()
        let bed = try XCTUnwrap(store(at: 22, 40).currentStatus())
        XCTAssertEqual(bed.kind, .asleep)
        XCTAssertNil(bed.busyInterval(now: at(23, 0)), "In bed isn't busy time, so bedtime doesn't move")
        XCTAssertEqual(store(at: 23, 0).inBedSince(now: at(23, 0)), at(22, 40))
        XCTAssertTrue(store(at: 22, 45).goToBed().isEmpty, "Already in bed")

        store(at: 22, 41).undoStatusChange(change)
        XCTAssertEqual(store(at: 22, 41).currentStatus()?.kind, .working)
        XCTAssertNil(store(at: 22, 41).inBedSince(now: at(22, 41)))
    }

    func testInBedEndsAtTheUsualWakeAndCountsForTheNightBefore() throws {
        store(at: 23, 0).goToBed()
        let nextMorning = at(23, 0).addingTimeInterval(8 * 3600 + 30 * 60)  // 07:30
        let morning = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: nextMorning, calendar: Self.calendar))
        XCTAssertEqual(morning.inBedSince(now: nextMorning.addingTimeInterval(-3600)), at(23, 0), "06:30 is still that night")
        let beforeWake = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: nextMorning.addingTimeInterval(-3600), calendar: Self.calendar))
        beforeWake.endForgottenStatusIfNeeded()
        XCTAssertEqual(beforeWake.currentStatus()?.kind, .asleep, "Still in bed at 06:30")
        morning.endForgottenStatusIfNeeded()
        XCTAssertNil(morning.currentStatus())
        let ended = try XCTUnwrap(morning.bedtimes(since: at(0, 0)).first?.endedAt)
        XCTAssertEqual(ended, nextMorning.addingTimeInterval(-30 * 60), "Usual wake 07:00")
        XCTAssertEqual(morning.bedtimeCueDaysAnswered(since: at(0, 0)), [Self.calendar.startOfDay(for: at(12, 0))])
    }

    func testGoingToBedAfterMidnightCountsForTheNightBefore() {
        let early = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(0, 40), calendar: Self.calendar))
        early.goToBed()
        let previousDay = Self.calendar.date(byAdding: .day, value: -1, to: Self.calendar.startOfDay(for: at(12, 0)))!
        XCTAssertEqual(early.usualNightDay(containing: at(0, 40)), previousDay)
        XCTAssertEqual(early.bedtimeCueDaysAnswered(since: previousDay), [previousDay])
    }

    func testHistoryShowsWhenYouWentToBed() throws {
        store(at: 23, 10).goToBed()
        let entry = try XCTUnwrap(store(at: 23, 10).fetchHistory(filter: .all).first { $0.title == "Went to bed" })
        XCTAssertEqual(entry.date, at(23, 10))
        XCTAssertTrue(entry.detail.hasPrefix("40 min later than usual"), entry.detail)
        XCTAssertEqual(BedtimeLog.comparison(wentToBed: at(22, 33), usualBedtime: at(22, 30)), "On time")
        XCTAssertEqual(BedtimeLog.comparison(wentToBed: at(21, 30), usualBedtime: at(22, 30)), "1 h earlier than usual")
    }

    // MARK: Logging a past bedtime (PLAN-012)

    func testLoggedBedtimesLandOnLastNightEndedAtTheUsualWake() throws {
        let lastNight = Self.calendar.date(byAdding: .day, value: -1, to: Self.calendar.startOfDay(for: at(12, 0)))!
        for bedtime in [at(1, 30), at(23, 10).addingTimeInterval(-86_400)] {
            let fresh = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
            let morning = LocalSwiftDataStore(context: fresh.mainContext, clock: FixedAnchorClock(now: at(8, 0), calendar: Self.calendar))
            XCTAssertFalse(morning.logBedtime(at: bedtime).isEmpty)
            XCTAssertTrue(morning.bedLoggedNights(since: lastNight).contains(lastNight))
            let logged = try XCTUnwrap(morning.bedtimes(since: lastNight).first)
            XCTAssertEqual(logged.startedAt, bedtime)
            XCTAssertEqual(logged.endedAt, at(7, 0))
        }
    }

    func testLoggingABedtimeTwiceOrAfterGoingToBedDoesNothing() {
        let morning = store(at: 8, 0)
        XCTAssertFalse(morning.logBedtime(at: at(1, 30)).isEmpty)
        XCTAssertTrue(morning.logBedtime(at: at(0, 15)).isEmpty)

        store(at: 23, 0).goToBed()
        let later = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(8, 0).addingTimeInterval(86_400), calendar: Self.calendar))
        XCTAssertTrue(later.logBedtime(at: at(23, 30)).isEmpty, "Night already logged via going to bed")
    }

    func testLoggingAFutureBedtimeDoesNothing() {
        XCTAssertTrue(store(at: 8, 0).logBedtime(at: at(23, 0)).isEmpty)
    }

    func testLoggingABedtimeLeavesTheOpenStatusAndUndoRemovesIt() throws {
        store(at: 7, 30).startStatus(.working, expectedMinutes: 60)
        let morning = store(at: 8, 0)
        let change = morning.logBedtime(at: at(1, 30))
        XCTAssertEqual(morning.currentStatus()?.kind, .working)
        morning.undoStatusChange(change)
        XCTAssertTrue(morning.bedtimes(since: at(0, 0).addingTimeInterval(-86_400)).isEmpty)
        XCTAssertEqual(morning.currentStatus()?.kind, .working)
    }

    func testLoggingABedtimeBeforeTheUsualWakeEndsItNow() throws {
        let early = store(at: 6, 50)
        early.logBedtime(at: at(1, 30))
        XCTAssertNil(early.currentStatus())
        XCTAssertEqual(try XCTUnwrap(early.bedtimes(since: at(0, 0).addingTimeInterval(-86_400)).first).endedAt, at(6, 50))
    }

    func testNeedsSleepAnswerFollowsTheSettingTheLogAndUndo() {
        let morning = store(at: 8, 0)
        XCTAssertTrue(morning.needsSleepAnswer(now: at(8, 0)))

        let change = morning.logBedtime(at: at(1, 30))
        XCTAssertFalse(morning.needsSleepAnswer(now: at(8, 0)))
        morning.undoStatusChange(change)
        XCTAssertTrue(morning.needsSleepAnswer(now: at(8, 0)))

        let prefs = NotificationPreferences()
        prefs.sleepQuestionEnabled = false
        context.insert(prefs)
        XCTAssertFalse(morning.needsSleepAnswer(now: at(8, 0)))
    }

    /// The notification side keys a morning's night as the evening before its day.
    private func notificationNight(of morning: Date) -> Date {
        Self.calendar.date(byAdding: .day, value: -1, to: Self.calendar.startOfDay(for: morning))!
    }

    func testNeedsSleepAnswerJustAfterMidnightUsesTheNightThatEndsThatMorning() {
        let night = notificationNight(of: at(0, 30))
        let late = store(at: 0, 30)
        XCTAssertTrue(late.needsSleepAnswer(now: at(0, 30)))
        late.logBedtime(at: at(0, 15))
        XCTAssertFalse(late.needsSleepAnswer(now: at(0, 30)))
        XCTAssertTrue(late.bedLoggedNights(since: night).contains(night), "Same night key the planner uses")
    }

    func testNeedsSleepAnswerOnAMorningWhoseWakeMovedLater() throws {
        let schedule = SleepSchedule()
        schedule.wakeHour = 9
        schedule.wakeMinute = 0
        context.insert(schedule)
        let morning = store(at: 8, 0)
        let night = notificationNight(of: at(8, 0))
        XCTAssertTrue(morning.needsSleepAnswer(now: at(8, 0)))
        XCTAssertFalse(morning.logBedtime(at: at(1, 0)).isEmpty)
        XCTAssertFalse(morning.needsSleepAnswer(now: at(8, 0)))
        XCTAssertTrue(morning.bedLoggedNights(since: night).contains(night))
    }

    func testBedtimeDateForTheNightBeforeAMorning() {
        let morning = at(8, 0)
        XCTAssertEqual(LocalSwiftDataStore.bedtimeDate(hour: 1, minute: 30, morning: morning, calendar: Self.calendar), at(1, 30))
        XCTAssertEqual(LocalSwiftDataStore.bedtimeDate(hour: 23, minute: 10, morning: morning, calendar: Self.calendar),
                       at(23, 10).addingTimeInterval(-86_400))
    }

    /// The window for a typed bedtime: from 6 hours before the usual 22:30 until the usual 07:00 wake.
    func testTypedBedtimeWindowEdges() {
        let morning = at(8, 0)
        let now = at(9, 0)
        let day: TimeInterval = 86_400
        let s = store(at: 9, 0)
        func typed(_ hour: Int, _ minute: Int, midnight: Bool = false) -> Date? {
            s.typedBedtime(hour: hour, minute: minute, morning: morning, now: now, twelveMayBeMidnight: midnight)
        }
        XCTAssertEqual(typed(16, 30), at(16, 30).addingTimeInterval(-day), "Exactly 6 h before usual bedtime")
        XCTAssertNil(typed(16, 29), "One minute outside")
        XCTAssertEqual(typed(7, 0), at(7, 0), "Exactly the usual wake")
        // One minute past the wake can't be a morning bedtime, so unmarked it is the evening before.
        XCTAssertEqual(typed(7, 1), at(19, 1).addingTimeInterval(-day))
        XCTAssertEqual(typed(12, 30, midnight: true), at(0, 30))
        XCTAssertNil(typed(12, 30), "Marked pm: noon is no bedtime")
    }

    // MARK: Going to bed after a night up (PLAN-019 P19-A)

    private var today: Date { Self.calendar.startOfDay(for: at(12, 0)) }
    private var lastNight: Date { Self.calendar.date(byAdding: .day, value: -1, to: today)! }

    /// The nights with a bedtime after going to bed at `hour:minute`, on a fresh store whose usual
    /// wake is `wake`:00, optionally after a 01:00 bedtime already logged for last night.
    private func nights(goingToBedAt hour: Int, _ minute: Int, wake: Int, afterOneAM: Bool) throws -> Set<Date> {
        container = try ModelContainer(for: AnchorSchema.make(), configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        if wake != 7 {
            let schedule = SleepSchedule()
            schedule.wakeHour = wake
            schedule.wakeMinute = 0
            context.insert(schedule)
        }
        if afterOneAM {
            XCTAssertFalse(store(at: 1, 5).logBedtime(at: at(1, 0)).isEmpty)
        }
        XCTAssertFalse(store(at: hour, minute).goToBed().isEmpty)
        return store(at: hour, minute).bedLoggedNights(since: lastNight)
    }

    func testABedtimeAfterTheUsualWakeCountsAsLastNightUntilNoon() throws {
        for wake in [7, 8] {
            for (hour, minute) in [(5, 0), (7, 30), (11, 59)] {
                XCTAssertEqual(try nights(goingToBedAt: hour, minute, wake: wake, afterOneAM: false), [lastNight],
                               "\(hour):\(minute), wake \(wake)")
            }
            XCTAssertEqual(try nights(goingToBedAt: 12, 1, wake: wake, afterOneAM: false), [today], "After noon is tonight, wake \(wake)")
        }
    }

    /// Existing behaviour kept: last night keeps its 01:00 bedtime, and a bedtime after the usual
    /// wake counts toward tonight (ended at tomorrow's wake or after 10 hours, whichever is first).
    func testALateBedtimeCountsAsTonightWhenLastNightAlreadyHasOne() throws {
        for wake in [7, 8] {
            XCTAssertEqual(try nights(goingToBedAt: 5, 0, wake: wake, afterOneAM: true), [lastNight], "Before the wake")
            XCTAssertEqual(try nights(goingToBedAt: 11, 59, wake: wake, afterOneAM: true), [lastNight, today])
            XCTAssertEqual(try nights(goingToBedAt: 12, 1, wake: wake, afterOneAM: true), [lastNight, today])
        }
        XCTAssertEqual(try nights(goingToBedAt: 7, 30, wake: 7, afterOneAM: true), [lastNight, today])
        XCTAssertEqual(try nights(goingToBedAt: 7, 30, wake: 8, afterOneAM: true), [lastNight], "07:30 is before an 08:00 wake")
    }

    func testGoingToBedAfterANightUpIsLastNightsBedtime() {
        let s = store(at: 7, 30)
        XCTAssertTrue(s.isAfterMidnightOfTonight(at: at(7, 30)), "Last night is still the night to go to bed in")
        XCTAssertTrue(s.countsAsLastNight(at(7, 30)))
        XCTAssertFalse(s.isBedtime(at(7, 30)), "A bedtime reminder tapped after the wake only acknowledges")
        XCTAssertFalse(s.countsAsLastNight(at(12, 1)))
        XCTAssertFalse(s.isBedtime(at(12, 1)))
        XCTAssertFalse(s.goToBed().isEmpty)

        let later = store(at: 9, 0)
        XCTAssertEqual(later.inBedSince(now: at(9, 0)), at(7, 30))
        XCTAssertFalse(later.needsSleepAnswer(now: at(9, 0)))
        XCTAssertEqual(later.bedtimeCueDaysAnswered(since: lastNight), [lastNight], "Tonight's cue still comes")
        XCTAssertEqual(later.fetchHistory(filter: .all).first { $0.title == "Went to bed" }?.detail.hasPrefix("9 h later than usual"), true)
    }

    func testNotLastNightOnceItHasABedtime() {
        store(at: 1, 5).logBedtime(at: at(1, 0))
        let s = store(at: 7, 30)
        XCTAssertFalse(s.countsAsLastNight(at(7, 30)))
        XCTAssertFalse(s.isAfterMidnightOfTonight(at: at(7, 30)))
        XCTAssertFalse(s.isBedtime(at(7, 30)))
    }

    func testADaytimeSleepIsNotEndedAtTheWakeButAfterTenHours() throws {
        store(at: 7, 30).goToBed()
        store(at: 8, 0).endForgottenStatusIfNeeded()
        XCTAssertEqual(store(at: 8, 0).currentStatus()?.kind, .asleep, "Not ended at the 07:00 wake")
        store(at: 17, 29).endForgottenStatusIfNeeded()
        XCTAssertEqual(store(at: 17, 29).currentStatus()?.kind, .asleep)
        let late = store(at: 17, 31)
        late.endForgottenStatusIfNeeded()
        XCTAssertNil(late.currentStatus())
        XCTAssertEqual(try XCTUnwrap(late.bedtimes(since: today).first).endedAt, at(17, 30))
    }

    /// With last night already logged, a 07:30 sleep is tonight's, as before this rule: no 10-hour
    /// end and no reminder hold; it ends at tomorrow's wake.
    func testASleepAfterALoggedNightIsNotHeldOrEndedAfterTenHours() throws {
        store(at: 1, 5).logBedtime(at: at(1, 0))
        store(at: 7, 30).goToBed()
        XCTAssertNil(store(at: 9, 0).daytimeSleepEnd())
        let late = store(at: 17, 31)
        late.endForgottenStatusIfNeeded()
        XCTAssertEqual(late.currentStatus()?.kind, .asleep)
        let tomorrow = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(7, 1).addingTimeInterval(86_400), calendar: Self.calendar))
        tomorrow.endForgottenStatusIfNeeded()
        XCTAssertNil(tomorrow.currentStatus())
        XCTAssertEqual(try XCTUnwrap(tomorrow.bedtimes(since: at(7, 0)).first).endedAt, at(7, 0).addingTimeInterval(86_400))
    }

    func testRemindersWaitWhileInBedAfterANightUp() {
        XCTAssertNil(store(at: 7, 30).daytimeSleepEnd())
        store(at: 7, 30).goToBed()
        XCTAssertEqual(store(at: 9, 0).daytimeSleepEnd(), at(17, 30))
        store(at: 11, 0).endCurrentStatus()
        XCTAssertNil(store(at: 11, 0).daytimeSleepEnd(), "Up: reminders are back")
        store(at: 23, 0).goToBed()
        XCTAssertNil(store(at: 23, 30).daytimeSleepEnd(), "A night's sleep doesn't hold them")
    }

    func testThePickedTimeCanBeAfterTheWakeUntilNoonButNotAfterNoon() {
        let s = store(at: 9, 0)
        XCTAssertTrue(s.logBedtime(at: at(9, 30)).isEmpty, "Not yet")
        // A picked 12:01 PM is the day before (`bedtimeDate`): an afternoon nap, not last night.
        XCTAssertTrue(s.logBedtime(at: at(12, 1).addingTimeInterval(-86_400)).isEmpty)
        XCTAssertTrue(s.logBedtime(at: at(16, 29).addingTimeInterval(-86_400)).isEmpty, "Before 6 h ahead of the usual bedtime")
        XCTAssertFalse(s.logBedtime(at: at(7, 30)).isEmpty)
        XCTAssertEqual(s.bedLoggedNights(since: lastNight), [lastNight])
        XCTAssertNil(s.currentStatus(), "Logged as a past bedtime")
    }

    func testAPickedLateBedtimeIsRefusedWhenLastNightHasOne() {
        let s = store(at: 9, 0)
        XCTAssertFalse(s.logBedtime(at: at(1, 0)).isEmpty)
        XCTAssertTrue(s.logBedtime(at: at(7, 30)).isEmpty, "Not tonight's bedtime either")
        XCTAssertEqual(s.bedLoggedNights(since: lastNight), [lastNight])
    }

    private func freshDefaults() throws -> UserDefaults {
        let name = "anchor.td018.tests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func store(at hour: Int, _ minute: Int) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: at(hour, minute), calendar: Self.calendar))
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

    private func at(_ hour: Int, _ minute: Int) -> Date {
        Self.calendar.date(from: DateComponents(year: 2026, month: 9, day: 10, hour: hour, minute: minute))!
    }

    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
}
