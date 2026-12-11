import Foundation

/// What a Now action changed, so Undo can reverse exactly that (PLAN-005 step 6).
struct NowActionChange: Equatable, Sendable {
    /// The block whose times changed, and its times before.
    var blockID: UUID?
    var beforeStartAt: Date?
    var beforeEndAt: Date?
    /// A block this action created (the rest of a partly done item).
    var createdBlockID: UUID?
    /// A completion this action logged (Done for now).
    var completionEventID: UUID?
    /// A status this action started or ended (Pause, Resume).
    var status: StatusChange?
}

/// Extend, Pause / Resume, Done for now and Schedule the rest, for the item in Now.
/// Each returns a `NowActionChange` for its undo token. None of them moves other items: the
/// time they take shows up in the planner, which proposes any moves (P3-B).
@MainActor
struct NowActions {
    static let extendedReason = "Extended"
    static let doneForNowReason = "Done for now"
    static let undoReason = "Undo"

    let store: LocalSwiftDataStore

    /// Adds `minutes` to the end of the block. While you are in it, the extended block counts as
    /// taken time, so what comes next is proposed later.
    /// `fromNow` adds the minutes to now when the block has already ended (Still working, PLAN-019).
    func extend(_ item: TodayTimelineItem, byMinutes minutes: Int, fromNow: Bool = false) throws -> NowActionChange {
        guard minutes > 0, let block = timeBlock(for: item) else { throw NowActionError.notExtendable }
        let before = (block.startAt, block.endAt)
        let base = fromNow ? max(block.endAt, store.clock.now) : block.endAt
        try store.updateTimeBlock(
            block,
            startAt: block.startAt,
            endAt: base.addingTimeInterval(TimeInterval(minutes * 60)),
            reason: Self.extendedReason,
            provenance: nil
        )
        NotificationScheduler.refreshSoon(context: store.context)
        return NowActionChange(blockID: block.id, beforeStartAt: before.0, beforeEndAt: before.1)
    }

    /// Pauses the current item: a Break status against it.
    func pause(_ item: TodayTimelineItem) -> NowActionChange {
        NowActionChange(status: store.startStatus(.onBreak, expectedMinutes: nil, item: item))
    }

    /// The open break, if Now is paused.
    var openBreak: StatusEvent? {
        guard let status = store.currentStatus(), status.kind == .onBreak else { return nil }
        return status
    }

    /// Ends the break. Returns the paused minutes, which the UI offers to add with `extend`, and
    /// the block that was paused (nil for a break set without one), so the offer goes to that
    /// item and not to whatever is current now.
    func resume() -> (change: NowActionChange, pausedMinutes: Int, pausedBlockID: UUID?)? {
        guard let pause = openBreak else { return nil }
        let paused = max(Int(store.clock.now.timeIntervalSince(pause.startedAt) / 60), 0)
        let blockID = pause.timeBlockID
        return (NowActionChange(status: store.endCurrentStatus()), paused, blockID)
    }

    /// Stops the item now and logs it done for the time spent. Returns the minutes that were
    /// left, which the UI offers to schedule with `scheduleRest`.
    func doneForNow(_ item: TodayTimelineItem) throws -> (change: NowActionChange, remainingMinutes: Int) {
        let now = store.clock.now
        guard let block = timeBlock(for: item), block.startAt < now, block.endAt > now else {
            throw NowActionError.notInProgress
        }
        let before = (block.startAt, block.endAt)
        let remaining = Int(block.endAt.timeIntervalSince(now) / 60)
        try store.updateTimeBlock(block, startAt: block.startAt, endAt: now, reason: Self.doneForNowReason, provenance: nil)
        var done = item
        done.endAt = now
        var change = NowActionChange(blockID: block.id, beforeStartAt: before.0, beforeEndAt: before.1)
        // Stopping a paused item ends its break too, so Now doesn't keep offering Resume.
        if let pause = openBreak, pause.timeBlockID == block.id {
            change.status = store.endCurrentStatus()
        }
        if case .completed = store.logActivityCompletion(item: done) {
            change.completionEventID = store.latestActivityEvent(kind: .completed, matching: done)?.id
        }
        return (change, remaining)
    }

    /// Plans the rest of a partly done item as a new block in the first free slot, today or
    /// tomorrow. `nil` when nothing fits.
    func scheduleRest(of item: TodayTimelineItem, minutes: Int) throws -> (change: NowActionChange, startAt: Date)? {
        guard minutes > 0, let block = timeBlock(for: item) else { return nil }
        let deadline = block.planTaskID.flatMap { store.planTask(id: $0)?.deadline }
        let proposals = ProposalCoordinator(repository: store, clock: store.clock)
        guard let start = proposals.slotForRemainder(minutes: minutes, now: store.clock.now, deadline: deadline) else {
            return nil
        }
        let created = try store.createTimeBlock(TimeBlockDraft(
            startAt: start,
            endAt: start.addingTimeInterval(TimeInterval(minutes * 60)),
            kind: block.kind,
            activityID: block.activityID,
            planTaskID: block.planTaskID,
            isLocked: false,
            // A suggested day's meal or workout validates as a routine task with its activity.
            provenance: block.provenance == .routine ? .routine : .manual,
            // The rest of a goal session is still that goal's work, on the same topic (PLAN-006).
            goalID: block.goalID,
            goalTopicID: block.goalTopicID,
            goalSessionKind: block.goalSessionKind
        ))
        NotificationScheduler.refreshSoon(context: store.context)
        return (NowActionChange(createdBlockID: created.id), start)
    }

    func undo(_ change: NowActionChange) {
        if let id = change.createdBlockID, let created = store.timeBlock(id: id) {
            store.softDeleteScheduleRecord(created)
        }
        if let eventID = change.completionEventID {
            store.undoActivityEvent(id: eventID)
        }
        if let id = change.blockID,
           let block = store.timeBlock(id: id),
           let start = change.beforeStartAt,
           let end = change.beforeEndAt {
            do {
                try store.updateTimeBlock(block, startAt: start, endAt: end, reason: Self.undoReason, provenance: nil)
            } catch {
                AnchorLog.persistenceFailure("undo Now action: restore block times", error)
            }
        }
        if let status = change.status {
            store.undoStatusChange(status)
        }
        NotificationScheduler.refreshSoon(context: store.context)
    }

    private func timeBlock(for item: TodayTimelineItem) -> TimeBlock? {
        item.timeBlockID.flatMap { store.timeBlock(id: $0) }
    }
}

enum NowActionError: LocalizedError, Equatable {
    case notExtendable
    case notInProgress

    var errorDescription: String? {
        switch self {
        case .notExtendable: return "This item can't be extended."
        case .notInProgress: return "That works only while an item is in progress."
        }
    }
}

/// A follow-up Today offers after a Now action. Nothing happens unless you tap it (P3-B).
enum NowOffer: Equatable {
    /// After Resume: add the paused time to the item.
    case extend(item: TodayTimelineItem, minutes: Int)
    /// After Done for now: plan the minutes that were left.
    case scheduleRest(item: TodayTimelineItem, minutes: Int)

    var message: String {
        switch self {
        case .extend(let item, let minutes):
            return "Add the \(TodayFormat.duration(minutes: minutes)) you paused to \(item.title)?"
        case .scheduleRest(let item, let minutes):
            return "\(TodayFormat.duration(minutes: minutes)) of \(item.title) left. Plan it for later?"
        }
    }

    var actionTitle: String {
        switch self {
        case .extend: return "Add"
        case .scheduleRest: return "Plan it"
        }
    }
}
