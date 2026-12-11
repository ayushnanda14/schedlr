import Foundation

/// Launch switches for automated testing (PLAN-004 P2-C). Debug builds only: a release build
/// ignores every argument here, so normal launches always use the on-device store.
enum LaunchMode {
    /// `-ui-testing`: UI tests run against a fresh in-memory store, seeded by the normal
    /// first-launch path, and never prompt for or schedule notifications. The on-device store
    /// is not opened, so UI tests can't read or change real data.
    static var isUITesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ui-testing")
        #else
        false
        #endif
    }

    /// `-ui-testing-current-block` (with `-ui-testing`): adds one task that is in progress now,
    /// so UI tests can use Now's actions (PLAN-005). In-memory store only.
    static var seedsCurrentBlock: Bool {
        #if DEBUG
        isUITesting && ProcessInfo.processInfo.arguments.contains("-ui-testing-current-block")
        #else
        false
        #endif
    }

    /// `-ui-testing-morning` (with `-ui-testing`): shows Today's Morning section at any time of day,
    /// so UI tests don't depend on the clock (PLAN-007).
    static var forcesMorningSection: Bool {
        #if DEBUG
        isUITesting && ProcessInfo.processInfo.arguments.contains("-ui-testing-morning")
        #else
        false
        #endif
    }

    /// `-ui-testing-goal-session <study|mockInterview>` (with `-ui-testing`): adds an
    /// interview-preparation goal with that kind of session in progress now (PLAN-006).
    /// In-memory store only.
    static var seededGoalSessionKind: GoalSessionKind? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard isUITesting, let index = arguments.firstIndex(of: "-ui-testing-goal-session"),
              arguments.indices.contains(index + 1) else { return nil }
        return GoalSessionKind(rawValue: arguments[index + 1])
        #else
        nil
        #endif
    }

    /// `-ui-testing-workout-day` (with `-ui-testing`): today is Upper A in the split, whatever the
    /// weekday, so UI tests see Today's Workout section (PLAN-016). In-memory store only.
    static var makesTodayAWorkoutDay: Bool {
        #if DEBUG
        isUITesting && ProcessInfo.processInfo.arguments.contains("-ui-testing-workout-day")
        #else
        false
        #endif
    }

    /// `-ui-testing-ignored-workout` (with `-ui-testing`): eight unanswered workout reminders,
    /// so Today suggests turning them off. In-memory store only.
    static var seedsIgnoredWorkoutReminders: Bool {
        #if DEBUG
        isUITesting && ProcessInfo.processInfo.arguments.contains("-ui-testing-ignored-workout")
        #else
        false
        #endif
    }

    /// `-ui-testing-overrun` (with `-ui-testing`): adds a Study goal whose last five sessions
    /// each needed Add time, so Today suggests longer sessions (PLAN-008). In-memory store only.
    static var seedsOverrunningGoal: Bool {
        #if DEBUG
        isUITesting && ProcessInfo.processInfo.arguments.contains("-ui-testing-overrun")
        #else
        false
        #endif
    }
}
