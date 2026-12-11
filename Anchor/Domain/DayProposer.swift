import Foundation

/// One row of a suggested day (PLAN-019 P19-F). Nothing is written until you accept.
struct ProposedDayRow: Equatable, Identifiable {
    enum Role: Equatable {
        case work
        case meal
        case workout
        /// A goal session, created exactly like an accepted goal offer.
        case goal(ProposedGoalSession)
    }

    var id: String
    var title: String
    var startAt: Date
    var endAt: Date
    var role: Role

    var interval: DateInterval { DateInterval(start: startAt, end: endAt) }
}

struct DayProposal: Equatable, Identifiable {
    var id: [String] { rows.map(\.id) }

    /// In time order.
    var rows: [ProposedDayRow]
    /// Titles of what found no room, named on the card.
    var didntFit: [String]
    /// Tonight's wind-down, shown as an info row; never a block.
    var windDown: Date?
}

/// Today's workout as the proposer needs it: a workout day per the split, and the reminder time.
struct ProposedWorkout: Equatable {
    var title: String
    /// Minutes after midnight (the workout reminder time).
    var startMinute: Int
}

struct DayProposalInputs {
    var now: Date
    var mode: AppMode
    /// Today's usual day; nil before you set one up.
    var usualDay: UsualDay?
    /// What can be planned: this morning's wake to tonight's wind-down.
    var window: DateInterval
    /// Taken time today: blocks, day exceptions, hard constraints, open statuses.
    var occupied: [DateInterval]
    /// Nil on a rest day.
    var workout: ProposedWorkout?
    /// One request per goal today's goal offer would plan (one session each).
    var goals: [GoalPlanningRequest]
}

/// Suggests today's plan from your usual day (PLAN-019 P19-F). Pure.
///
/// Rules: Lunch (30 min) and Dinner (45 min) at their times; Work around them and anything
/// already taken; the workout (45 min) at its reminder time, else the first free time after
/// work; then one session per goal via `GoalPlanner`. Never before `now`, never over taken time
/// or sleep. What doesn't fit is named, never forced in.
struct DayProposer {
    static let lunchMinutes = 30
    static let dinnerMinutes = 45
    static let workoutMinutes = 45
    /// Work left shorter than this around other things isn't suggested.
    static let shortestWorkMinutes = 15

    let calendar: Calendar

    func propose(_ inputs: DayProposalInputs) -> DayProposal? {
        guard inputs.mode != .away, let usual = inputs.usualDay else { return nil }
        let day = calendar.startOfDay(for: inputs.window.start)
        let start = max(inputs.window.start, roundedUp(inputs.now))
        let area = DateInterval(start: start, end: max(start, inputs.window.end))
        var taken = inputs.occupied
        var rows: [ProposedDayRow] = []
        var didntFit: [String] = []
        let at = { (minute: Int) in self.calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) ?? day }

        func isFree(_ slot: DateInterval) -> Bool {
            slot.start >= area.start && slot.end <= area.end && !taken.contains { $0.start < slot.end && $0.end > slot.start }
        }
        func add(_ id: String, _ title: String, _ slot: DateInterval, _ role: ProposedDayRow.Role) {
            rows.append(ProposedDayRow(id: id, title: title, startAt: slot.start, endAt: slot.end, role: role))
            taken.append(slot)
        }
        // A fixed-time item: placed if free, otherwise named. Once it has started it isn't
        // suggested, but work still leaves its time alone.
        func fixed(_ id: String, _ title: String, _ slot: DateInterval, _ role: ProposedDayRow.Role) {
            guard slot.start >= area.start else {
                if slot.end > area.start { taken.append(slot) }
                return
            }
            if isFree(slot) { add(id, title, slot, role) } else { didntFit.append(title) }
        }

        let work = usual.isWorkDay && usual.workEndMinute > usual.workStartMinute
            ? DateInterval(start: at(usual.workStartMinute), end: at(usual.workEndMinute)) : nil
        let lunch = DateInterval(start: at(usual.lunchMinute), duration: TimeInterval(Self.lunchMinutes * 60))
        fixed("lunch", "Lunch", lunch, .meal)
        fixed("dinner", "Dinner", DateInterval(start: at(usual.dinnerMinute), duration: TimeInterval(Self.dinnerMinutes * 60)), .meal)

        if let work, work.end > area.start {
            let from = max(work.start, area.start)
            let pieces = free(in: DateInterval(start: from, end: max(from, min(work.end, area.end))), excluding: taken)
                .filter { $0.duration >= TimeInterval(Self.shortestWorkMinutes * 60) }
            if pieces.isEmpty {
                didntFit.append("Work")
            } else if work.end > area.end {
                // Work past wind-down is cut there, and the card says so.
                didntFit.append("the end of Work")
            }
            for (index, piece) in pieces.enumerated() { add("work.\(index)", "Work", piece, .work) }
        }

