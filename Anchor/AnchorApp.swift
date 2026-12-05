import SwiftUI
import SwiftData
import UserNotifications

@main
struct AnchorApp: App {
    /// Nil when the store could not be opened; the app then shows `StoreUnavailableView`
    /// and never deletes or resets the store (ADR-001).
    private let sharedModelContainer: ModelContainer?
    private let storeErrorCode: String?
    private let notificationBridge: NotificationCenterBridge?
    private let deepLinks = DeepLinkInbox()

    init() {
        let schema = AnchorSchema.make()
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: AnchorMigrationPlan.self,
                configurations: [config]
            )
            sharedModelContainer = container
            storeErrorCode = nil
            let bridge = NotificationCenterBridge(context: container.mainContext, deepLinks: deepLinks)
            notificationBridge = bridge
            UNUserNotificationCenter.current().delegate = bridge
        } catch {
            AnchorLog.persistenceFailure("open ModelContainer", error)
            let nsError = error as NSError
            sharedModelContainer = nil
            storeErrorCode = "\(nsError.domain) \(nsError.code)"
            notificationBridge = nil
        }
        NotificationScheduler.registerCategories()
        AnchorTheme.install()
    }

    var body: some Scene {
        WindowGroup {
            if let sharedModelContainer {
                RootView()
                    .environment(deepLinks)
                    .modelContainer(sharedModelContainer)
            } else {
                StoreUnavailableView(errorCode: storeErrorCode ?? "unknown")
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            guard let container = sharedModelContainer else { return }
            await BackgroundRefresh.run(container: container)
        }
    }
}
