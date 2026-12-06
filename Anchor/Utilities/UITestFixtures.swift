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
}
#endif
