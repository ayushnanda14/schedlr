import Foundation

/// What one status action changed, so it can be undone exactly (PLAN-005 step 5).
struct StatusChange: Equatable, Sendable {
    /// The status this action started.
    var startedID: UUID?
    /// The status this action ended (the previous one, or the current one on End).
    var endedID: UUID?
    /// The status whose estimate this action changed, and the estimate before it.
    var extendedID: UUID?
    var previousExpectedEndAt: Date?
    /// A completion this action logged (Exercising against an exercise block).
    var completionEventID: UUID?

    var isEmpty: Bool {
        startedID == nil && endedID == nil && extendedID == nil && completionEventID == nil
    }
}

/// "Not sure" is an hour; the status is checked in on when it runs out (P3-C).
enum StatusEstimate {
    static let notSureMinutes = 60
}

extension LocalSwiftDataStore {
    /// The open status, if any: started, not ended, not deleted.
    func currentStatus() -> StatusEvent? {
        activeStatuses()
            .filter { $0.endedAt == nil && $0.startedAt <= clock.now }
            .max { $0.startedAt < $1.startedAt }
    }

    func fetchStatuses(overlapping interval: DateInterval) -> [StatusEvent] {
        activeStatuses()
            .filter { status in
                let end = status.endedAt ?? .distantFuture
                return status.startedAt < interval.end && end > interval.start
            }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// True when the open status occupies time and its estimate has run out: Now asks whether
    /// it is still going. This is how "Not sure" is re-asked after its hour.
    func currentStatusNeedsCheckIn() -> Bool {
        guard let status = currentStatus(), status.kind.occupiesTime, let end = status.expectedEndAt else {
            return false
        }
        return end <= clock.now
    }

    /// Starts a status now and ends any open one.
    ///
    /// - Parameters:
    ///   - expectedMinutes: the "until about?" answer; `nil` means not sure (one hour). Ignored
    ///     for statuses that don't occupy time.
    ///   - item: the timeline item it was reported against, if any. Exercising against an
    ///     exercise block marks that block done.
    @discardableResult
    func startStatus(
        _ kind: StatusKind,
        customTitle: String = "",
        expectedMinutes: Int?,
        item: TodayTimelineItem? = nil
    ) -> StatusChange {
        let now = clock.now
        var change = StatusChange()
        if let open = currentStatus() {
            open.endedAt = now
            open.updatedAt = now
            open.syncStatusRaw = SyncStatus.notSynced.rawValue
            change.endedID = open.id
        }
        let minutes = kind.occupiesTime ? (expectedMinutes ?? StatusEstimate.notSureMinutes) : nil
        let status = StatusEvent(
            kind: kind,
            customTitle: kind == .custom ? customTitle.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            startedAt: now,
            expectedEndAt: minutes.map { now.addingTimeInterval(TimeInterval($0 * 60)) },
            timeBlockID: item?.timeBlockID
        )
        context.insert(status)
        change.startedID = status.id

        if kind == .exercising, let item, isExerciseBlock(item) {
            if case .completed = logActivityCompletion(item: item) {
                change.completionEventID = latestActivityEvent(kind: .completed, matching: item)?.id
            }
        }
        save()
        NotificationScheduler.refreshSoon(context: context)
        return change
    }

    /// Ends the open status now.
    @discardableResult
    func endCurrentStatus() -> StatusChange {
        guard let open = currentStatus() else { return StatusChange() }
        open.endedAt = clock.now
        open.updatedAt = clock.now
        open.syncStatusRaw = SyncStatus.notSynced.rawValue
        save()
        NotificationScheduler.refreshSoon(context: context)
        return StatusChange(endedID: open.id)
    }

    /// "Still going": moves the open status's estimate to `minutes` from now (or from its
    /// current estimate, if that is still ahead).
    @discardableResult
    func extendCurrentStatus(byMinutes minutes: Int) -> StatusChange {
        guard let open = currentStatus(), open.kind.occupiesTime else { return StatusChange() }
        let previous = open.expectedEndAt
        let base = max(previous ?? clock.now, clock.now)
        open.expectedEndAt = base.addingTimeInterval(TimeInterval(minutes * 60))
        open.updatedAt = clock.now
        open.syncStatusRaw = SyncStatus.notSynced.rawValue
        save()
        NotificationScheduler.refreshSoon(context: context)
        return StatusChange(extendedID: open.id, previousExpectedEndAt: previous)
    }

    func undoStatusChange(_ change: StatusChange) {
        let statuses = fetch(StatusEvent.self)
        if let id = change.startedID, let started = statuses.first(where: { $0.id == id }) {
            started.isDeleted = true
            started.syncStatusRaw = SyncStatus.pendingDelete.rawValue
            started.updatedAt = clock.now
        }
        if let id = change.endedID, let ended = statuses.first(where: { $0.id == id }) {
            ended.endedAt = nil
            ended.updatedAt = clock.now
            ended.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
        if let id = change.extendedID, let extended = statuses.first(where: { $0.id == id }) {
            extended.expectedEndAt = change.previousExpectedEndAt
            extended.updatedAt = clock.now
            extended.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
        save()
        if let eventID = change.completionEventID {
            undoActivityEvent(id: eventID)
        } else {
            NotificationScheduler.refreshSoon(context: context)
        }
    }

    private func activeStatuses() -> [StatusEvent] {
        fetch(StatusEvent.self).filter { !$0.isDeleted && $0.syncStatusRaw != SyncStatus.pendingDelete.rawValue }
    }

    private func isExerciseBlock(_ item: TodayTimelineItem) -> Bool {
        guard let activityID = item.activityID else { return false }
        return activity(id: activityID)?.kind == .exercise
    }
}

extension StatusEvent {
    /// What the status is called on screen and in plans.
    var title: String {
        kind == .custom && !customTitle.isEmpty ? customTitle : kind.displayName
    }

    /// The time the status takes up for planning: from its start to its end, or to its estimate
    /// (at least until now) while it is open. `nil` for statuses that don't occupy time.
    func busyInterval(now: Date) -> DateInterval? {
        guard kind.occupiesTime else { return nil }
        let end = endedAt ?? max(expectedEndAt ?? now, now)
        guard end > startedAt else { return nil }
        return DateInterval(start: startedAt, end: end)
    }
}
