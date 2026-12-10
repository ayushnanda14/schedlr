import Foundation
import Observation

/// Carries a navigation request (a screen under Plan, or Today) from a notification action or a
/// Shortcuts intent to the UI. One per process in `AnchorContainer`, written by
/// `NotificationCenterBridge` and the intents, consumed (and cleared) by `ContentView`.
@MainActor
@Observable
final class DeepLinkInbox {
    var requestedRoute: PlanRoute?
    /// The morning briefing notification was opened: show Today and the full briefing (PLAN-007).
    var briefingRequested = false
    /// A Shortcuts intent opened the app with nothing more specific to show: show Today.
    var todayRequested = false

    nonisolated init() {}
}
