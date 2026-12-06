import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Week plans from real store data, accepting and undoing them (PLAN-006 step 4).
/// Week of Monday 7 September 2026, UTC, weeks starting Monday; default sleep plan (07:00–21:45).
@MainActor
final class GoalCoordinatorTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    func testInterviewPrepWeekIsSpreadWithTopicsInOrder() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(.interviewPreparation())
        let topics = store.fetchTopics(goalID: goal.id)

        let plan = GoalCoordinator(store: store).weekPlan(now: at(7, 6))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 7), at(8, 7), at(10, 7), at(13, 7)])
        XCTAssertEqual(plan.sessions.map(\.topicID), topics.prefix(4).map(\.id))
        XCTAssertEqual(Set(plan.sessions.map(\.kind)), [.study])
        XCTAssertEqual(plan.unfit, [:])
    }

    func testAcceptingCreatesGoalSessionsAndLeavesNothingMoreToPlan() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)

        let created = try coordinator.apply(coordinator.weekPlan(now: at(7, 6)))

        XCTAssertEqual(created.count, 3)
        let blocks = store.goalBlocks(goalID: goal.id)
        XCTAssertEqual(blocks.map(\.id), created)
        XCTAssertTrue(blocks.allSatisfy { $0.kind == .task && $0.activityID == goal.activityID && !$0.isLocked })
        XCTAssertTrue(blocks.allSatisfy { $0.provenance == .acceptedProposal && $0.goalSessionKind == .study })
        XCTAssertTrue(coordinator.weekPlan(now: at(7, 6)).isEmpty)
    }

    func testUndoRemovesTheSessions() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 2, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)
        let created = try coordinator.apply(coordinator.weekPlan(now: at(7, 6)))

        coordinator.undo(createdBlockIDs: created)

        XCTAssertTrue(store.goalBlocks(goalID: goal.id).isEmpty)
        XCTAssertEqual(coordinator.weekPlan(now: at(7, 6)).sessions.count, 2)
    }

    func testSessionsGoAroundCommitmentsAndOtherBlocks() throws {
        let store = store(at(7, 6))
        try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 1, sessionMinutes: 60, preferredTime: .morning))
        let work = try store.createActivity(ActivityDraft(title: "Work"))
        try store.createTimeBlock(TimeBlockDraft(startAt: at(7, 7), endAt: at(7, 11, 30), kind: .commitment, activityID: work.id, isLocked: true))

        let plan = GoalCoordinator(store: store).weekPlan(now: at(7, 6))

        XCTAssertEqual(plan.sessions.first?.startAt, at(7, 11, 45), "After work and the gap; the 15 min left of the morning is too short, so the first free time")
    }

    func testAMissedSessionIsNotCarriedOver() throws {
        let monday = store(at(7, 6))
        let goal = try monday.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 4, sessionMinutes: 60))
        _ = try GoalCoordinator(store: monday).apply(GoalCoordinator(store: monday).weekPlan(now: at(7, 6)))
        // Mon, Tue, Thu, Sun at 07:00. It's Tuesday noon; Monday's and Tuesday's weren't done.

        let tuesday = store(at(8, 12))
        let progress = tuesday.weekProgress(for: goal, now: at(8, 12))
        let plan = GoalCoordinator(store: tuesday).weekPlan(now: at(8, 12))

        XCTAssertEqual(progress.sessionsToPlan, 2)
        XCTAssertEqual(plan.sessions.count, 2, "Two to reach the target, not the two missed on top")
        XCTAssertEqual(plan.sessions.first?.startAt, at(8, 12), "Tuesday's slot is free again after it lapsed")
    }

    func testLateWorkTonightIsRespected() throws {
        let store = store(at(7, 20))
        try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 1, sessionMinutes: 30))
        let work = try store.createActivity(ActivityDraft(title: "Release"))
        try store.createTimeBlock(TimeBlockDraft(startAt: at(7, 20), endAt: at(7, 23), kind: .commitment, activityID: work.id, isLocked: true))

        let plan = GoalCoordinator(store: store).weekPlan(now: at(7, 20))

        let start = try XCTUnwrap(plan.sessions.first?.startAt)
        XCTAssertGreaterThanOrEqual(start, at(8, 7), "Nothing after late work tonight; tomorrow after wake")
    }

    func testFitnessGoalPlansWorkoutsOnGymDays() throws {
        try SeedData.seedIfNeeded(context: context)
        let store = store(at(7, 6))

        let plan = GoalCoordinator(store: store).weekPlan(now: at(7, 6))

        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 7), at(8, 7), at(10, 7), at(11, 7)], "Mon, Tue, Thu, Fri mornings")
        XCTAssertEqual(Set(plan.sessions.map(\.kind)), [.workout])
    }

    func testFinishedAndArchivedGoalsAreNotPlanned() throws {
        let store = store(at(7, 6))
        var draft = GoalDraft(title: "Old", kind: .other, weeklySessions: 2, sessionMinutes: 30)
        draft.targetDate = at(6, 0)
        try store.createGoal(draft)
        let archived = try store.createGoal(GoalDraft(title: "Paused", kind: .other, weeklySessions: 2, sessionMinutes: 30))
        store.setGoalArchived(archived, true)

        XCTAssertTrue(GoalCoordinator(store: store).weekPlan(now: at(7, 6)).isEmpty)
    }

    func testPlanForOneGoalOnly() throws {
        let store = store(at(7, 6))
        let read = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 2, sessionMinutes: 30))
        try store.createGoal(GoalDraft(title: "Write", kind: .other, weeklySessions: 2, sessionMinutes: 30))

        let plan = GoalCoordinator(store: store).weekPlan(goalIDs: [read.id], now: at(7, 6))

        XCTAssertEqual(Set(plan.sessions.map(\.goalID)), [read.id])
    }

    // MARK: - Review fixes (M1)

    func testPlanningTheRestOfAGoalSessionKeepsItsGoalAndTopic() throws {
        let monday = store(at(7, 6))
        let goal = try monday.createGoal(.interviewPreparation())
        let coordinator = GoalCoordinator(store: monday)
        let first = try XCTUnwrap(try coordinator.apply(coordinator.weekPlan(now: at(7, 6))).first)
        let block = try XCTUnwrap(monday.timeBlock(id: first))

        let during = store(at(7, 7, 20))
        let actions = NowActions(store: during)
        let item = TodayTimelineItem(
            id: block.id, title: "Interview preparation", detail: "", startAt: block.startAt, endAt: block.endAt,
            kind: .taskBlock, isLocked: false, timeBlockID: block.id, activityID: block.activityID
        )
        let done = try actions.doneForNow(item)
        let rest = try XCTUnwrap(try actions.scheduleRest(of: item, minutes: done.remainingMinutes))
        let created = try XCTUnwrap(rest.change.createdBlockID.flatMap { during.timeBlock(id: $0) })

        XCTAssertEqual(created.goalID, goal.id)
        XCTAssertEqual(created.goalTopicID, block.goalTopicID)
        XCTAssertEqual(created.goalSessionKind, .study)
    }

    func testRemovingTheOnlySessionKeepsTheGoalsActivity() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 1, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)
        let id = try XCTUnwrap(try coordinator.apply(coordinator.weekPlan(now: at(7, 6))).first)

        store.removeCapturedItem(timeBlockID: id, activityID: goal.activityID, planTaskID: nil, exceptionID: nil)

        XCTAssertNotNil(goal.activityID.flatMap { store.activity(id: $0) })
        XCTAssertEqual(try coordinator.apply(coordinator.weekPlan(now: at(7, 6))).count, 1)
    }

    func testAMissingActivityIsRecreatedWhenPlanning() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 1, sessionMinutes: 30))
        let activity = try XCTUnwrap(goal.activityID.flatMap { store.activity(id: $0) })
        store.softDeleteScheduleRecord(activity)

        let coordinator = GoalCoordinator(store: store)
        let id = try XCTUnwrap(try coordinator.apply(coordinator.weekPlan(now: at(7, 6))).first)

        let owner = try XCTUnwrap(store.timeBlock(id: id)?.activityID.flatMap { store.activity(id: $0) })
        XCTAssertEqual(owner.title, "Read")
        XCTAssertEqual(goal.activityID, owner.id)
    }

    func testAWorkoutLoggedInTheWorkoutScreenCountsForTheFitnessGoal() throws {
        try SeedData.seedIfNeeded(context: context)
        let monday = store(at(7, 6))
        let fitness = try XCTUnwrap(monday.fitnessGoal())
        let coordinator = GoalCoordinator(store: monday)
        _ = try coordinator.apply(coordinator.weekPlan(now: at(7, 6)))
        let session = WorkoutSession(date: at(7, 18), splitDay: .upperA)
        context.insert(session)
        context.insert(SetLog(exerciseName: "Bench Press", weightKg: 60, reps: 8, setNumber: 1, session: session))
        // Saturday: an unplanned workout counts as a session of its own.
        let saturday = WorkoutSession(date: at(12, 10), splitDay: .lowerA)
        context.insert(saturday)
        context.insert(SetLog(exerciseName: "Squat", weightKg: 80, reps: 5, setNumber: 1, session: saturday))
        try context.save()

        let sunday = store(at(13, 9))
        let progress = sunday.weekProgress(for: fitness, now: at(13, 9))

        XCTAssertEqual(progress.completedSessions, 2, "Monday's planned session and Saturday's extra one")
        XCTAssertEqual(progress.lapsedBlockIDs.count, 3, "Tue, Thu, Fri weren't trained")
    }

    func testFitnessSessionsKeepTheGymHour() throws {
        let prefs = NotificationPreferences()
        prefs.gymHour = 19
        context.insert(prefs)
        try SeedData.seedIfNeeded(context: context)
        let store = store(at(7, 6))

        let plan = GoalCoordinator(store: store).weekPlan(now: at(7, 6))

        XCTAssertEqual(store.fitnessGoal()?.preferredStartMinute, 19 * 60)
        XCTAssertEqual(plan.sessions.map(\.startAt), [at(7, 19), at(8, 19), at(10, 19), at(11, 19)])
    }

    func testRaisingTheTargetDoesntRepeatAPlannedTopic() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(.interviewPreparation())
        let coordinator = GoalCoordinator(store: store)
        _ = try coordinator.apply(coordinator.weekPlan(now: at(7, 6)))
        var draft = GoalDraft.interviewPreparation()
        draft.weeklySessions = 5
        try store.updateGoal(goal, with: draft)

        let plan = coordinator.weekPlan(now: at(7, 6))

        XCTAssertEqual(plan.sessions.count, 1)
        XCTAssertEqual(plan.sessions.first?.topicID, store.fetchTopics(goalID: goal.id)[4].id, "The fifth topic, not the first again")
    }

    // MARK: - Today offer (P4-C, P4-D)

    func testTodayOfferIsOneSessionTodayForAGoalThatIsBehind() throws {
        let store = store(at(9, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))

        let offer = try XCTUnwrap(GoalCoordinator(store: store).todayOffer(now: at(9, 6)))

        XCTAssertEqual(offer.goalID, goal.id)
        XCTAssertEqual(GoalDomainTests.mondayFirst.startOfDay(for: offer.startAt), at(9, 0))
        XCTAssertGreaterThanOrEqual(offer.startAt, at(9, 6))
    }

    func testNoTodayOfferWhenDismissedDisabledOrAlreadyPlannedToday() throws {
        let store = store(at(9, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)

        XCTAssertNil(coordinator.todayOffer(now: at(9, 6), excluding: [goal.id]), "Not now")

        store.setGoalTodayOffers(goal, false)
        XCTAssertNil(coordinator.todayOffer(now: at(9, 6)), "Offers turned off")
        store.setGoalTodayOffers(goal, true)

        let offer = try XCTUnwrap(coordinator.todayOffer(now: at(9, 6)))
        _ = try coordinator.apply(GoalWeekPlan(sessions: [offer], unfit: [:]))
        XCTAssertNil(coordinator.todayOffer(now: at(9, 6)), "One session a day is enough")
    }

    func testNoTodayOfferForAGoalOnTrackOrPaused() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 2, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)
        _ = try coordinator.apply(coordinator.weekPlan(now: at(7, 6)))
        let tomorrow = store.goalBlocks(goalID: goal.id).first { $0.startAt > at(8, 0) }
        XCTAssertNotNil(tomorrow)
        XCTAssertNil(coordinator.todayOffer(now: at(7, 6)), "Enough planned for the week")

        coordinator.undo(createdBlockIDs: store.goalBlocks(goalID: goal.id).map(\.id))
        store.setGoalArchived(goal, true)
        XCTAssertNil(coordinator.todayOffer(now: at(7, 6)), "Paused")
    }

    func testNoTodayOfferWhileTheDayIsOverloaded() throws {
        let store = store(at(9, 6))
        _ = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        let coordinator = GoalCoordinator(store: store)
        XCTAssertNotNil(coordinator.todayOffer(now: at(9, 6)))

        try store.createPlanTask(PlanTaskDraft(title: "Tax return", estimatedDurationMinutes: 20 * 60))
        XCTAssertNotNil(ProposalCoordinator(repository: store, clock: store.clock).currentPressure(now: at(9, 6)).summary)
        XCTAssertNil(coordinator.todayOffer(now: at(9, 6)), "The pressure notice comes first")
    }

    func testFitnessGoalRestsWhileEveryGymDayIsRest() throws {
        try SeedData.seedIfNeeded(context: context)
        let store = store(at(7, 6))
        store.ensureFitnessGoal()
        let goal = try XCTUnwrap(store.fitnessGoal())
        let days = try context.fetch(FetchDescriptor<GymScheduleDay>())
        let original = Dictionary(uniqueKeysWithValues: days.map { ($0.id, $0.splitDay) })
        for day in days { day.splitDay = .rest }
        store.ensureFitnessGoal()
        let coordinator = GoalCoordinator(store: store)

        XCTAssertTrue(store.isRestingFitnessGoal(goal))
        XCTAssertTrue(store.isPaused(goal))
        XCTAssertFalse(goal.isArchived, "Resting is derived; nothing is stored")
        XCTAssertTrue(coordinator.weekPlan(now: at(7, 6)).sessions.allSatisfy { $0.goalID != goal.id })
        XCTAssertNil(coordinator.todayOffer(now: at(7, 6)))

        for day in days { day.splitDay = original[day.id] ?? .rest }
        store.ensureFitnessGoal()
        XCTAssertFalse(store.isRestingFitnessGoal(goal), "It comes back with a gym day")
        XCTAssertFalse(coordinator.weekPlan(now: at(7, 6)).sessions.filter { $0.goalID == goal.id }.isEmpty)
    }

    // MARK: - Helpers

    private func store(_ now: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: GoalDomainTests.mondayFirst))
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        GoalDomainTests.mondayFirst.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }
}
