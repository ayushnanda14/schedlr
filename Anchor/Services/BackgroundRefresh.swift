import BackgroundTasks
import Foundation
import SwiftData

/// Background app refresh that reconciles reminders when the app isn't opened (PLAN-003 P1-A).
/// iOS decides when, and whether, it runs. It wakes the app briefly and makes no network calls.
@MainActor
enum BackgroundRefresh {
    static let identifier = "com.ayushnanda.Anchor.refresh"
    /// The earliest iOS may run the next refresh. The 7-day horizon makes daily runs plenty.
    static let interval: TimeInterval = 6 * 60 * 60

    static func schedule(now: Date = Date()) {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = now.addingTimeInterval(interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Expected in the simulator and when Background App Refresh is off; reminders still
            // reconcile whenever the app is opened.
            AnchorLog.notificationFailure("schedule background refresh", error)
        }
    }

    static func run(container: ModelContainer) async {
        schedule()
        await NotificationScheduler.refresh(context: container.mainContext, mayRequestAuthorization: false)
    }
}
