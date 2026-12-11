import Foundation
import SwiftData

@MainActor
struct NotificationActionRouter {
    let store: LocalSwiftDataStore
    let planner: NotificationPlanner
    let preferences: NotificationPreferenceSnapshot

    init(
        store: LocalSwiftDataStore,
        preferences: NotificationPreferenceSnapshot = .default,
        calendar: Calendar? = nil
    ) {
        self.store = store
        self.preferences = preferences
        self.planner = NotificationPlanner(calendar: calendar ?? store.clock.calendar)
    }

    func handle(_ request: NotificationActionRequest, now: Date) -> NotificationActionResult {
        let action = NotificationActionID(rawValue: request.actionIdentifier)
        switch action {
        case .done:
            return complete(request, now: now)
        case .snooze:
            return snooze(request, minutes: preferences.snoozeMinutes, now: now)
        case .plus15:
            return snooze(request, minutes: 15, now: now)
        case .skip:
            return skip(request, now: now)
        case .skipToday:
            if request.kind == .walk { store.setWalk(.skipped, on: walkDay(of: request, now: now)) }
            return skip(request, now: now)
        case .later:
            // The planner brings the nudge back itself, from this row (PLAN-016).
            record(outcome: .snoozed, request: request, now: now, snoozeMinutes: NotificationPlanner.walkLaterMinutes)
            return .completed(title: request.title)
        case .start, .logWorkout:
            // At home the Workout screen is the workout log (PLAN-019 P19-D).
            record(outcome: .started, request: request, now: now)
            return .openWorkout
        case .windDown:
            record(outcome: .completed, request: request, now: now)
            // Logs going to bed, as the button on Today does (PLAN-010), but only at bedtime: a
            // reminder left in Notification Center and tapped next morning only acknowledges.
            if store.isBedtime(now) {
                store.goToBed()
            }
            return .completed(title: request.title)
        case .imUp:
            // The refresh after every action reads this row: the wake check and backup alarm go.
            record(outcome: .completed, request: request, now: now)
            return .completed(title: request.title)
        case .moreTime:
            return moreTime(request, now: now)
        case .sleptOnTime:
            return logSleep(request, now: now) { $0 }
        case .sleptLate:
            return logSleep(request, now: now) { $0.addingTimeInterval(60 * 60) }
        case .sleptAt:
            return sleptAt(request, now: now)
        case .view:
            record(outcome: .opened, request: request, now: now)
            return .opened
        case nil:
            if request.actionIdentifier == "com.apple.UNNotificationDefaultActionIdentifier" {
                record(outcome: .opened, request: request, now: now)
                return .opened
            }
            if request.actionIdentifier == "com.apple.UNNotificationDismissActionIdentifier" {
                record(outcome: .dismissed, request: request, now: now)
                return .dismissed
            }
            return .ignored
        }
    }

    private func complete(_ request: NotificationActionRequest, now: Date) -> NotificationActionResult {
        guard request.kind != .unknown else {
            record(outcome: .opened, request: request, now: now)
            return .ignored
        }
        if request.kind == .periodicTask, let taskID = request.relatedIDs.first {
            _ = store.logPeriodicTaskCompletion(taskID: taskID)
        }
        if request.kind == .timeBlock, let blockID = request.relatedIDs.first, let item = timelineItem(blockID: blockID) {
            _ = store.logActivityCompletion(item: item)
        }
        if request.kind == .walk {
            store.setWalk(.done, on: walkDay(of: request, now: now))
        }
        record(outcome: .completed, request: request, now: now, source: .notification)
        return .completed(title: request.title)
    }

    /// Gym: the day's remaining gym reminders stop. Block: the block's reminder stops. The skip is
    /// recorded as an outcome, which the next refresh reads.
    private func skip(_ request: NotificationActionRequest, now: Date) -> NotificationActionResult {
        record(outcome: .skipped, request: request, now: now)
        return .skipped
    }

    private func snooze(_ request: NotificationActionRequest, minutes: Int, now: Date) -> NotificationActionResult {
        let fireAt = planner.snoozeFireDate(
            from: now, minutes: minutes, kind: request.kind, relatedIDs: request.relatedIDs, preferences: preferences
        )
        record(
            outcome: .snoozed,
            request: request,
            now: now,
            source: .notification,
            snoozeMinutes: minutes
        )
        return .snoozed(ScheduledNotification(
            identifier: Self.snoozeIdentifier(for: request.requestIdentifier),
            title: request.title,
            body: request.body,
            threadIdentifier: "snooze",
            payload: NotificationPayload(
                kind: request.kind,
                reason: request.reason,
                relatedIDs: request.relatedIDs,
                plannedAt: request.plannedAt ?? now,
                categoryID: request.categoryID
            ),
            fireAt: fireAt
        ))
    }

    /// The morning a wake or sleep notification is about, which can be a day earlier than `now`
    /// when it's answered late from Notification Center.
    private func morning(of request: NotificationActionRequest, now: Date) -> Date {
        planner.morning(ofIdentifier: request.requestIdentifier, fallback: request.plannedAt ?? now)
    }

