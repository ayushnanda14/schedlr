import Foundation
import UserNotifications
@testable import Anchor

/// In-memory stand-in for `UNUserNotificationCenter`. The pending set lives on the instance, so
/// reusing one fake across scheduler calls models requests that survive an app restart.
@MainActor
final class FakeNotificationCenter: NotificationCenterClient {
    struct AddFailure: Error {}

    var status: NotificationAuthorization = .authorized
    var grantsOnRequest = true
    var failAdds = false
    private(set) var pending: [ScheduledNotification] = []
    var delivered: [DeliveredNotification] = []
    private(set) var authorizationRequests = 0
    private(set) var addCount = 0
    private(set) var removedIdentifiers: [String] = []
    private(set) var categoryIdentifiers: Set<String> = []

    func authorizationStatus() async -> NotificationAuthorization { status }

    func requestAuthorization() async throws -> Bool {
        authorizationRequests += 1
        status = grantsOnRequest ? .authorized : .denied
        return grantsOnRequest
    }

    func setCategories(_ categories: Set<UNNotificationCategory>) {
        categoryIdentifiers = Set(categories.map(\.identifier))
    }

    func pendingNotifications() async -> [ScheduledNotification] { pending }

    func deliveredNotifications() async -> [DeliveredNotification] { delivered }

    func add(_ notification: ScheduledNotification, calendar: Calendar) async throws {
        if failAdds { throw AddFailure() }
        addCount += 1
        pending.removeAll { $0.identifier == notification.identifier }
        pending.append(notification)
    }

    func removePending(identifiers: [String]) {
        removedIdentifiers.append(contentsOf: identifiers)
        pending.removeAll { identifiers.contains($0.identifier) }
    }

    /// Simulates iOS delivering a pending request.
    func deliver(_ identifier: String, at date: Date) -> DeliveredNotification? {
        guard let index = pending.firstIndex(where: { $0.identifier == identifier }) else { return nil }
        let request = pending.remove(at: index)
        let item = DeliveredNotification(
            identifier: request.identifier,
            deliveredAt: date,
            title: request.title,
            body: request.body,
            payload: request.payload
        )
        delivered.append(item)
        return item
    }
}
