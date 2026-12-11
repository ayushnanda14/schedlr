#if DEBUG
import Foundation
import SwiftData

/// Fixtures for UI tests, Debug builds only. Used only with `-ui-testing`, so they write to the
/// in-memory store, never to real data.
@MainActor
enum UITestFixtures {
    static let currentBlockTitle = "Focus block"
    static let nextBlockTitle = "Next block"

    /// A task from 30 minutes ago to an hour from now, so Now shows it with its actions, and a
    /// short one after it, so Next has a row (it lands tomorrow, and is skipped, near midnight).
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
        guard let next = try? store.createPlanTask(PlanTaskDraft(title: nextBlockTitle, estimatedDurationMinutes: 30)) else { return }
        _ = try? store.createTimeBlock(TimeBlockDraft(
            startAt: now.addingTimeInterval(90 * 60),
            endAt: now.addingTimeInterval(120 * 60),
            kind: .task,
            planTaskID: next.id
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

    /// Today's weekday becomes Upper A in the split (PLAN-016).
    static func makeTodayAWorkoutDay(store: LocalSwiftDataStore) {
        precondition(LaunchMode.isUITesting, "Fixtures are only for the in-memory UI test store")
        let weekday = store.clock.calendar.component(.weekday, from: store.clock.now)
        let days = (try? store.context.fetch(FetchDescriptor<GymScheduleDay>())) ?? []
        guard let today = days.first(where: { !$0.isDeleted && $0.weekday == weekday }) else { return }
        today.splitDay = .upperA
        store.persist(today)
    }

    /// Eight workout reminders over the last eight mornings, none answered, so Today suggests
    /// turning workout reminders off.
    static func addIgnoredWorkoutReminders(store: LocalSwiftDataStore) {
        precondition(LaunchMode.isUITesting, "Fixtures are only for the in-memory UI test store")
        let calendar = store.clock.calendar
        let today = calendar.startOfDay(for: store.clock.now)
        for daysAgo in 1...8 {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let fireAt = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day) else { continue }
            store.context.insert(NotificationEvent(
                requestIdentifier: "anchor.gym.fixture.\(daysAgo)", kind: .gym, title: "Workout", body: "",
                plannedFireAt: fireAt, outcome: .delivered, createdAt: fireAt
            ))
        }
        store.context.saveLogged()
    }

    static let overrunGoalTitle = "Study"

    /// A 60-minute Study goal whose sessions on the last five mornings each needed 30 more
    /// minutes (Add time, then Done), so the sessions-running-over pattern applies (PLAN-008).
    /// Today offers are off, so the goal offer doesn't take the suggestion's place.
    static func addOverrunningGoal(store: LocalSwiftDataStore) {
        precondition(LaunchMode.isUITesting, "Fixtures are only for the in-memory UI test store")
        let calendar = store.clock.calendar
        let today = calendar.startOfDay(for: store.clock.now)
        let goal = Goal(title: overrunGoalTitle, kind: .learning, weeklySessions: 5, sessionMinutes: 60, preferredTime: .morning)
        goal.todayOffersEnabled = false
        store.context.insert(goal)
        for daysAgo in 1...5 {
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { continue }
            let plannedEnd = start.addingTimeInterval(60 * 60)
            let end = plannedEnd.addingTimeInterval(30 * 60)
            let block = TimeBlock(startAt: start, endAt: end, kind: .task, goalID: goal.id, createdAt: start)
            store.context.insert(block)
            store.context.insert(ScheduleChangeEvent(
                timeBlockID: block.id, kind: .resized, beforeStartAt: start, beforeEndAt: plannedEnd,
                afterStartAt: start, afterEndAt: end, reason: NowActions.extendedReason, createdAt: plannedEnd
            ))
            store.context.insert(ActivityCompletionEvent(
                kind: .completed, timeBlockID: block.id, plannedTitle: overrunGoalTitle,
                actualTitle: overrunGoalTitle, occurredAt: end
            ))
        }
        store.context.saveLogged()
    }
}
#endif
