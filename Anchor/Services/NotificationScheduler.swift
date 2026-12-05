import Foundation
import UserNotifications
import SwiftData

@MainActor
enum NotificationScheduler {
    static let identifierPrefix = NotificationPlanner.identifierPrefix

    static func categories() -> Set<UNNotificationCategory> {
        let done = UNNotificationAction(
            identifier: NotificationActionID.done.rawValue,
            title: "Done",
            options: []
        )
        let snooze = UNNotificationAction(
            identifier: NotificationActionID.snooze.rawValue,
            title: "Snooze",
            options: []
        )
        let view = UNNotificationAction(
            identifier: NotificationActionID.view.rawValue,
            title: "View",
            options: [.foreground]
        )
        let actionable = UNNotificationCategory(
            identifier: NotificationCategoryID.actionable.rawValue,
            actions: [done, snooze, view],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        let viewable = UNNotificationCategory(
            identifier: NotificationCategoryID.viewable.rawValue,
            actions: [snooze, view],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        return [actionable, viewable]
    }

    static func registerCategories(center: any NotificationCenterClient = SystemNotificationCenter.shared) {
        center.setCategories(categories())
    }

    static func refreshSoon(context: ModelContext) {
        Task { await refresh(context: context) }
    }

    static func refresh(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async {
        ensurePreferences(in: context)
        ensureReminderKeys(in: context)
        registerCategories(center: center)

        let profile = fetchFirst(UserProfile.self, context: context)
        let preferences = fetchFirst(NotificationPreferences.self, context: context)
        let schedule = ((try? context.fetch(FetchDescriptor<GymScheduleDay>())) ?? []).filter { !$0.isDeleted }
        let tasks = ((try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []).filter { !$0.isDeleted }

        await refresh(
            profile: profile,
            preferences: preferences,
            schedule: schedule,
            tasks: tasks,
            center: center,
            now: now,
            calendar: calendar
        )
    }

    static func refresh(
        profile: UserProfile?,
        preferences: NotificationPreferences?,
        schedule: [GymScheduleDay],
        tasks: [PeriodicTask],
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async {
        let planner = NotificationPlanner(calendar: calendar)
        let snapshot = preferences?.snapshot ?? .default
        let planned: [PlannedNotification]
        if let profile, let preferences, preferences.anyEnabled {
            planned = planner.plan(
                now: now,
                mode: profile.currentMode,
                lateNight: profile.lateNightModeActiveToday,
                preferences: snapshot,
                gymDays: schedule.map {
                    GymReminderDay(weekday: $0.weekday, title: $0.splitDay.displayName, isRest: $0.splitDay == .rest)
                },
                tasks: tasks.map { taskReminder($0, now: now, calendar: calendar) }
            )
        } else {
            planned = []
        }

        let pending = await center.pendingNotifications()
        let stale = planner.staleIdentifiers(
            pending: pending.map(\.identifier),
            planned: planned
        )
        if !stale.isEmpty {
            center.removePending(identifiers: stale)
        }

        guard profile != nil, let preferences, preferences.anyEnabled else { return }
        guard await isAuthorized(center: center) else { return }

        for item in planned {
            do {
                try await center.add(item.scheduled, calendar: calendar)
            } catch {
                AnchorLog.notificationFailure("add", kind: item.kind.rawValue, error)
            }
        }
    }

    static func status(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date()
    ) async -> NotificationStatus {
        NotificationStatus.make(
            authorization: await center.authorizationStatus(),
            remindersEnabled: fetchFirst(NotificationPreferences.self, context: context)?.anyEnabled ?? false,
            pending: await center.pendingNotifications(),
            now: now
        )
    }

    /// Asks iOS for permission (only shows a prompt when the user hasn't been asked), then reschedules.
    static func requestAuthorization(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared
    ) async {
        do {
            _ = try await center.requestAuthorization()
        } catch {
            AnchorLog.notificationFailure("requestAuthorization", error)
        }
        await refresh(context: context, center: center)
    }

    /// Schedules a snooze. It keeps the original kind, related IDs, category and planned time (D4),
    /// and replaces any earlier snooze of the same reminder because the identifier is reused.
    static func scheduleSnooze(
        _ snooze: ScheduledNotification,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        calendar: Calendar = .current
    ) async {
        do {
            try await center.add(snooze, calendar: calendar)
        } catch {
            AnchorLog.notificationFailure("add snooze", kind: snooze.payload.kind.rawValue, error)
        }
    }

    @discardableResult
    static func ensurePreferences(in context: ModelContext) -> NotificationPreferences {
        if let existing = fetchFirst(NotificationPreferences.self, context: context) {
            return existing
        }
        let prefs = NotificationPreferences()
        context.insert(prefs)
        context.saveLogged()
        return prefs
    }

    static func ensureReminderKeys(in context: ModelContext) {
        let tasks = (try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []
        var changed = false
        for task in tasks where task.reminderKey.isEmpty {
            task.reminderKey = UUID().uuidString
            changed = true
        }
        if changed { context.saveLogged() }
    }

    static func nextEightAM(
        for task: PeriodicTask,
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> Date? {
        NotificationPlanner(calendar: calendar).nextTaskFireDate(
            for: taskReminder(task, now: now, calendar: calendar),
            now: now,
            preferences: .default
        )
    }

    /// Due state is computed from the given `now` and `calendar`, never the real clock (D9).
    static func taskReminder(_ task: PeriodicTask, now: Date, calendar: Calendar) -> TaskReminder {
        TaskReminder(
            id: task.id,
            reminderKey: task.reminderKey,
            title: task.title,
            isDueTodayOrOverdue: task.isDueTodayOrOverdue(now: now, calendar: calendar),
            isOverdue: task.isOverdue(now: now, calendar: calendar),
            pausesDuringAway: task.pausesDuringAway,
            activeInModes: task.activeInModes,
            nextDueDate: task.nextDueDate(now: now, calendar: calendar)
        )
    }

    // MARK: - Authorization

    private static func isAuthorized(center: any NotificationCenterClient) async -> Bool {
        switch await center.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization()
            } catch {
                AnchorLog.notificationFailure("requestAuthorization", error)
                return false
            }
        case .denied:
            AnchorLog.notifications.notice("Skipped scheduling: notifications are denied in iOS Settings")
            return false
        }
    }

    private static func fetchFirst<T: PersistentModel>(_ type: T.Type, context: ModelContext) -> T? {
        let rows = (try? context.fetch(FetchDescriptor<T>())) ?? []
        return rows.first { row in
            if let record = row as? any SyncableRecord {
                return !record.isDeleted
            }
            return true
        }
    }
}
