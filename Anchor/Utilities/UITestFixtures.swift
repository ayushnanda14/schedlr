#if DEBUG
import Foundation

/// Fixtures for UI tests, Debug builds only. Used only with `-ui-testing`, so they write to the
/// in-memory store, never to real data.
@MainActor
enum UITestFixtures {
    static let currentBlockTitle = "Focus block"

    /// A task from 30 minutes ago to an hour from now, so Now shows it with its actions.
    static func addCurrentBlock(store: LocalSwiftDataStore) {
        precondition(LaunchMode.isUITesting, "Fixtures are only for the in-memory UI test store")
        let now = store.clock.now
        guard let task = try? store.createPlanTask(PlanTaskDraft(title: currentBlockTitle, estimatedDurationMinutes: 90)) else {
            return
        }
        _ = try? store.createTimeBlock(TimeBlockDraft(
            startAt: now.addingTimeInterval(-30 * 60),
            endAt: now.addingTimeInterval(60 * 60),
            kind: .task,
            planTaskID: task.id
        ))
    }

    /// An interview-preparation goal with a session in progress now, so UI tests can finish a
    /// goal session (PLAN-006 step 9): a mock interview (note sheet), or study on the first topic.
    static func addCurrentGoalSession(store: LocalSwiftDataStore, kind: GoalSessionKind) {
        precondition(LaunchMode.isUITesting, "Fixtures are only for the in-memory UI test store")
        let now = store.clock.now
        guard let goal = try? store.createGoal(.interviewPreparation()) else { return }
        let topic = kind == .study ? store.fetchTopics(goalID: goal.id).first?.id : nil
        _ = try? store.createTimeBlock(TimeBlockDraft(
            startAt: now.addingTimeInterval(-20 * 60),
            endAt: now.addingTimeInterval(40 * 60),
            kind: .task,
            activityID: goal.activityID,
            goalID: goal.id,
            goalTopicID: topic,
            goalSessionKind: kind
        ))
    }
}
#endif
