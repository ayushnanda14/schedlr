import Foundation
import SwiftData
import XCTest
@testable import Anchor

/// Goals, topics, progress and the fitness goal in the store (PLAN-006 step 4).
/// Week of Monday 7 September 2026, UTC, weeks starting Monday.
@MainActor
final class GoalRepositoryTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUpWithError() throws {
        container = try ModelContainer(
            for: AnchorSchema.make(),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    // MARK: - Goals

    func testCreatingAGoalMakesItsActivityAndTopics() throws {
        let store = store(at(7, 9))
        let goal = try store.createGoal(.interviewPreparation())

        let activity = try XCTUnwrap(goal.activityID.flatMap { store.activity(id: $0) })
        XCTAssertEqual(activity.title, "Interview preparation")
        XCTAssertEqual(activity.kind, .personal)
        XCTAssertFalse(activity.isFixed)
        XCTAssertEqual(store.fetchTopics(goalID: goal.id).map(\.title).first, "Arrays and strings")
        XCTAssertEqual(store.fetchTopics(goalID: goal.id).count, 7)

        let second = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        XCTAssertEqual(store.fetchGoals().map(\.id), [goal.id, second.id])
    }

    func testInvalidGoalsAreRejected() {
        let store = store(at(7, 9))
        XCTAssertThrowsError(try store.createGoal(GoalDraft(title: "  ", kind: .other, weeklySessions: 1, sessionMinutes: 30))) {
            XCTAssertEqual($0 as? GoalRepositoryError, .emptyTitle)
        }
        XCTAssertThrowsError(try store.createGoal(GoalDraft(title: "Run", kind: .fitness, weeklySessions: 0, sessionMinutes: 30))) {
            XCTAssertEqual($0 as? GoalRepositoryError, .invalidTarget)
        }
        XCTAssertTrue(store.fetchGoals().isEmpty)
    }

    func testEditingAGoalRenamesItsActivity() throws {
        let store = store(at(7, 9))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        var draft = GoalDraft(title: "Run", kind: .fitness, weeklySessions: 2, sessionMinutes: 45, fixedWeekdays: [4, 2, 2, 9])

        try store.updateGoal(goal, with: draft)

        XCTAssertEqual(goal.fixedWeekdays, [2, 4], "Sorted, unique, valid weekdays only")
        XCTAssertEqual(goal.activityID.flatMap { store.activity(id: $0) }?.title, "Run")
        XCTAssertEqual(goal.activityID.flatMap { store.activity(id: $0) }?.kind, .exercise)
        draft.title = ""
        XCTAssertThrowsError(try store.updateGoal(goal, with: draft))
    }

    func testDeletingAGoalKeepsPastSessionsAndRemovesFutureOnes() throws {
        let store = store(at(9, 12))
        let goal = try store.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 30))
        let past = try session(goal, at(8, 9), in: store)
        let future = try session(goal, at(10, 9), in: store)

        store.deleteGoal(goal)

