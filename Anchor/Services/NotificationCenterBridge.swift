import Foundation
import UserNotifications
import SwiftData

@MainActor
final class NotificationCenterBridge: NSObject, UNUserNotificationCenterDelegate {
    private let context: ModelContext
    private let center: any NotificationCenterClient
    private let deepLinks: DeepLinkInbox?

    init(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        deepLinks: DeepLinkInbox? = nil
    ) {
        self.context = context
        self.center = center
        self.deepLinks = deepLinks
        super.init()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let content = notification.request.content
        recordDelivery(DeliveredNotification(
            identifier: notification.request.identifier,
            deliveredAt: notification.date,
            title: content.title,
            body: content.body,
            payload: NotificationPayload(userInfo: content.userInfo, fallbackCategoryID: content.categoryIdentifier)
        ))
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let notification = response.notification
        let content = notification.request.content
        await handle(
            actionIdentifier: response.actionIdentifier,
            delivered: DeliveredNotification(
                identifier: notification.request.identifier,
                deliveredAt: notification.date,
                title: content.title,
                body: content.body,
                payload: NotificationPayload(userInfo: content.userInfo, fallbackCategoryID: content.categoryIdentifier)
            ),
            now: Date()
        )
    }

    /// Handles an action on a delivered notification: routes it, schedules a snooze if needed,
    /// then reconciles reminders. Separate from the delegate method so it can be tested.
    @discardableResult
    func handle(
        actionIdentifier: String,
        delivered: DeliveredNotification,
        now: Date,
        calendar: Calendar = .current
    ) async -> NotificationActionResult {
        let payload = delivered.payload
        let request = NotificationActionRequest(
            actionIdentifier: actionIdentifier,
            kind: payload.kind,
            relatedIDs: payload.relatedIDs,
            requestIdentifier: delivered.identifier,
            title: delivered.title,
            body: delivered.body,
            reason: payload.reason,
            categoryID: payload.categoryID,
            // Requests from older builds carry no planned time; their delivery time is the closest record.
            plannedAt: payload.plannedAt ?? delivered.deliveredAt
        )
        let store = LocalSwiftDataStore(context: context)
        let preferences = NotificationScheduler.ensurePreferences(in: context).snapshot
        let router = NotificationActionRouter(store: store, preferences: preferences, calendar: calendar)
        let result = router.handle(request, now: now)
        switch result {
        case .snoozed(let snooze):
            await NotificationScheduler.scheduleSnooze(snooze, center: center, calendar: calendar)
        case .openWorkout:
            deepLinks?.requestedTab = .workout
        case .ignored, .completed, .opened, .dismissed, .skipped:
            break
        }
        await NotificationScheduler.refresh(context: context, center: center, now: now, calendar: calendar)
        return result
    }

    private func recordDelivery(_ delivered: DeliveredNotification) {
        let store = LocalSwiftDataStore(context: context)
        store.recordNotificationOutcome(
            requestIdentifier: delivered.identifier,
            kind: delivered.payload.kind,
            title: delivered.title,
            body: delivered.body,
            plannedFireAt: delivered.payload.plannedAt ?? delivered.deliveredAt,
            relatedRecordID: delivered.payload.relatedIDs.first,
            outcome: .delivered,
            source: .notification,
            snoozeMinutes: 0,
            at: Date()
        )
    }
}
