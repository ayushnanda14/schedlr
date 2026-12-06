import Foundation

struct PlannerEngine {
    let calendar: Calendar
    let policy: PlanningPolicy

    init(calendar: Calendar = .current, policy: PlanningPolicy = .default) {
        self.calendar = calendar
        self.policy = policy
    }

    /// - Parameters:
    ///   - blocks: today's planned blocks (movable and immovable).
    ///   - extraOccupancy: other time that is taken (exceptions, hard constraints, padding).
    ///   - tomorrow: tomorrow's blocks and occupancy; deferred items avoid them.
    ///   - tonightBusyUntil: when tonight's last commitment ends, if the caller knows it exactly.
    ///     Otherwise it is read from the immovable blocks that run into the evening.
    func propose(
        now: Date,
        blocks: [PlanningBlock],
        extraOccupancy: [PlanningBlock] = [],
        tomorrow: [PlanningBlock] = [],
        tonightBusyUntil: Date? = nil
    ) -> PlanProposal? {
        let lateEnd = tonightBusyUntil ?? busyUntil(
            tonight: now,
            immovable: blocks.filter(\.isImmovable) + extraOccupancy
        )
        let window = usableWindow(on: now, lateEnd: lateEnd)
        let immovable = blocks.filter(\.isImmovable) + extraOccupancy + sleepBlocks(now: now, lateEnd: lateEnd)
        let movable = blocks.filter { !$0.isImmovable }
        let conflicting = movable.filter { candidate in
            immovable.contains { overlaps($0, candidate) }
        }
        .sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.startAt < rhs.startAt
        }

        guard !conflicting.isEmpty else { return nil }

        let triggerTitle = immovable.first { locked in
            conflicting.contains { overlaps(locked, $0) }
        }?.title

        var occupying = immovable + movable.filter { candidate in
            !conflicting.contains(where: { $0.id == candidate.id })
        }
        let tomorrowWindow = tomorrowWindow(after: now, lateEnd: lateEnd)
        var occupyingTomorrow = tomorrow + blocks
        var changes: [PlanChange] = []
        var unfit: [PlanChange] = []

        for block in conflicting {
            let notBefore = immovable.filter { overlaps($0, block) }.map(\.endAt).max() ?? block.startAt
            if let slot = firstFit(
                duration: block.duration,
                occupying: occupying,
                window: window,
                notBefore: notBefore
            ) {
                let end = slot.addingTimeInterval(block.duration)
                occupying.append(moved(block, to: slot))
                changes.append(change(block, kind: .moved, start: slot, end: end))
            } else if let tomorrowWindow, let slot = firstFit(
                duration: block.duration,
                occupying: occupyingTomorrow,
                window: tomorrowWindow,
                notBefore: tomorrowWindow.start
            ) {
                let end = slot.addingTimeInterval(block.duration)
                occupyingTomorrow.append(moved(block, to: slot))
                changes.append(change(block, kind: .deferred, start: slot, end: end))
            } else {
                unfit.append(change(block, kind: .unfit, start: nil, end: nil))
            }
        }

