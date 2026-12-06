import Foundation

/// One goal's needs for the rest of the week, as the coordinator read them from the store.
struct GoalPlanningRequest: Equatable, Sendable {
    var goalID: UUID
    var title: String
    var kind: GoalKind
    var sessionMinutes: Int
    /// Sessions still to plan this week (`GoalWeekProgress.sessionsToPlan`).
    var sessionsToPlan: Int
    var preferredTime: GoalPreferredTime
    /// A set start time (minutes after midnight), tried first on each day.
    var preferredStartMinute: Int? = nil
    /// Calendar weekdays allowed (1 = Sunday … 7 = Saturday); empty means any day.
    var fixedWeekdays: Set<Int>
    /// Start of each day that already holds a session of this goal, done or planned.
    var daysWithSession: Set<Date>
    /// Topic and kind for each session to plan, in order; sessions past the end get no topic.
    var topics: [GoalTopicAssignment]
}

struct GoalTopicAssignment: Equatable, Sendable {
    var topicID: UUID
    var kind: GoalSessionKind
}

/// A day that can take goal sessions: its plannable window (wake to wind-down, from now for
/// today) and the time already taken in it.
struct GoalPlanningDay: Equatable, Sendable {
    var day: Date
    var window: DateInterval
    var occupied: [DateInterval]
}

struct ProposedGoalSession: Equatable, Sendable, Identifiable {
    var id: UUID
    var goalID: UUID
    var title: String
    var startAt: Date
    var endAt: Date
    var kind: GoalSessionKind
    var topicID: UUID?
}

struct GoalWeekPlan: Equatable, Sendable {
    var sessions: [ProposedGoalSession]
    /// Sessions that found no room this week, per goal. Reported, never forced in.
    var unfit: [UUID: Int]

    var isEmpty: Bool { sessions.isEmpty && unfit.isEmpty }
}

/// Spreads goal sessions over the rest of the week (PLAN-006 step 3, P4-B/P4-D). Pure: it only
/// proposes; nothing is written until you accept.
///
/// Rules:
/// - Days are spread out: each session goes to the allowed day farthest from the goal's other
///   sessions this week (ties to the earliest). One session per goal per day, unless the target
///   needs more than the days left can give one at a time.
/// - Within a day, the preferred time of day first, then any free time.
/// - Never inside protected sleep (outside the day's window) or taken time, with the policy's
///   gap on both sides of anything taken. Starts are rounded up to 5 minutes.
/// - What doesn't fit is reported in `unfit`; a day is never overfilled.
struct GoalPlanner {
    let calendar: Calendar
    let gapMinutes: Int

    init(calendar: Calendar, gapMinutes: Int = BufferPolicy.default.minimumGapMinutes) {
        self.calendar = calendar
        self.gapMinutes = gapMinutes
    }

