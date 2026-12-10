import Foundation
import SwiftData

/// The outcome of the last alarm sync, for Settings (PLAN-007).
enum BriefingAlarmState: Equatable, Sendable {
    /// The alarm or the briefing is off.
    case off
    /// Away mode: the notification comes, the alarm doesn't (P5-F).
    case away
    /// On, but AlarmKit hasn't been allowed yet; the one-time card asks.
    case needsPermission
    /// On, but alarms are turned off for Anchor in iOS Settings.
    case denied
    /// On and scheduled; the next one rings at `next` (nil when nothing is left in the horizon).
    case scheduled(next: Date?)
    /// Some alarms couldn't be scheduled.
    case failed
}

/// Keeps AlarmKit's alarms in step with the briefing times (PLAN-007). The only caller of
/// `AlarmClient`; it never asks for permission on its own, only when you tap Allow.
@MainActor
enum BriefingAlarmScheduler {
    static let alarmTitle = "Good morning"

    /// The real client, except in unit tests and UI tests, which must never touch real alarms.
    nonisolated static var systemClient: (any AlarmClient)? {
        let insideUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !insideUnitTests, !LaunchMode.isUITesting else { return nil }
        return SystemAlarmClient.shared
    }

    private(set) static var lastState: BriefingAlarmState = .off
    private static var pendingAuthorization: Task<AlarmAuthorization, Never>?

    /// Makes the scheduled alarms match the plan: keeps alarms at a planned minute, cancels the
    /// rest, adds what's missing. With the alarm off, in Away mode or without permission, every
    /// Anchor alarm is cancelled.
    @discardableResult
    static func sync(
        slots: [BriefingSlot],
        mornings: [MorningFollowUp] = [],
        now: Date = Date(),
        settings: BriefingSettings,
        mode: AppMode,
        client: any AlarmClient,
        calendar: Calendar
    ) async -> BriefingAlarmState {
        let planner = BriefingAlarmPlanner(calendar: calendar)
        let authorization = client.authorization
        let planned = planner.alarmTimes(slots: slots, settings: settings, mode: mode, authorization: authorization, mornings: mornings, now: now)
        let changes = planner.reconcile(scheduled: client.scheduledAlarms(), planned: planned)
        for id in changes.cancel {
            client.cancel(id: id)
        }
        var failed = false
        for date in changes.add {
            do {
                try await client.schedule(id: UUID(), at: date, title: alarmTitle)
            } catch {
                failed = true
                AnchorLog.notificationFailure("AlarmKit schedule", error)
                // The limit won't lift for later mornings either.
                if error as? AlarmClientError == .limitReached { break }
            }
        }

        let state: BriefingAlarmState
        if !settings.enabled || !settings.alarmEnabled {
            state = .off
        } else if mode == .away {
            state = .away
        } else if authorization == .notDetermined {
            state = .needsPermission
        } else if authorization == .denied {
            state = .denied
        } else if failed {
            state = .failed
        } else {
            state = .scheduled(next: planned.min())
        }
        lastState = state
        return state
    }

    /// Your answer to the one-time alarm offer (Today card or the last setup step). Allow keeps the
    /// alarm on and shows the iOS prompt; Not now turns the alarm off. Either way Anchor won't ask
    /// again unprompted (P5-B).
    static func answerOffer(allow: Bool, context: ModelContext, client: (any AlarmClient)? = systemClient) async {
        let prefs = NotificationScheduler.ensurePreferences(in: context)
        prefs.briefingAlarmCardAnswered = true
        prefs.briefingAlarmEnabled = allow
        prefs.updatedAt = Date()
        context.saveLogged()
        if allow, let client {
            _ = await requestAuthorization(client: client)
        }
        // Coalesced with the refresh that returning from the prompt starts.
        NotificationScheduler.refreshSoon(context: context)
    }

    /// Shows the iOS prompt (from the card's Allow or Settings). Two taps never show two prompts:
    /// a second call waits for the first (PLAN-007 step 1 found AlarmKit rejects overlapping requests).
    static func requestAuthorization(client: any AlarmClient) async -> AlarmAuthorization {
        if let pendingAuthorization {
            return await pendingAuthorization.value
        }
        let task = Task { await client.requestAuthorization() }
        pendingAuthorization = task
        let result = await task.value
        pendingAuthorization = nil
        return result
    }
}
