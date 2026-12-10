import ActivityKit
import Foundation

/// The Live Activity for the block in Now (PLAN-018 step 13). The app starts, updates and ends it
/// (`LiveActivityController`); the extension only draws it (ADR-002). Compiled into both targets.
struct NowActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var title: String
        var endAt: Date
        var isPaused: Bool
    }

    /// The time block in Now. The buttons pass it back, so they act only on that block.
    var blockID: UUID
}
