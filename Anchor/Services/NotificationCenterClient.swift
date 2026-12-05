import Foundation
import UserNotifications

enum NotificationAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral

    var allowsScheduling: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined, .denied: return false
        }
    }
}

/// What the user should know about reminders: whether iOS lets Anchor send them, and when the next one is.
struct NotificationStatus: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case on
        /// iOS hasn't asked the user yet.
        case notAskedYet
        /// The user turned notifications off for Anchor in iOS Settings.
        case deniedInSettings
        /// iOS allows them, but every reminder type is off in Anchor.
        case allRemindersOff
    }

    var state: State
    var nextReminderAt: Date?

    /// Whether Today should show the reminders-off banner: only when iOS is the reason reminders
    /// can't arrive. Turning every reminder type off is the user's own choice and gets no banner.
    var needsAttention: Bool {
        state == .notAskedYet || state == .deniedInSettings
    }

    static func make(
        authorization: NotificationAuthorization,
        remindersEnabled: Bool,
        pending: [ScheduledNotification],
        now: Date
    ) -> NotificationStatus {
        let next = pending
            .filter { $0.identifier.hasPrefix(NotificationPlanner.identifierPrefix) }
            .compactMap(\.fireAt)
            .filter { $0 > now }
            .min()
        switch authorization {
        case .denied:
            return NotificationStatus(state: .deniedInSettings, nextReminderAt: nil)
        case .notDetermined:
            return NotificationStatus(state: .notAskedYet, nextReminderAt: nil)
        case .authorized, .provisional, .ephemeral:
            guard remindersEnabled else { return NotificationStatus(state: .allRemindersOff, nextReminderAt: nil) }
            return NotificationStatus(state: .on, nextReminderAt: next)
        }
    }
}

struct DeliveredNotification: Equatable, Sendable {
    var identifier: String
    var deliveredAt: Date
    var title: String
    var body: String
    var payload: NotificationPayload
}

/// The slice of `UNUserNotificationCenter` that Anchor uses. It exists so the scheduler and bridge
/// can be tested with an in-memory fake (PLAN-003, "Testing the scheduler").
@MainActor
protocol NotificationCenterClient: AnyObject {
    func authorizationStatus() async -> NotificationAuthorization
    func requestAuthorization() async throws -> Bool
    func setCategories(_ categories: Set<UNNotificationCategory>)
    func pendingNotifications() async -> [ScheduledNotification]
    func deliveredNotifications() async -> [DeliveredNotification]
    /// Adds or replaces the request with the same identifier.
    func add(_ notification: ScheduledNotification, calendar: Calendar) async throws
    func removePending(identifiers: [String])
}

@MainActor
final class SystemNotificationCenter: NotificationCenterClient {
    /// Nonisolated so it can be a default argument; the instance holds no state.
    nonisolated static let shared = SystemNotificationCenter()

    nonisolated init() {}

    private var center: UNUserNotificationCenter { .current() }

    func authorizationStatus() async -> NotificationAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized: return .authorized
        case .provisional: return .provisional
        case .ephemeral: return .ephemeral
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func setCategories(_ categories: Set<UNNotificationCategory>) {
        center.setNotificationCategories(categories)
    }

    func pendingNotifications() async -> [ScheduledNotification] {
        await center.pendingNotificationRequests().map { request in
            let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger
            return ScheduledNotification(
                identifier: request.identifier,
                title: request.content.title,
                body: request.content.body,
                threadIdentifier: request.content.threadIdentifier,
                payload: NotificationPayload(
                    userInfo: request.content.userInfo,
                    fallbackCategoryID: request.content.categoryIdentifier
                ),
                fireAt: calendarTrigger?.nextTriggerDate()
            )
        }
    }

    func deliveredNotifications() async -> [DeliveredNotification] {
        await center.deliveredNotifications().map { notification in
            let content = notification.request.content
            return DeliveredNotification(
                identifier: notification.request.identifier,
                deliveredAt: notification.date,
                title: content.title,
                body: content.body,
                payload: NotificationPayload(
                    userInfo: content.userInfo,
                    fallbackCategoryID: content.categoryIdentifier
                )
            )
        }
    }

    func add(_ notification: ScheduledNotification, calendar: Calendar) async throws {
        guard let fireAt = notification.fireAt else { return }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.categoryIdentifier = notification.payload.categoryID
        content.threadIdentifier = notification.threadIdentifier
        content.userInfo = notification.payload.userInfo
        content.interruptionLevel = notification.payload.kind.isTimeSensitive ? .timeSensitive : .active
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: notification.identifier, content: content, trigger: trigger))
    }

    func removePending(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}
