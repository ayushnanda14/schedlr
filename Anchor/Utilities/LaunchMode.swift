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
}
