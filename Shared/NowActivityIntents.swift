import AppIntents
import Foundation

// The Live Activity's buttons (PLAN-018 step 13). Compiled into both targets so the extension can
// draw `Button(intent:)`, but `perform()` runs in the app's process (ADR-002): the extension's copy
// does nothing.

struct CompleteNowBlockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Done"
    static let isDiscoverable = false

    @Parameter(title: "Block")
    var blockID: String

    init() {}

    init(blockID: UUID) {
        self.blockID = blockID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ANCHOR_WIDGET_EXTENSION
        let store = try IntentStore.open()
        ShortcutActions.completeNowBlock(blockID, store: store)
        // Also ends the activity (the block is no longer current) and rewrites the widget snapshot.
        await IntentStore.reconcile(store)
        #endif
        return .result()
    }
}

struct ExtendNowBlockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "+15"
    static let isDiscoverable = false

    @Parameter(title: "Block")
    var blockID: String

    init() {}

    init(blockID: UUID) {
        self.blockID = blockID.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !ANCHOR_WIDGET_EXTENSION
        let store = try IntentStore.open()
        ShortcutActions.extendNowBlock(blockID, store: store)
        // Also updates the activity's end and rewrites the widget snapshot.
        await IntentStore.reconcile(store)
        #endif
        return .result()
    }
}
