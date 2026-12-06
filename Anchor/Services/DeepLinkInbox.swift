import Foundation
import Observation

/// Carries a navigation request (a screen under Plan) from a notification action to the UI. Owned by `AnchorApp`,
/// written by `NotificationCenterBridge`, consumed (and cleared) by `ContentView`.
@MainActor
@Observable
final class DeepLinkInbox {
    var requestedRoute: PlanRoute?
    /// The morning briefing notification was opened: show Today and the full briefing (PLAN-007).
    var briefingRequested = false

    nonisolated init() {}
}
