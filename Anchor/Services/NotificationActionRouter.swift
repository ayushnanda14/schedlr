import Foundation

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
        case .start:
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
        case .view, .imUp, .moreTime, .sleptOnTime, .sleptLate, .sleptAt:
            // The wake and sleep buttons only open for now; PLAN-012 step 4 gives them their effects.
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