    /// The day a walk nudge was for, from its identifier's day stamp (a Later re-post's too), so
    /// an answer after midnight still lands on its day.
    private func walkDay(of request: NotificationActionRequest, now: Date) -> Date {
        var identifier = request.requestIdentifier
        if identifier.hasSuffix(NotificationPlanner.walkLaterSuffix) {
            identifier.removeLast(NotificationPlanner.walkLaterSuffix.count)
        }
        return planner.morning(ofIdentifier: identifier, fallback: request.plannedAt ?? now)
    }

    /// "10 more minutes": the planner moves the check and the backup alarm itself; this only
    /// records the answer, up to the cap.
    private func moreTime(_ request: NotificationActionRequest, now: Date) -> NotificationActionResult {
        let day = morning(of: request, now: now)
        let used = ((try? store.context.fetch(FetchDescriptor<NotificationEvent>())) ?? []).filter {
            !$0.isDeleted && $0.kind == .wakeCheck && $0.outcome == .snoozed
                && planner.morning(ofIdentifier: $0.requestIdentifier, fallback: $0.plannedFireAt) == day
        }.count
        guard used < NotificationPlanner.maxMoreTimes else { return .ignored }
        record(outcome: .snoozed, request: request, now: now, snoozeMinutes: NotificationPlanner.moreTimeMinutes)
        return .completed(title: request.title)
    }

    /// "On time" / "An hour late": the usual bedtime of the night before that morning, shifted.
    private func logSleep(
        _ request: NotificationActionRequest,
        now: Date,
        shift: (Date) -> Date
    ) -> NotificationActionResult {
        store.logBedtime(at: shift(store.usualBedtime(before: morning(of: request, now: now))))
        record(outcome: .completed, request: request, now: now)
        return .completed(title: request.title)
    }

    /// A typed time. Unreadable text is asked about once more, a minute later.
    private func sleptAt(_ request: NotificationActionRequest, now: Date) -> NotificationActionResult {
        let day = morning(of: request, now: now)
        if let text = request.userText,
           let time = CaptureInterpreter().clockTime(in: text),
           let bedtime = store.typedBedtime(
               hour: time.hour, minute: time.minute, morning: day, now: now,
               // "12:30pm" is noon; only an unmarked 12 may mean just after midnight.
               twelveMayBeMidnight: !text.lowercased().contains("pm")
           ) {
            store.logBedtime(at: bedtime)
            record(outcome: .completed, request: request, now: now)
            return .completed(title: request.title)
        }
        if request.requestIdentifier.hasPrefix(NotificationPlanner.snoozePrefix) {
            record(outcome: .dismissed, request: request, now: now)
            return .dismissed
        }
        record(outcome: .snoozed, request: request, now: now, snoozeMinutes: 1)
        return .snoozed(ScheduledNotification(
            identifier: Self.snoozeIdentifier(for: request.requestIdentifier),
            title: "When did you get to sleep?",
            body: "I couldn't read that. Try 1:30 or 11pm.",
            threadIdentifier: "snooze",
            payload: NotificationPayload(
                kind: request.kind,
                reason: request.reason,
                relatedIDs: request.relatedIDs,
                plannedAt: request.plannedAt ?? now,
                categoryID: request.categoryID
            ),
            fireAt: now.addingTimeInterval(60)
        ))
    }

    /// One snooze per original reminder: snoozing a snooze reuses the same identifier.
    static func snoozeIdentifier(for requestIdentifier: String) -> String {
        let prefix = NotificationPlanner.snoozePrefix
        let original = requestIdentifier.hasPrefix(prefix)
            ? String(requestIdentifier.dropFirst(prefix.count))
            : requestIdentifier
        return prefix + original
    }

    /// The block as Today shows it, so a notification Done writes the same completion as Today.
    private func timelineItem(blockID: UUID) -> TodayTimelineItem? {
        guard let block = store.timeBlock(id: blockID) else { return nil }
        let kind: TodayTimelineItem.Kind
        let title: String
        switch block.kind {
        case .commitment:
            kind = .fixedCommitment
            title = block.activityID.flatMap { store.activity(id: $0)?.title } ?? "Commitment"
        case .task:
            kind = .taskBlock
            title = block.planTaskID.flatMap { store.planTask(id: $0)?.title }
                ?? block.activityID.flatMap { store.activity(id: $0)?.title }
                ?? "Scheduled task"
        case .buffer:
            kind = .buffer
            title = "Buffer"
        }
        return TodayTimelineItem(
            id: block.id,
            title: title,
            detail: "",
            startAt: block.startAt,
            endAt: block.endAt,
            kind: kind,
            isLocked: block.isLocked,
            timeBlockID: block.id,
            activityID: block.activityID,
            planTaskID: block.planTaskID
        )
    }

    private func record(
        outcome: NotificationOutcome,
        request: NotificationActionRequest,
        now: Date,
        source: ActionEventSource = .notification,
        snoozeMinutes: Int = 0
    ) {
        store.recordNotificationOutcome(
            requestIdentifier: request.requestIdentifier,
            kind: request.kind,
            title: request.title,
            body: request.body,
            plannedFireAt: request.plannedAt ?? now,
            relatedRecordID: request.relatedIDs.first,
            outcome: outcome,
            source: source,
            snoozeMinutes: snoozeMinutes,
            at: now
        )
    }
}