    func plan(goals: [GoalPlanningRequest], days: [GoalPlanningDay]) -> GoalWeekPlan {
        var taken: [Date: [DateInterval]] = [:]
        for day in days {
            taken[calendar.startOfDay(for: day.day), default: []] += day.occupied
        }
        var sessions: [ProposedGoalSession] = []
        var unfit: [UUID: Int] = [:]

        for goal in goals where goal.sessionsToPlan > 0 && goal.sessionMinutes > 0 {
            let eligible = days.filter { day in
                goal.fixedWeekdays.isEmpty || goal.fixedWeekdays.contains(calendar.component(.weekday, from: day.day))
            }
            var sessionDays = goal.daysWithSession
            var remaining = goal.sessionsToPlan
            var placed: [DateInterval] = []

            func place(on day: GoalPlanningDay) -> Bool {
                let key = calendar.startOfDay(for: day.day)
                guard let slot = slot(
                    minutes: goal.sessionMinutes,
                    in: day,
                    taken: taken[key] ?? [],
                    preferred: goal.preferredTime,
                    startMinute: goal.preferredStartMinute
                ) else {
                    return false
                }
                placed.append(slot)
                taken[key, default: []].append(slot)
                sessionDays.insert(key)
                remaining -= 1
                return true
            }

            // Pass 1: one session per day, spread out.
            var candidates = eligible.filter { !sessionDays.contains(calendar.startOfDay(for: $0.day)) }
            while remaining > 0, let next = farthest(from: sessionDays, among: candidates) {
                candidates.removeAll { $0.day == next.day }
                _ = place(on: next)
            }
            // Pass 2: the target needs more than one a day can give; double up, earliest first.
            var extra = eligible
            while remaining > 0, !extra.isEmpty {
                let day = extra.removeFirst()
                if place(on: day) { extra.append(day) }
            }
            // Topics go to the sessions in time order, so the most overdue revision comes first.
            for (index, slot) in placed.sorted(by: { $0.start < $1.start }).enumerated() {
                let assignment = index < goal.topics.count ? goal.topics[index] : nil
                sessions.append(ProposedGoalSession(
                    id: UUID(),
                    goalID: goal.goalID,
                    title: goal.title,
                    startAt: slot.start,
                    endAt: slot.end,
                    kind: assignment?.kind ?? goal.kind.defaultSessionKind,
                    topicID: assignment?.topicID
                ))
            }
            if remaining > 0 { unfit[goal.goalID] = remaining }
        }
        return GoalWeekPlan(sessions: sessions.sorted { $0.startAt < $1.startAt }, unfit: unfit)
    }

    /// The candidate day farthest (in days) from the nearest day that already has a session;
    /// ties go to the earliest day. With no sessions yet, the earliest day.
    private func farthest(from sessionDays: Set<Date>, among candidates: [GoalPlanningDay]) -> GoalPlanningDay? {
        guard !sessionDays.isEmpty else { return candidates.min { $0.day < $1.day } }
        func distance(_ day: GoalPlanningDay) -> Int {
            let start = calendar.startOfDay(for: day.day)
            return sessionDays.map { abs(calendar.dateComponents([.day], from: $0, to: start).day ?? 0) }.min() ?? 0
        }
        return candidates.max { lhs, rhs in
            let (l, r) = (distance(lhs), distance(rhs))
            return l != r ? l < r : lhs.day > rhs.day
        }
    }

    /// The set start time if it's free; else the earliest free slot in the preferred part of the
    /// day; else anywhere in the window.
    private func slot(
        minutes: Int,
        in day: GoalPlanningDay,
        taken: [DateInterval],
        preferred: GoalPreferredTime,
        startMinute: Int?
    ) -> DateInterval? {
        let duration = TimeInterval(minutes * 60)
        let gap = TimeInterval(gapMinutes * 60)
        let padded = taken.map { DateInterval(start: $0.start.addingTimeInterval(-gap), end: $0.end.addingTimeInterval(gap)) }
        if let startMinute,
           let start = calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: day.day) {
            let candidate = DateInterval(start: start, duration: duration)
            let inWindow = candidate.start >= day.window.start && candidate.end <= day.window.end
            if inWindow && !padded.contains(where: { $0.start < candidate.end && $0.end > candidate.start }) {
                return candidate
            }
        }
        var areas: [DateInterval] = []
        if let part = preferred.interval(within: day.window, day: day.day, calendar: calendar) { areas.append(part) }
        if preferred != .any { areas.append(day.window) }
        for area in areas {
            for free in freeIntervals(in: area, excluding: padded) {
                let start = roundedUp(free.start)
                if start.addingTimeInterval(duration) <= free.end {
                    return DateInterval(start: start, duration: duration)
                }
            }
        }
        return nil
    }

    private func freeIntervals(in area: DateInterval, excluding taken: [DateInterval]) -> [DateInterval] {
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
        let seconds = date.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: (seconds / step).rounded(.up) * step)
    }
}
