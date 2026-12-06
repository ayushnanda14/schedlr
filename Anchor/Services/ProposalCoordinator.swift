import Foundation

@MainActor
struct ProposalCoordinator {
    let repository: any ScheduleRepository
    let clock: any AnchorClock
    let engine: PlannerEngine
    private let calculator: AvailabilityCalculator

    init(repository: any ScheduleRepository, clock: any AnchorClock) {
        self.repository = repository
        self.clock = clock
        let policy = PlanningPolicy(sleep: repository.sleepPlan())
        self.engine = PlannerEngine(calendar: clock.calendar, policy: policy)
        self.calculator = AvailabilityCalculator(calendar: clock.calendar, policy: policy)
    }

    func makeProposal(now: Date) -> PlanProposal? {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: end) ?? end
        let today = inputs(in: DateInterval(start: start, end: end))
        let tomorrow = inputs(in: DateInterval(start: end, end: dayAfter))

        let occupancy = calculator.occupancyBlocks(now: now, exceptions: today.exceptions, constraints: today.constraints + today.statuses)
            + calculator.paddedImmovable(today.padded)
        let tomorrowOccupancy = tomorrow.blocks
            + tomorrow.exceptions
            + tomorrow.constraints
            + tomorrow.statuses
            + calculator.paddedImmovable(tomorrow.padded)
        // Unpadded, so late work moves bedtime by the real end time, not the end plus the gap.
        let tonightBusyUntil = engine.busyUntil(
            tonight: now,
            immovable: today.blocks.filter(\.isImmovable) + today.exceptions + today.constraints + today.statuses
        )
        return engine.propose(
            now: now,
            blocks: today.blocks,
            extraOccupancy: occupancy,
            tomorrow: tomorrowOccupancy,
            tonightBusyUntil: tonightBusyUntil,
            history: history(for: today.blocks.filter { !$0.isImmovable }, since: start)
        )
    }

    /// Tonight's protected sleep, moved later if commitments or statuses run late (shown in
    /// Today's Later list).
    func tonight(now: Date) -> SleepWindow {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let today = inputs(in: DateInterval(start: start, end: end))
        let lateEnd = engine.busyUntil(
            tonight: now,
            immovable: today.blocks.filter(\.isImmovable) + today.exceptions + today.constraints + today.statuses
        )
        return engine.policy.sleep.night(of: now, workEndsAt: lateEnd, calendar: calendar)
    }

    /// Where the rest of a partly done item could go: the first free slot after now, today or
    /// tomorrow, around everything planned (PLAN-005 step 6).
    /// The rest of a partly done item starts at least this long after you stop: "for later",
    /// not straight back into it.
    static let remainderGapMinutes = 30

    func slotForRemainder(minutes: Int, now: Date, deadline: Date? = nil) -> Date? {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: end) ?? end
        let today = inputs(in: DateInterval(start: start, end: end))
        let tomorrow = inputs(in: DateInterval(start: end, end: dayAfter))
        let busyToday = today.blocks + today.exceptions + today.constraints + today.statuses
            + calculator.paddedImmovable(today.padded)
        let busyTomorrow = tomorrow.blocks + tomorrow.exceptions + tomorrow.constraints + tomorrow.statuses
            + calculator.paddedImmovable(tomorrow.padded)
        return engine.freeSlot(
            duration: TimeInterval(minutes * 60),
            now: now,
            occupying: busyToday,
            tomorrow: busyTomorrow,
            tonightBusyUntil: engine.busyUntil(
                tonight: now,
                immovable: today.blocks.filter(\.isImmovable) + today.exceptions + today.constraints + today.statuses
            ),
            deadline: deadline,
            notBefore: now.addingTimeInterval(TimeInterval(Self.remainderGapMinutes * 60))
        )
    }

    /// Reasons `apply` records; a change event with one of them is a move by an accepted proposal.
    static let acceptedReason = "Accepted proposal"
    static let deferredReason = "Deferred by proposal"
    private static let proposalReasons: Set<String> = [acceptedReason, deferredReason]

    private func history(for movable: [PlanningBlock], since dayStart: Date) -> PlanningHistory {
        var movedAt: [UUID: Date] = [:]
        for block in movable {
            let moves = repository.fetchScheduleChanges(for: block.id).filter {
                $0.createdAt >= dayStart && Self.proposalReasons.contains($0.reason ?? "")
            }
            if let last = moves.map(\.createdAt).max() {
                movedAt[block.id] = last
            }
        }
        return PlanningHistory(movedAt: movedAt, sleepChangedAt: repository.sleepScheduleChangedAt())
    }

    func currentPressure(now: Date) -> SchedulePressure {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayInterval = DateInterval(start: start, end: end)
        let tasks = repository.fetchPlanTasks(includeClosed: false)
        let scheduledIDs = Set(repository.fetchTimeBlocks(overlapping: dayInterval).compactMap(\.planTaskID))
        let unscheduled = tasks.filter { !scheduledIDs.contains($0.id) }
        let today = inputs(in: dayInterval)
        let occupancy = calculator.occupancyBlocks(now: now, exceptions: today.exceptions, constraints: today.constraints + today.statuses)
            + calculator.paddedImmovable(today.padded)
        return calculator.pressure(
            now: now,
            blocks: today.blocks,
            unscheduledFlexibleMinutes: unscheduled.reduce(0) { $0 + $1.estimatedDurationMinutes },
            unscheduledFlexibleCount: unscheduled.count,
            extraOccupancy: occupancy
        )
    }

    /// A block you are in the middle of and chose to extend is taken time: what comes after it
    /// moves, not it (PLAN-005 step 6, Extend). Only while its latest change is that extension,
    /// so undoing it (or moving the block since) makes it movable again.
    private func isExtendedInProgress(_ block: TimeBlock, now: Date) -> Bool {
        guard block.startAt <= now, block.endAt > now else { return false }
        let latest = repository.fetchScheduleChanges(for: block.id).max { $0.createdAt < $1.createdAt }
        return latest?.reason == NowActions.extendedReason
    }

    private struct DayInputs {
        var blocks: [PlanningBlock]
        var exceptions: [PlanningBlock]
        var constraints: [PlanningBlock]
        var statuses: [PlanningBlock]

        /// Taken time that gets the gap after it, like a fixed commitment.
        var padded: [PlanningBlock] { blocks.filter(\.isImmovable) + exceptions + statuses }
    }

    private func inputs(in interval: DateInterval) -> DayInputs {
        let activities = Dictionary(
            repository.fetchActivities().map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let tasks = Dictionary(
            repository.fetchPlanTasks(includeClosed: false).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let now = clock.now
        let statusEvents = repository.fetchStatuses(overlapping: interval)
        // A block you are doing, per an open status that continues it, isn't proposed to move.
        let continuedBlockIDs = Set(statusEvents.compactMap { status -> UUID? in
            guard status.endedAt == nil, status.kind.continuesCurrentItem else { return nil }
            return status.timeBlockID
        })
        let blocks = repository.fetchTimeBlocks(overlapping: interval).map { block in
            let title: String
            let priority: PlanTaskPriority
            var deadline: Date?
            if let activityID = block.activityID, let activity = activities[activityID] {
                title = activity.title
                priority = .normal
            } else if let taskID = block.planTaskID, let task = tasks[taskID] {
                title = task.title
                priority = task.priority
                deadline = task.deadline
            } else {
                title = block.kind == .commitment ? "Commitment" : "Task"
                priority = .normal
            }
            return PlanningBlock(
                id: block.id,
                title: title,
                startAt: block.startAt,
                endAt: block.endAt,
                isLocked: block.isLocked || block.kind == .commitment || continuedBlockIDs.contains(block.id)
                    || isExtendedInProgress(block, now: now),
                kind: block.kind,
                priority: priority,
                changedAt: block.updatedAt,
                deadline: deadline
            )
        }
        let exceptions = repository.fetchExceptions(overlapping: interval).map {
            PlanningBlock(id: $0.id, title: $0.title, startAt: $0.startAt, endAt: $0.endAt, isLocked: true, kind: .commitment, priority: .urgent, changedAt: $0.updatedAt)
        }
        let constraints = repository.fetchConstraints(overlapping: interval).filter(\.isHard).map {
            PlanningBlock(id: $0.id, title: $0.title, startAt: $0.startAt, endAt: $0.endAt, isLocked: true, kind: .commitment, priority: .urgent, changedAt: $0.updatedAt)
        }
        // A status that occupies time is busy until it ends, or until its estimate while open,
        // like a day exception (PLAN-005 step 5).
        let statuses = statusEvents.compactMap { status -> PlanningBlock? in
            guard let busy = status.busyInterval(now: clock.now) else { return nil }
            return PlanningBlock(
                id: status.id,
                title: status.title,
                startAt: busy.start,
                endAt: busy.end,
                isLocked: true,
                kind: .commitment,
                priority: .urgent,
                changedAt: status.updatedAt
            )
        }
        return DayInputs(blocks: blocks, exceptions: exceptions, constraints: constraints, statuses: statuses)
    }

    func apply(_ proposal: PlanProposal) throws -> PlanProposal {
        for change in proposal.changes {
            guard let block = repository.timeBlock(id: change.id),
                  let start = change.afterStartAt,
                  let end = change.afterEndAt else { continue }
            try repository.updateTimeBlock(
                block,
                startAt: start,
                endAt: end,
                reason: change.kind == .deferred ? Self.deferredReason : Self.acceptedReason,
                provenance: .acceptedProposal
            )
        }
        var applied = proposal
        applied.status = .accepted
        return applied
    }

    func undo(_ proposal: PlanProposal) throws -> PlanProposal {
        for change in proposal.changes {
            guard let block = repository.timeBlock(id: change.id) else { continue }
            try repository.updateTimeBlock(
                block,
                startAt: change.beforeStartAt,
                endAt: change.beforeEndAt,
                reason: "Undo proposal",
                provenance: .manual
            )
        }
        var undone = proposal
        undone.status = .undone
        return undone
    }
}
