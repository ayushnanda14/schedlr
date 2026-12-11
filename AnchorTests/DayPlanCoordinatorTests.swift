import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// The suggested day against the store (PLAN-019 task 7): accept and undo, goal progress, the
/// Today card, the briefing line and the day's reminder count. Monday 7 September 2026, UTC;
/// a seeded install (Monday is Upper A, gym reminder 07:00, default sleep 07:00–21:45).
@MainActor
final class DayPlanCoordinatorTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let calendar = GoalDomainTests.mondayFirst

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        try SeedData.seedIfNeeded(context: context)
        context.insert(UserProfile(currentMode: .normal))
        try context.save()
    }

    func testAcceptCreatesTheRowsAndUndoRemovesExactlyThem() throws {
        UsualDay.ensure(in: context)
        let store = store(at(6))
        let coordinator = DayPlanCoordinator(store: store)
        let proposal = try XCTUnwrap(coordinator.proposal(now: at(6)))
        XCTAssertEqual(proposal.rows.map(\.title), ["Gym: Upper A", "Work", "Lunch", "Work", "Dinner"])
        let before = Set(store.fetchActivities().map(\.id))

        let created = try coordinator.accept(proposal.rows, now: at(6))

        let blocks = store.fetchTimeBlocks(overlapping: today)
        XCTAssertEqual(Set(blocks.map(\.id)), Set(created))
        XCTAssertTrue(blocks.allSatisfy { $0.provenance == .routine })
        let fitness = try XCTUnwrap(store.fitnessGoal())
        let workout = try XCTUnwrap(blocks.first { $0.goalID == fitness.id })
        XCTAssertEqual(workout.activityID, fitness.activityID, "The Fitness goal's session, like an accepted goal offer")
        XCTAssertEqual(workout.kind, .task)
        XCTAssertEqual(blocks.filter { $0.kind == .commitment }.count, 2, "Only Work is fixed")
        let meals = blocks.filter { $0.activityID.flatMap { store.activity(id: $0) }?.kind == .meal }
        XCTAssertEqual(meals.count, 2)
        XCTAssertTrue(meals.allSatisfy { $0.kind == .task && !$0.isLocked }, "Lunch and Dinner can move")
        XCTAssertEqual(blocks.sorted { $0.startAt < $1.startAt }.map(\.startAt), proposal.rows.map(\.startAt))
        XCTAssertNil(coordinator.proposal(now: at(6)), "Accepted: nothing more to suggest")
        XCTAssertThrowsError(try coordinator.accept(proposal.rows, now: at(6))) {
            XCTAssertEqual($0 as? DayPlanCoordinator.AcceptError, .dayChanged)
        }

        coordinator.undo(createdBlockIDs: created)

        XCTAssertTrue(store.fetchTimeBlocks(overlapping: today).isEmpty)
        XCTAssertEqual(Set(store.fetchActivities().map(\.id)), before, "Each block's own activity goes too")
        XCTAssertEqual(coordinator.proposal(now: at(6))?.rows.map(\.startAt), proposal.rows.map(\.startAt))
    }

    func testAcceptRefusesOverlapsAndAChangedDay() throws {
        UsualDay.ensure(in: context)
        let store = store(at(6))
        let coordinator = DayPlanCoordinator(store: store)
        var rows = try XCTUnwrap(coordinator.proposal(now: at(6))).rows
        rows[2].startAt = at(13)
        rows[2].endAt = at(13, 30)

        XCTAssertThrowsError(try coordinator.accept(rows, now: at(6))) {
            XCTAssertEqual($0 as? DayPlanCoordinator.AcceptError, .refused("Lunch overlaps Work."))
        }

        let fresh = try XCTUnwrap(coordinator.proposal(now: at(6))).rows
        XCTAssertThrowsError(try coordinator.accept(fresh, now: at(7, 10))) {
            XCTAssertEqual($0 as? DayPlanCoordinator.AcceptError, .refused("Gym: Upper A starts before now."), "Shown at 6:00, accepted at 7:10")
        }
        let dentist = try store.createActivity(ActivityDraft(title: "Dentist"))
        try store.createTimeBlock(TimeBlockDraft(startAt: at(11), endAt: at(12), kind: .commitment, activityID: dentist.id))
        XCTAssertThrowsError(try coordinator.accept(fresh, now: at(6))) {
            XCTAssertEqual($0 as? DayPlanCoordinator.AcceptError, .refused("Work overlaps something already planned."))
        }
        XCTAssertEqual(store.fetchTimeBlocks(overlapping: today).count, 1, "Nothing was added")
    }

    func testAnAcceptedGoalSessionCountsForTheGoal() throws {
        UsualDay.ensure(in: context)
        let store = store(at(6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 60))
        let coordinator = DayPlanCoordinator(store: store)
        let proposal = try XCTUnwrap(coordinator.proposal(now: at(6)))
        XCTAssertFalse(proposal.rows.contains { $0.title == "Fitness" }, "The workout row stands for the Fitness goal")
        let toPlan = store.weekProgress(for: goal, now: at(6)).sessionsToPlan

        _ = try coordinator.accept(proposal.rows, now: at(6))

        let session = try XCTUnwrap(store.goalBlocks(goalID: goal.id).first)
        XCTAssertEqual(session.kind, .task)
        XCTAssertEqual(session.activityID, goal.activityID)
        XCTAssertEqual(session.goalSessionKind, .study)
        XCTAssertEqual(store.weekProgress(for: goal, now: at(6)).sessionsToPlan, toPlan - 1)
        XCTAssertTrue(GoalCoordinator(store: store).todayRequests(now: at(6)).isEmpty, "No goal offer on top of it")
    }

    func testTodayCardRules() throws {
        let coordinator = DayPlanCoordinator(store: store(at(9)))
        XCTAssertEqual(coordinator.card(now: at(9), dismissedDay: ""), .setUp, "No usual day yet")

        UsualDay.ensure(in: context)
        XCTAssertEqual(coordinator.card(now: at(9), dismissedDay: ""), .proposal)
        XCTAssertNil(coordinator.card(now: at(6, 30), dismissedDay: ""), "Before wake")
        XCTAssertNil(coordinator.card(now: at(19), dismissedDay: ""), "From the end of work")
        XCTAssertNil(coordinator.card(now: at(9), dismissedDay: "2026-09-07"), "Not today")
        XCTAssertEqual(coordinator.card(now: at(9), dismissedDay: "2026-09-06"), .proposal, "Back the next day")

        let created = try coordinator.accept(try XCTUnwrap(coordinator.proposal(now: at(9))).rows, now: at(9))
        XCTAssertNil(coordinator.card(now: at(9), dismissedDay: ""), "Routine blocks today")
        coordinator.undo(createdBlockIDs: created)
        XCTAssertEqual(coordinator.card(now: at(9), dismissedDay: ""), .proposal)
    }

    func testDayOffCardEndsAtSixAndAwayHasNone() throws {
        let sunday = UsualDay(weekday: 1, isWorkDay: false)
        let morning = calendar.date(byAdding: .day, value: -1, to: at(9))!
        let card = { (now: Date, away: Bool) in
            SuggestedDayCard.card(now: now, wake: morning.addingTimeInterval(-2 * 3600), usualDay: sunday, hasUsualDays: true, isAway: away,
                                  hasRoutineBlocks: false, dismissedDay: "", calendar: self.calendar)
        }
        XCTAssertEqual(card(morning, false), .proposal)
        XCTAssertNil(card(morning.addingTimeInterval(9 * 3600), false), "18:00 on a day off")
        XCTAssertNil(card(morning, true))
    }

    func testBriefingNamesAnUnacceptedSuggestion() throws {
        let store = store(at(7))
        XCTAssertFalse(store.morningBriefing(for: at(7), now: at(7)).summary.contains("Your day is ready"), "No usual day yet")

        UsualDay.ensure(in: context)
        XCTAssertTrue(store.morningBriefing(for: at(7), now: at(7)).summary
            .hasSuffix("Your day is ready — 5 blocks. Review it in Anchor."))

        let coordinator = DayPlanCoordinator(store: store)
        _ = try coordinator.accept(try XCTUnwrap(coordinator.proposal(now: at(7))).rows, now: at(7))
        XCTAssertFalse(store.morningBriefing(for: at(7), now: at(7)).summary.contains("Your day is ready"), "Accepted")
    }

    func testBriefingLineWording() {
        let empty = MorningBriefing(day: at(0), items: [], moreCount: 0, emptyMessage: "A clear day.", proposedBlocks: 1)
        XCTAssertEqual(empty.summary, "Your day is ready — 1 block. Review it in Anchor.")
        let none = MorningBriefing(day: at(0), items: [], moreCount: 0, emptyMessage: "A clear day.", proposedBlocks: 0)
        XCTAssertEqual(none.summary, "A clear day.")
    }

    /// A full default day (workout, work, meals, two goal sessions) with every reminder type on:
    /// only walks and movement give way at the cap, and they still keep out of the blocks.
    func testAFullDefaultDayStaysUnderTheReminderCap() async throws {
        UsualDay.ensure(in: context)
        let store = store(at(6))
        try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 60))
        try store.createGoal(GoalDraft(title: "Piano", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        let coordinator = DayPlanCoordinator(store: store)
        let proposal = try XCTUnwrap(coordinator.proposal(now: at(6)))
        XCTAssertEqual(proposal.rows.count, 7, "\(proposal.rows.map(\.title))")
        _ = try coordinator.accept(proposal.rows, now: at(6))
        let center = FakeNotificationCenter()

        await NotificationScheduler.refresh(context: context, center: center, now: at(6), calendar: calendar, alarmClient: nil, stepCounter: nil)

        let todays = center.pending.filter { $0.fireAt.map { calendar.isDate($0, inSameDayAs: at(6)) } ?? false }
        let byKind = Dictionary(grouping: todays, by: { $0.payload.kind.rawValue }).mapValues(\.count)
        let allByKind = Dictionary(grouping: center.pending, by: { $0.payload.kind.rawValue }).mapValues(\.count)
        print("PLAN-019 task 7 reminder count: today \(todays.count) \(byKind.sorted { $0.key < $1.key }), pending \(center.pending.count) of \(NotificationPlanner.pendingCap) \(allByKind.sorted { $0.key < $1.key })")
        // The 7-day set was already full of walk nudges; the cap only drops those (and movement
        // breaks), latest first, so nothing else is cut and today's are kept.
        let kept = center.pending.filter { ![.walk, .movement].contains($0.payload.kind) }
        XCTAssertLessThan(kept.count, NotificationPlanner.pendingCap, "Room is left for everything but walks and movement")
        XCTAssertLessThanOrEqual(todays.count, 12, "A full default day stays a calm day")
        XCTAssertFalse(todays.contains { $0.identifier.hasSuffix(NotificationPlanner.followUpSuffix) }, "No Still on? for suggested blocks")
        XCTAssertEqual(todays.filter { $0.payload.kind == .timeBlock }.count, 6, "Work twice, meals, two goal sessions")
        XCTAssertEqual(todays.filter { $0.payload.kind == .gym }.count, 1, "The workout's own reminder, once")
        let blocks = store.fetchTimeBlocks(overlapping: today).map { DateInterval(start: $0.startAt, end: $0.endAt) }
        for nudge in todays where [.walk, .movement].contains(nudge.payload.kind) {
            let fire = try XCTUnwrap(nudge.fireAt)
            XCTAssertFalse(blocks.contains { $0.start <= fire && fire < $0.end }, "\(nudge.identifier) at \(fire) is inside a block")
        }
    }

    func testDismissedGoalStaysOut() throws {
        UsualDay.ensure(in: context)
        let store = store(at(6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 60))
        let coordinator = DayPlanCoordinator(store: store)

        XCTAssertTrue(try XCTUnwrap(coordinator.proposal(now: at(6))).rows.contains { $0.title == "Read" })
        XCTAssertFalse(try XCTUnwrap(coordinator.proposal(now: at(6), excludingGoals: [goal.id])).rows.contains { $0.title == "Read" })
    }

    func testStillWorkingOnlyAfterTheLastWorkAndNotOverOtherBlocks() throws {
        UsualDay.ensure(in: context)
        let store = store(at(9))
        let coordinator = DayPlanCoordinator(store: store)
        let rows = try XCTUnwrap(coordinator.proposal(now: at(9))).rows
        _ = try coordinator.accept(rows, now: at(9))
        let blocks = store.fetchTimeBlocks(overlapping: today)
        let lunch = try XCTUnwrap(blocks.first { $0.activityID.flatMap { store.activity(id: $0) }?.title == "Lunch" })
        let lastWork = try XCTUnwrap(blocks.filter { $0.kind == .commitment }.max { $0.endAt < $1.endAt })

        XCTAssertNil(coordinator.overrunWork(now: at(13, 40), currentBlockID: lunch.id), "Lunch break: Lunch is Now, not Work")
        XCTAssertEqual(coordinator.overrunWork(now: at(19, 5), currentBlockID: nil)?.id, lastWork.id)
        let workout = try XCTUnwrap(blocks.first { $0.goalID != nil })
        XCTAssertEqual(coordinator.overrunWork(now: at(19, 5), currentBlockID: workout.id)?.id, lastWork.id, "A suggested block after it")
        XCTAssertNil(coordinator.overrunWork(now: at(20, 1), currentBlockID: nil), "Over an hour past")
        let call = try store.createActivity(ActivityDraft(title: "Call"))
        let other = try store.createTimeBlock(TimeBlockDraft(startAt: at(19), endAt: at(19, 30), kind: .commitment, activityID: call.id))
        XCTAssertNil(coordinator.overrunWork(now: at(19, 5), currentBlockID: other.id), "Something else is Now")
    }

    /// Final fix: asleep during the last Work block (a nap, a sick day), so no Still working.
    func testNoStillWorkingWhenAsleepDuringTheLastWork() throws {
        UsualDay.ensure(in: context)
        let store = store(at(9))
        let coordinator = DayPlanCoordinator(store: store)
        _ = try coordinator.accept(try XCTUnwrap(coordinator.proposal(now: at(9))).rows, now: at(9))
        XCTAssertNotNil(coordinator.overrunWork(now: at(19, 5), currentBlockID: nil))

        let nap = StatusEvent(kind: .asleep, startedAt: at(15), expectedEndAt: nil)
        nap.endedAt = at(16)
        context.insert(nap)
        try context.save()

        XCTAssertNil(coordinator.overrunWork(now: at(19, 5), currentBlockID: nil))
    }

    /// Gallery 8: Still working at 19:05 runs Work to 19:35, and the replan proposal moves the
    /// workout and Dinner, which are movable.
    func testStillWorkingExtendsFromNowAndTheEveningMoves() throws {
        UsualDay.ensure(in: context)
        let morning = store(at(9))
        _ = try DayPlanCoordinator(store: morning).accept(try XCTUnwrap(DayPlanCoordinator(store: morning).proposal(now: at(9))).rows, now: at(9))
        let evening = store(at(19, 5))
        let work = try XCTUnwrap(DayPlanCoordinator(store: evening).overrunWork(now: at(19, 5), currentBlockID: nil))
        let item = TodayTimelineItem(id: work.id, title: "Work", detail: "", startAt: work.startAt, endAt: work.endAt,
                                     kind: .fixedCommitment, isLocked: false, timeBlockID: work.id, activityID: work.activityID)

        _ = try NowActions(store: evening).extend(item, byMinutes: 30, fromNow: true)

        XCTAssertEqual(evening.timeBlock(id: work.id)?.endAt, at(19, 35))
        let proposal = try XCTUnwrap(ProposalCoordinator(repository: evening, clock: evening.clock).makeProposal(now: at(19, 5)))
        let workout = try XCTUnwrap(evening.fetchTimeBlocks(overlapping: today).first { $0.goalID != nil })
        XCTAssertTrue(proposal.changes.contains { $0.id == workout.id }, "\(proposal.reason)")
    }

    func testRoutineBlocksStayRoutineThroughAMovePlanItAndAreNeverIgnored() throws {
        UsualDay.ensure(in: context)
        let morning = store(at(9))
        _ = try DayPlanCoordinator(store: morning).accept(try XCTUnwrap(DayPlanCoordinator(store: morning).proposal(now: at(9))).rows, now: at(9))
        let lunch = try XCTUnwrap(morning.fetchTimeBlocks(overlapping: today).first { $0.activityID.flatMap { morning.activity(id: $0) }?.title == "Lunch" })

        // A replan move (applied with .acceptedProposal) keeps it routine.
        try morning.updateTimeBlock(lunch, startAt: at(14), endAt: at(14, 30), reason: "Moved", provenance: .acceptedProposal)
        XCTAssertEqual(lunch.provenance, .routine)

        // Done for now → Plan it on Lunch.
        let noon = store(at(14, 10))
        let item = TodayTimelineItem(id: lunch.id, title: "Lunch", detail: "", startAt: lunch.startAt, endAt: lunch.endAt,
                                     kind: .taskBlock, isLocked: false, timeBlockID: lunch.id, activityID: lunch.activityID)
        XCTAssertNotNil(try NowActions(store: noon).scheduleRest(of: item, minutes: 15))

        // Its delivered, unticked reminder isn't counted.
        context.insert(NotificationEvent(requestIdentifier: "anchor.block.\(lunch.id)", kind: .timeBlock, title: "Lunch", body: "",
                                         plannedFireAt: at(14), relatedRecordID: lunch.id, outcome: .delivered, createdAt: at(14)))
        try context.save()
        XCTAssertTrue(store(at(16)).executionFacts(now: at(16)).reminders.filter { $0.kind == .timeBlock }.isEmpty)
    }

    func testBriefingLineRespectsNotToday() throws {
        UsualDay.ensure(in: context)
        let store = store(at(7))
        let previous = UserDefaults.standard.string(forKey: DayPlanDismissal.key)
        defer { UserDefaults.standard.set(previous, forKey: DayPlanDismissal.key) }

        UserDefaults.standard.set("2026-09-07", forKey: DayPlanDismissal.key)
        XCTAssertFalse(store.morningBriefing(for: at(7), now: at(7)).summary.contains("Your day is ready"))
        UserDefaults.standard.set("2026-09-06", forKey: DayPlanDismissal.key)
        XCTAssertTrue(store.morningBriefing(for: at(7), now: at(7)).summary.contains("Your day is ready"))
    }

    // MARK: - Helpers

    private var today: DateInterval { DateInterval(start: at(0), duration: 86_400) }

    private func store(_ now: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: calendar))
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: 7, hour: hour, minute: minute))!
    }
}