        guard !changes.isEmpty || !unfit.isEmpty else { return nil }
        return PlanProposal(
            id: UUID(),
            status: .pending,
            reason: ExplanationFormatter.reason(triggerTitle: triggerTitle, changes: changes, unfit: unfit),
            triggerTitle: triggerTitle,
            changes: changes,
            unfit: unfit
        )
    }

    /// The rest of today: from now (or wake time) to tonight's wind-down, later if work runs late.
    func usableWindow(on now: Date, lateEnd: Date? = nil) -> DateInterval {
        let day = policy.sleep.plannableDay(on: now, tonightWorkEndsAt: lateEnd, calendar: calendar)
        return DateInterval(start: max(day.start, now), end: max(day.end, now.addingTimeInterval(60)))
    }

    /// Tomorrow from wake time (after tonight, which late work may move) to tomorrow's wind-down.
    private func tomorrowWindow(after now: Date, lateEnd: Date?) -> DateInterval? {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        let day = policy.sleep.plannableDay(on: tomorrow, lastNightWorkEndedAt: lateEnd, calendar: calendar)
        return day.duration > 0 ? day : nil
    }

    /// Protected sleep that has not passed yet: last night's (until wake) and tonight's.
    private func sleepBlocks(now: Date, lateEnd: Date?) -> [PlanningBlock] {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let nights = [
            policy.sleep.night(of: yesterday, calendar: calendar),
            policy.sleep.night(of: today, workEndsAt: lateEnd, calendar: calendar)
        ]
        return nights.map(\.protected).filter { $0.end > now && $0.duration > 0 }.map { interval in
            PlanningBlock(
                id: UUID(),
                title: "Sleep",
                startAt: interval.start,
                endAt: interval.end,
                isLocked: true,
                kind: .commitment,
                priority: .urgent
            )
        }
    }

    /// The end of the latest commitment that runs past tonight's wind-down. Only evening
    /// commitments count (those starting before bedtime plus the late-shift cap), so an early
    /// flight tomorrow morning doesn't move bedtime.
    func busyUntil(tonight now: Date, immovable: [PlanningBlock]) -> Date? {
        let nominal = policy.sleep.night(of: now, calendar: calendar)
        let latestStart = nominal.bedtime.addingTimeInterval(TimeInterval(policy.sleep.maxLateShiftMinutes * 60))
        return immovable
            .filter { $0.endAt > nominal.windDownStart && $0.startAt < latestStart && $0.endAt <= nominal.wake }
            .map(\.endAt)
            .max()
    }

    private func moved(_ block: PlanningBlock, to start: Date) -> PlanningBlock {
        var copy = block
        copy.startAt = start
        copy.endAt = start.addingTimeInterval(block.duration)
        return copy
    }

    private func change(_ block: PlanningBlock, kind: PlanChangeKind, start: Date?, end: Date?) -> PlanChange {
        PlanChange(
            id: block.id,
            title: block.title,
            kind: kind,
            beforeStartAt: block.startAt,
            beforeEndAt: block.endAt,
            afterStartAt: start,
            afterEndAt: end
        )
    }

    private func firstFit(
        duration: TimeInterval,
        occupying: [PlanningBlock],
        window: DateInterval,
        notBefore: Date
    ) -> Date? {
        let gap = TimeInterval(policy.gapMinutes * 60)
        let needed = duration + gap
        let gaps = freeIntervals(occupying: occupying, window: window)
        let preferred = gaps.filter { $0.end > notBefore }
        for interval in preferred {
            let start = max(interval.start, notBefore)
            if interval.end.timeIntervalSince(start) >= needed {
                return start
            }
        }
        // Nothing fits after the conflict (e.g. the item sat in tonight's sleep): take the latest
        // slot before it, so the item stays as close as possible to where it was planned.
        for interval in gaps.reversed() where interval.duration >= needed {
            return min(interval.end.addingTimeInterval(-needed), max(interval.start, notBefore))
        }
        return nil
    }

    private func freeIntervals(occupying: [PlanningBlock], window: DateInterval) -> [DateInterval] {
        let occupied = occupying
            .compactMap { block -> DateInterval? in
                let start = max(block.startAt, window.start)
                let end = min(block.endAt, window.end)
                guard end > start else { return nil }
                return DateInterval(start: start, end: end)
            }
            .sorted { $0.start < $1.start }

        var gaps: [DateInterval] = []
        var cursor = window.start
        for item in occupied {
            if item.start > cursor {
                gaps.append(DateInterval(start: cursor, end: item.start))
            }
            cursor = max(cursor, item.end)
        }
        if cursor < window.end {
            gaps.append(DateInterval(start: cursor, end: window.end))
        }
        return gaps
    }

    private func overlaps(_ lhs: PlanningBlock, _ rhs: PlanningBlock) -> Bool {
        lhs.startAt < rhs.endAt && lhs.endAt > rhs.startAt
    }
}
