import Foundation
import SwiftData

/// What each Shortcuts intent does (PLAN-018 step 8), apart from the system so it can be tested.
/// Each writes through the same store function as the matching control in the app and returns
/// the line the intent says back.
@MainActor
enum ShortcutActions {
    /// As Today's "Going to bed".
    static func goingToBed(store: LocalSwiftDataStore) -> String {
        store.goToBed().isEmpty ? "You're already in bed." : "Logged. Sleep well."
    }

    /// Answers this morning's wake check exactly as the notification's I'm up action does. Does
    /// nothing when no wake check was scheduled for this morning.
    static func imUp(store: LocalSwiftDataStore) -> String {
        let calendar = store.clock.calendar
        let now = store.clock.now
        let identifier = NotificationPlanner(calendar: calendar)
            .identifier(kind: "wake", key: "check", day: calendar.startOfDay(for: now))
        let events = ((try? store.context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate { $0.requestIdentifier == identifier }
        ))) ?? []).filter { !$0.isSoftDeleted }
        if events.contains(where: { $0.outcome == .completed || $0.outcome == .opened }) {
            return "You're already marked up."
        }
        // The ledger's latest entry says whether the check is still on (PLAN-008 M3).
        guard let latest = events.filter({ $0.outcome == .scheduled || $0.outcome == .withdrawn })
                .max(by: { $0.createdAt < $1.createdAt }),
              latest.outcome == .scheduled else {
            return "No wake check this morning, so nothing to do."
        }
        let request = NotificationActionRequest(
            actionIdentifier: NotificationActionID.imUp.rawValue,
            kind: .wakeCheck,
            relatedIDs: [],
            requestIdentifier: identifier,
            title: latest.title,
            body: latest.body,
            categoryID: NotificationCategoryID.forKind(.wakeCheck).rawValue,
            plannedAt: latest.plannedFireAt
        )
        let preferences = NotificationScheduler.ensurePreferences(in: store.context).snapshot
        _ = NotificationActionRouter(store: store, preferences: preferences, calendar: calendar).handle(request, now: now)
        return "Morning. Logged that you're up."
    }

    /// As Today's workout section: today's session for today's split, created once.
    static func startWorkout(store: LocalSwiftDataStore) -> String {
        let schedule = ((try? store.context.fetch(FetchDescriptor<GymScheduleDay>())) ?? []).filter { !$0.isDeleted }
        let split = GymDay.split(for: store.clock.now, schedule: schedule, calendar: store.clock.calendar)
        _ = store.ensureWorkoutSession(splitDay: split, notes: nil)
        return "Workout started."
    }

    /// As the status sheet. Minutes count only for statuses that take time; none, or less than
    /// one, is "Not sure".
    static func logStatus(_ kind: StatusKind, minutes: Int?, store: LocalSwiftDataStore) -> String {
        let minutes = kind.occupiesTime ? minutes.flatMap { $0 > 0 ? $0 : nil } : nil
        store.startStatus(kind, expectedMinutes: minutes)
        return minutes.map { "Status set: \(kind.displayName), \($0) min." } ?? "Status set: \(kind.displayName)."
    }
}
