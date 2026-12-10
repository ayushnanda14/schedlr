import Foundation
import SwiftData

/// The one store connection per process (PLAN-018 step 8). `AnchorApp`, background refresh and the
/// Shortcuts intents all use it, so the store is never opened twice. A failure is kept, not retried:
/// the app shows `StoreUnavailableView` and never deletes or resets the store (ADR-001).
@MainActor
enum AnchorContainer {
    static let shared: Result<ModelContainer, Error> = Result {
        try AnchorStoreOpener.open { schema in
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: LaunchMode.isUITesting)
        }
    }

    /// Navigation requests from notifications and intents to the UI.
    static let deepLinks = DeepLinkInbox()
}
