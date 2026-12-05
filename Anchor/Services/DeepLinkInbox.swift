import Foundation
import Observation

/// Carries a navigation request (a screen under Plan) from a notification action to the UI. Owned by `AnchorApp`,
/// written by `NotificationCenterBridge`, consumed (and cleared) by `ContentView`.
@MainActor
@Observable
final class DeepLinkInbox {
    var requestedRoute: PlanRoute?

    nonisolated init() {}
}
