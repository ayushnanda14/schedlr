import Foundation
import SwiftData

/// What each Shortcuts intent does (PLAN-018 step 8), apart from the system so it can be tested.
/// Each writes through the same store function as the matching control in the app and returns
/// the line the intent says back.
@MainActor
enum ShortcutActions {
    /// As Today's "Going to bed".
    static func goingToBed(store: LocalSwiftDataStore) -> String {
        // Like Today, nothing before tonight's wind down (that button asks first); after midnight the night is under way.
        let now = store.clock.now
        let afterMidnight = store.usualNightDay(containing: now) < store.clock.calendar.startOfDay(for: now)
        if !afterMidnight,
           now < ProposalCoordinator(repository: store, clock: store.clock).tonight(now: now).windDownStart {
            return "It's before wind down. Open Anchor to go to bed early."
        }
        return store.goToBed().isEmpty ? "You're already in bed." : "Logged. Sleep well."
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
            return "You're already up."
        }
        // The ledger's latest entry says whether the check is still on (PLAN-008 M3).
        guard let latest = events.filter({ $0.outcome == .scheduled || $0.outcome == .withdrawn })
                .max(by: { $0.createdAt < $1.createdAt }),
              latest.outcome == .scheduled,
              let alarm = NotificationScheduler.briefingPlan(context: store.context, now: now, calendar: calendar, withSummaries: false)
                .mornings.first(where: { $0.day == calendar.startOfDay(for: now) })?.fireAt else {
            return "No wake check this morning."
        }
        let earliest = alarm.addingTimeInterval(-TimeInterval(NotificationPlanner.imUpEarliestHoursBeforeAlarm * 3600))
        guard now >= earliest else { return "Too early. Your wake check is still on." }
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

    /// As Today's workout section: today's session for today's split, created once. Like Today, no
    /// workout on a rest day or in away mode; then `started` is false and nothing is written.
    static func startWorkout(store: LocalSwiftDataStore) -> (line: String, started: Bool) {
        let profile = ((try? store.context.fetch(FetchDescriptor<UserProfile>())) ?? []).first { !$0.isDeleted }
        if profile?.currentMode == .away { return ("You're in away mode. No workout planned.", false) }
        let schedule = ((try? store.context.fetch(FetchDescriptor<GymScheduleDay>())) ?? []).filter { !$0.isDeleted }
        let split = GymDay.split(for: store.clock.now, schedule: schedule, calendar: store.clock.calendar)
        guard split != .rest else { return ("Rest day today.", false) }
        _ = store.ensureWorkoutSession(splitDay: split, notes: nil)
        return ("Workout started.", true)
    }

    // MARK: - Live Activity buttons (PLAN-018 step 13)

    /// As the Now card's Done, for the block the activity shows. Nothing when that block is no
    /// longer in Now. Returns whether it wrote.
    @discardableResult
    static func completeNowBlock(_ blockID: String, store: LocalSwiftDataStore) -> Bool {
        guard let item = nowItem(blockID, store: store) else { return false }
        return store.logActivityCompletion(item: item) == .completed
    }

    /// As the Now card's +15, for the block the activity shows. Nothing when that block is no
    /// longer in Now. Returns whether it wrote.
    @discardableResult
    static func extendNowBlock(_ blockID: String, store: LocalSwiftDataStore) -> Bool {
        guard let item = nowItem(blockID, store: store) else { return false }
        do {
            _ = try NowActions(store: store).extend(item, byMinutes: 15)
            return true
        } catch {
            AnchorLog.persistenceFailure("extend from Live Activity", error)
            return false
        }
    }

    /// Today's current item, if it is still that block.
    private static func nowItem(_ blockID: String, store: LocalSwiftDataStore) -> TodayTimelineItem? {
        guard let id = UUID(uuidString: blockID),
              let profile = store.fetch(UserProfile.self).first(where: { $0.syncStatus != .pendingDelete }),
              let current = store.todaySnapshot(at: store.clock.now, profile: profile).current,
              current.timeBlockID == id else { return nil }
        return current
    }

    /// As the status sheet. Minutes count only for statuses that take time; none, or less than
    /// one, is "Not sure".
    static func logStatus(_ kind: StatusKind, minutes: Int?, store: LocalSwiftDataStore) -> String {
        let minutes = kind.occupiesTime ? minutes.flatMap { $0 > 0 ? $0 : nil } : nil
        store.startStatus(kind, expectedMinutes: minutes)
        return "\(kind.displayName) since \(store.clock.now.formatted(date: .omitted, time: .shortened))"
    }
}
