import Foundation

struct AvailabilityCalculator {
    let calendar: Calendar
    let policy: PlanningPolicy

    init(calendar: Calendar = .current, policy: PlanningPolicy = .default) {
        self.calendar = calendar
        self.policy = policy
    }

    /// The rest of today that can be planned: from now (or wake time) to tonight's wind-down.
    func window(on now: Date) -> DateInterval {
        let day = policy.sleep.plannableDay(on: now, calendar: calendar)
        return DateInterval(start: max(day.start, now), end: max(day.end, now.addingTimeInterval(60)))
    }

    func occupancyBlocks(
        now: Date,
        exceptions: [PlanningBlock],
        constraints: [PlanningBlock]
    ) -> [PlanningBlock] {
        let window = window(on: now)
        let sources = exceptions.map { block -> PlanningBlock in
            var titled = block
            titled.title = "Exception · \(block.title)"
            return titled
        } + constraints
        // Clipped copies keep the source's id and change time, so the stability rules can tell
        // whether this trigger changed since an item last moved.
        return sources.compactMap { block in
            let clipped = clip(DateInterval(start: block.startAt, end: block.endAt), to: window)
            guard clipped.duration > 0 else { return nil }
            var copy = block
            copy.startAt = clipped.start
            copy.endAt = clipped.end
            copy.isLocked = true
            copy.kind = .commitment
            copy.priority = .urgent
            return copy
        }
    }

    func paddedImmovable(_ blocks: [PlanningBlock]) -> [PlanningBlock] {
        let padding = TimeInterval(policy.buffer.minimumGapMinutes * 60)
        return blocks.map { block in
            var padded = block
            padded.endAt = block.endAt.addingTimeInterval(padding)
            return padded
        }
    }

    func pressure(
        now: Date,
        blocks: [PlanningBlock],
        unscheduledFlexibleMinutes: Int,
        unscheduledFlexibleCount: Int,
        extraOccupancy: [PlanningBlock]
    ) -> SchedulePressure {
        let window = window(on: now)
        let immovable = blocks.filter(\.isImmovable)
        let movable = blocks.filter { !$0.isImmovable }
        let hard = Self.merge(
            (immovable + extraOccupancy).map { clip(DateInterval(start: $0.startAt, end: $0.endAt), to: window) }
        )
        let windowMinutes = max(Int(window.duration / 60), 0)
        let hardMinutes = Self.minutes(hard)
        let usable = max(windowMinutes - hardMinutes, 0)
        let fixed = Self.minutes(immovable.map { clip(DateInterval(start: $0.startAt, end: $0.endAt), to: window) })
        let locked = Self.minutes(
            blocks.filter(\.isLocked).map { clip(DateInterval(start: $0.startAt, end: $0.endAt), to: window) }
        )
        let flexibleScheduled = Self.minutes(
            movable.map { clip(DateInterval(start: $0.startAt, end: $0.endAt), to: window) }
        )
        let flexiblePlanned = flexibleScheduled + max(unscheduledFlexibleMinutes, 0)
        let flexibleCount = movable.count + max(unscheduledFlexibleCount, 0)
        let bufferMinutes = policy.buffer.minimumGapMinutes + policy.sleep.windDownMinutes
        let remaining = usable - flexiblePlanned

        let state: SchedulePressureState
        if flexiblePlanned > usable {
            state = .oversubscribed
        } else if remaining < bufferMinutes, flexiblePlanned > 0 {
            state = .tight
        } else {
            state = .feasible
        }

        return SchedulePressure(
            fixedMinutes: fixed,
            lockedMinutes: locked,
            flexiblePlannedMinutes: flexiblePlanned,
            usableMinutes: usable,
            protectedBufferMinutes: bufferMinutes,
            flexibleItemCount: flexibleCount,
            state: state
        )
    }

    func clip(_ interval: DateInterval, to window: DateInterval) -> DateInterval {
        let start = max(interval.start, window.start)
        let end = min(interval.end, window.end)
        if end <= start {
            return DateInterval(start: start, duration: 0)
        }
        return DateInterval(start: start, end: end)
    }

    static func merge(_ intervals: [DateInterval]) -> [DateInterval] {
        let sorted = intervals.filter { $0.duration > 0 }.sorted { $0.start < $1.start }
        var result: [DateInterval] = []
        for interval in sorted {
            if let last = result.last, last.end >= interval.start {
                result[result.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                result.append(interval)
            }
        }
        return result
    }

    static func minutes(_ intervals: [DateInterval]) -> Int {
        Int(merge(intervals).reduce(0) { $0 + $1.duration } / 60)
    }
}
