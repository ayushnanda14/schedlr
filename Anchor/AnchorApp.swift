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
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: LaunchMode.isUITesting)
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
            #if DEBUG
            if let page = Self.galleryLaunchPage {
                NavigationStack {
                    ComponentGallery(page: page, showDetail: ProcessInfo.processInfo.arguments.contains("-anchor-gallery-detail"))
                }
            } else {
                appRoot
            }
            #else
            appRoot
            #endif
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            guard let container = sharedModelContainer else { return }
            await BackgroundRefresh.run(container: container)
        }
    }

    @ViewBuilder
    private var appRoot: some View {
        if let sharedModelContainer {
            RootView()
                .environment(deepLinks)
                .modelContainer(sharedModelContainer)
        } else {
            StoreUnavailableView(errorCode: storeErrorCode ?? "unknown")
        }
    }

    #if DEBUG
    /// `-anchor-gallery <page>` opens the design gallery instead of the app (debug builds only).
    private static var galleryLaunchPage: ComponentGallery.Page? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-anchor-gallery") else { return nil }
        let raw = args.indices.contains(i + 1) ? Int(args[i + 1]) ?? 0 : 0
        return ComponentGallery.Page(rawValue: raw) ?? .palette
    }
    #endif
}