        if usual.includesWorkout, let workout = inputs.workout {
            let duration = TimeInterval(Self.workoutMinutes * 60)
            let preferred = DateInterval(start: at(workout.startMinute), duration: duration)
            let from = max(area.start, work?.end ?? area.start)
            let afterWork = DateInterval(start: from, end: max(from, area.end))
            if isFree(preferred) {
                add("workout", workout.title, preferred, .workout)
            } else if let slot = free(in: afterWork, excluding: taken).lazy
                        .map({ DateInterval(start: self.roundedUp($0.start), end: $0.end) })
                        .first(where: { $0.duration >= duration }) {
                add("workout", workout.title, DateInterval(start: slot.start, duration: duration), .workout)
            } else {
                didntFit.append(workout.title)
            }
        }

        if usual.includesGoalSessions, !inputs.goals.isEmpty {
            // No gap, as the rest of the suggested day: Dinner then a session straight after.
            let plan = GoalPlanner(calendar: calendar, gapMinutes: 0)
                .plan(goals: inputs.goals, days: [GoalPlanningDay(day: day, window: area, occupied: taken)])
            for session in plan.sessions {
                add("goal.\(session.goalID.uuidString)", session.title, DateInterval(start: session.startAt, end: session.endAt), .goal(session))
            }
            didntFit += inputs.goals.filter { plan.unfit[$0.goalID] != nil }.map(\.title)
        }

        return DayProposal(
            rows: rows.sorted { $0.startAt < $1.startAt },
            didntFit: didntFit,
            windDown: usual.includesWindDown ? inputs.window.end : nil
        )
    }

    /// Rows may start at most this long before now: the card's rows age while it is open.
    static let pastToleranceMinutes = 5

    /// Why `rows` can't be added at `now`: a row already past its start, outside `window`
    /// (in sleep or past wind-down), or overlapping. Nil when they can.
    static func refusal(of rows: [ProposedDayRow], now: Date, window: DateInterval, occupied: [DateInterval]) -> String? {
        let earliest = now.addingTimeInterval(TimeInterval(-pastToleranceMinutes * 60))
        if let row = rows.first(where: { $0.startAt < earliest }) { return "\(row.title) starts before now." }
        if let row = rows.first(where: { $0.startAt < window.start || $0.endAt > window.end }) {
            return "\(row.title) runs into your sleep."
        }
        return overlap(in: rows, occupied: occupied)
    }

    /// The first overlap among `rows` or with `occupied`, as "Lunch overlaps Work.", or nil.
    static func overlap(in rows: [ProposedDayRow], occupied: [DateInterval]) -> String? {
        let sorted = rows.sorted { $0.startAt < $1.startAt }
        for (index, row) in sorted.enumerated() {
            if let other = sorted[(index + 1)...].first(where: { $0.startAt < row.endAt }) {
                return "\(other.title) overlaps \(row.title)."
            }
            if occupied.contains(where: { $0.start < row.endAt && $0.end > row.startAt }) {
                return "\(row.title) overlaps something already planned."
            }
        }
        return nil
    }

    private func free(in area: DateInterval, excluding taken: [DateInterval]) -> [DateInterval] {
        var gaps: [DateInterval] = []
        var cursor = area.start
        for item in taken.sorted(by: { $0.start < $1.start }) where item.end > area.start && item.start < area.end {
            if item.start > cursor { gaps.append(DateInterval(start: cursor, end: item.start)) }
            cursor = max(cursor, item.end)
        }
        if cursor < area.end { gaps.append(DateInterval(start: cursor, end: area.end)) }
        return gaps
    }

    private func roundedUp(_ date: Date) -> Date {
        let step = 5.0 * 60
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
    }
}

/// Which card the top of Today shows for the suggested day (PLAN-019 gallery 7), if any: in the
/// morning only (wake until the day's work ends, or until 18:00 on a day off), not Away, not
/// once accepted, and not after Not today.
enum SuggestedDayCard: Equatable {
    case setUp
    case proposal

    static let dayOffEndMinute = 18 * 60

    static func card(
        now: Date,
        wake: Date,
        usualDay: UsualDay?,
        hasUsualDays: Bool,
        isAway: Bool,
        hasRoutineBlocks: Bool,
        dismissedDay: String,
        calendar: Calendar
    ) -> SuggestedDayCard? {
        guard !isAway, !hasRoutineBlocks, now >= wake,
              dismissedDay != MorningSectionRule.dayKey(now, calendar: calendar) else { return nil }
        let endMinute = usualDay.map { $0.isWorkDay ? $0.workEndMinute : dayOffEndMinute } ?? dayOffEndMinute
        let end = calendar.date(bySettingHour: endMinute / 60, minute: endMinute % 60, second: 0, of: now) ?? now
        guard now < end else { return nil }
        return hasUsualDays ? .proposal : .setUp
    }
}
