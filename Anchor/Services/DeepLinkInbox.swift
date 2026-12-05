import Foundation
import Observation

/// Carries a navigation request from a notification action to the UI. Owned by `AnchorApp`,
/// written by `NotificationCenterBridge`, consumed (and cleared) by `ContentView`.
@MainActor
@Observable
final class DeepLinkInbox {
    var requestedTab: AppTab?

    nonisolated init() {}
}