        XCTAssertNil(store.goal(id: goal.id))
        XCTAssertNotNil(store.timeBlock(id: past.id))
        XCTAssertNil(store.timeBlock(id: future.id))
        XCTAssertTrue(store.fetchTopics(goalID: goal.id).isEmpty)
    }

    // MARK: - Progress and topics

    func testWeekProgressCountsDoneAndUpcomingSessions() throws {
        let setup = store(at(7, 6))
        let goal = try setup.createGoal(GoalDraft(title: "Read", kind: .learning, weeklySessions: 3, sessionMinutes: 60))
        let monday = try session(goal, at(7, 9), in: setup)
        try session(goal, at(8, 9), in: setup)
        try session(goal, at(10, 9), in: setup)
        try session(goal, at(14, 9), in: setup)  // next week

        let later = store(at(9, 12))
        _ = later.logActivityCompletion(item: item(monday))
        let progress = later.weekProgress(for: goal, now: at(9, 12))

        XCTAssertEqual(progress.completedSessions, 1)
        XCTAssertEqual(progress.upcomingSessions, 1, "Thursday; Tuesday lapsed, next week isn't this week")
        XCTAssertEqual(progress.sessionsToPlan, 1)
    }

    func testTopicStudyComesFromCompletedSessionsAndUndoReversesIt() throws {
        let setup = store(at(7, 6))
        let goal = try setup.createGoal(.interviewPreparation())
        let graphs = try XCTUnwrap(setup.fetchTopics(goalID: goal.id).first { $0.title == "Trees and graphs" })
        let block = try session(goal, at(7, 9), topic: graphs.id, in: setup)

        let later = store(at(7, 11))
        _ = later.logActivityCompletion(item: item(block))
        var snapshot = try XCTUnwrap(later.topicSnapshots(goalID: goal.id).first { $0.id == graphs.id })
        XCTAssertEqual(snapshot.studyCount, 1)
        XCTAssertEqual(snapshot.lastStudiedAt, at(7, 11))
        XCTAssertEqual(RevisionSchedule.state(of: snapshot, now: at(10, 9), calendar: Self.calendar), .revise)

        let event = try XCTUnwrap(later.latestActivityEvent(kind: .completed, matching: item(block)))
        later.undoActivityEvent(id: event.id)
        snapshot = try XCTUnwrap(later.topicSnapshots(goalID: goal.id).first { $0.id == graphs.id })
        XCTAssertEqual(snapshot.studyCount, 0)
        XCTAssertNil(snapshot.lastStudiedAt)
    }

    func testConfidentTopicsAndMilestones() throws {
        let store = store(at(7, 9))
        let goal = try store.createGoal(GoalDraft(title: "Prep", kind: .interviewPrep, weeklySessions: 2, sessionMinutes: 60))
        let topic = try store.addTopic(to: goal, title: "Heaps")
        store.setTopicConfident(topic, true)
        XCTAssertEqual(store.topicSnapshots(goalID: goal.id).first?.isConfident, true)
        XCTAssertThrowsError(try store.addTopic(to: goal, title: " "))

        let milestone = try store.addMilestone(to: goal, title: "First mock", targetDate: at(20, 0))
        store.setMilestoneDone(milestone, true)
        XCTAssertEqual(store.fetchMilestones(goalID: goal.id).first?.completedAt, at(7, 9))
        store.setMilestoneDone(milestone, false)
        XCTAssertNil(milestone.completedAt)
        store.deleteMilestone(milestone)
        XCTAssertTrue(store.fetchMilestones(goalID: goal.id).isEmpty)
    }

    func testGoalSessionsShowTheGoalsTitleInTodayAndCountAsExerciseForFitness() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Run", kind: .fitness, weeklySessions: 2, sessionMinutes: 45))
        let block = try session(goal, at(7, 9), in: store)

        let snapshot = TodayComposer(calendar: Self.calendar).compose(
            now: at(7, 8),
            activities: store.fetchActivities(),
            planTasks: store.fetchPlanTasks(includeClosed: false),
            timeBlocks: [block]
        )
        XCTAssertEqual(snapshot.next?.title, "Run")
        XCTAssertEqual(store.activity(id: try XCTUnwrap(block.activityID))?.kind, .exercise)
    }

    func testAGoalBlockNeedsAnExistingActivity() {
        let store = store(at(7, 6))
        XCTAssertThrowsError(try store.createTimeBlock(TimeBlockDraft(
            startAt: at(7, 9), endAt: at(7, 10), kind: .task, activityID: UUID(), goalID: UUID()
        )))
        XCTAssertThrowsError(try store.createTimeBlock(TimeBlockDraft(
            startAt: at(7, 9), endAt: at(7, 10), kind: .task, activityID: UUID()
        )), "Without a goal, a task block still needs a plan task")
    }

    // MARK: - Fitness goal (P4-F)

    func testFitnessGoalIsMadeOnceFromTheGymSchedule() throws {
        try SeedData.seedIfNeeded(context: context)
        try SeedData.seedIfNeeded(context: context)
        let store = store(at(7, 6))

        let goals = store.fetchGoals()
        XCTAssertEqual(goals.count, 1)
        let fitness = try XCTUnwrap(store.fitnessGoal())
        XCTAssertEqual(fitness.kind, .fitness)
        XCTAssertEqual(fitness.fixedWeekdays, [2, 3, 5, 6], "Mon, Tue, Thu, Fri from the seeded gym days")
        XCTAssertEqual(fitness.weeklySessions, 4)
        XCTAssertEqual(fitness.preferredTime, .morning, "Gym hour 7")
        XCTAssertEqual(fitness.activityID.flatMap { store.activity(id: $0) }?.kind, .exercise)
    }

    func testFitnessGoalFollowsGymDaysAndIsNotRecreatedAfterDelete() throws {
        try SeedData.seedIfNeeded(context: context)
        let store = store(at(7, 6))
        let friday = try XCTUnwrap(try context.fetch(FetchDescriptor<GymScheduleDay>()).first { $0.weekday == 6 })
        friday.splitDay = .rest

        store.ensureFitnessGoal()
        XCTAssertEqual(store.fitnessGoal()?.fixedWeekdays, [2, 3, 5])
        XCTAssertEqual(store.fitnessGoal()?.weeklySessions, 3)

        store.deleteGoal(try XCTUnwrap(store.fitnessGoal()))
        try SeedData.seedIfNeeded(context: context)
        XCTAssertNil(store.fitnessGoal())
        XCTAssertTrue(store.fetchGoals().isEmpty)
    }

    func testEveningGymHourPrefersEvenings() {
        XCTAssertEqual(LocalSwiftDataStore.preferredTime(forHour: 18), .evening)
        XCTAssertEqual(LocalSwiftDataStore.preferredTime(forHour: 13), .afternoon)
    }

    // MARK: - Notes and Today (P4-E)

    func testANoteAfterAMockInterviewShowsInTheGoal() throws {
        let setup = store(at(7, 6))
        let goal = try setup.createGoal(.interviewPreparation())
        let block = try session(goal, at(7, 9), in: setup)
        block.goalSessionKind = .mockInterview

        let later = store(at(7, 11))
        _ = later.logActivityCompletion(item: item(block))
        let event = try XCTUnwrap(later.latestActivityEvent(kind: .completed, matching: item(block)))
        later.setCompletionNote(eventID: event.id, note: "  Explain trade-offs sooner \n")

        let notes = later.sessionNotes(goalID: goal.id)
        XCTAssertEqual(notes.map(\.note), ["Explain trade-offs sooner"])
        XCTAssertEqual(notes.first?.kind, .mockInterview)

        later.setCompletionNote(eventID: event.id, note: " ")
        XCTAssertTrue(later.sessionNotes(goalID: goal.id).isEmpty, "An empty note clears it")
    }

    func testTodayShowsTheSessionKindAndTopic() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(.interviewPreparation())
        let graphs = try XCTUnwrap(store.fetchTopics(goalID: goal.id).first { $0.title == "Trees and graphs" })
        try session(goal, at(7, 9), topic: graphs.id, in: store)
        let day = Self.calendar.dateInterval(of: .day, for: at(7, 6))!

        let snapshot = TodayComposer(calendar: Self.calendar).compose(
            now: at(7, 6),
            activities: store.fetchActivities(),
            planTasks: [],
            timeBlocks: store.fetchTimeBlocks(overlapping: day),
            goalTopicTitles: store.goalTopicTitles()
        )

        XCTAssertEqual(snapshot.next?.goalContext, "Study · Trees and graphs")
        XCTAssertEqual(snapshot.next?.goalSessionKind, .study)
        XCTAssertEqual(snapshot.next?.title, goal.title)
    }

    func testMovingAGoalSessionInTodayDoesntRenameTheGoal() throws {
        let store = store(at(7, 6))
        let goal = try store.createGoal(GoalDraft(title: "Reading", kind: .learning, weeklySessions: 2, sessionMinutes: 30))
        let block = try session(goal, at(7, 9), in: store)
        let coordinator = CaptureCoordinator(repository: store, clock: store.clock)

        _ = try coordinator.update(item: item(block), title: "Trees", day: at(7, 0), startHour: 10, startMinute: 0, durationMinutes: 30)

        XCTAssertEqual(store.activity(id: try XCTUnwrap(goal.activityID))?.title, "Reading")
        XCTAssertEqual(block.startAt, at(7, 10), "The time still changes")
    }

    // MARK: - Helpers

    static var calendar: Calendar { GoalDomainTests.mondayFirst }

    private func store(_ now: Date) -> LocalSwiftDataStore {
        LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: Self.calendar))
    }

    @discardableResult
    private func session(_ goal: Goal, _ start: Date, minutes: Int = 60, topic: UUID? = nil, in store: LocalSwiftDataStore) throws -> TimeBlock {
        try store.createTimeBlock(TimeBlockDraft(
            startAt: start,
            endAt: start.addingTimeInterval(TimeInterval(minutes * 60)),
            kind: .task,
            activityID: goal.activityID,
            goalID: goal.id,
            goalTopicID: topic,
            goalSessionKind: topic == nil ? goal.kind.defaultSessionKind : .study
        ))
    }

    private func item(_ block: TimeBlock) -> TodayTimelineItem {
        TodayTimelineItem(
            id: block.id, title: "Session", detail: "", startAt: block.startAt, endAt: block.endAt,
            kind: .taskBlock, isLocked: false, timeBlockID: block.id, activityID: block.activityID
        )
    }

    /// September 2026; the 7th is a Monday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Self.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }
}
