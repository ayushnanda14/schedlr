import Foundation

// PLAN-008: execution intelligence. Plain facts about planned versus lived days, and the four
// deterministic patterns built from them. Nothing here reads the store or changes anything.

/// One goal session block, as it was planned and lived.
struct GoalSessionFact: Equatable, Sendable {
    var goalID: UUID
    var goalTitle: String
    var goalSessionMinutes: Int
    var goalPreferredTime: GoalPreferredTime
    var startAt: Date
    /// The block's end now, after any Add time.
    var endAt: Date
    /// Minutes added with Add time.
    var extendedMinutes: Int = 0
    /// When you marked it done, if you did.
    var completedAt: Date? = nil
}

/// An exercise block in the late afternoon or evening.
struct EveningWorkoutFact: Equatable, Sendable {
    var startAt: Date
    var endAt: Date
    var isDone: Bool
    /// A Working, Meeting or Running late status, or a "work ran late" exception, covered its start.
    var lateWork: Bool
}

struct FitnessGoalFact: Equatable, Sendable {
    var goalID: UUID
    var title: String
    var preferredTime: GoalPreferredTime
}

/// One delivered reminder and whether anything followed it.
struct ReminderFact: Equatable, Sendable {
    var kind: NotificationKind
    var deliveredAt: Date
    /// You responded to it, or did the thing, within `SuggestionPolicy.reminderResponseMinutes`.
    var answered: Bool
}

struct ExecutionFacts: Equatable, Sendable {
    var goalSessions: [GoalSessionFact] = []
    var eveningWorkouts: [EveningWorkoutFact] = []
    var fitnessGoal: FitnessGoalFact? = nil
    var reminders: [ReminderFact] = []
    /// Reminder types that are currently on; only those can be suggested off.
    var remindersOn: Set<NotificationKind> = []

    static let empty = ExecutionFacts()
}

extension ObservationEngine {
    func executionObservations(_ facts: ExecutionFacts, now: Date) -> [RoutineObservation] {
        // The Fitness goal's time follows the workout patterns (this one and morning gym), so
        // the two never propose opposite times for it.
        let fitnessID = facts.fitnessGoal?.goalID
        // Every candidate, best first within each pattern: a goal or reminder type you already
        // answered is skipped later, so the next one can still be suggested (your decision).
        return sessionOverrunCandidates(facts.goalSessions, now: now)
            + timeOfDayFitCandidates(facts.goalSessions.filter { $0.goalID != fitnessID }, now: now)
            + [workoutAfterLateWork(facts.eveningWorkouts, fitness: facts.fitnessGoal, now: now)].compactMap { $0 }
            + ignoredRemindersCandidates(facts.reminders, on: facts.remindersOn, now: now)
    }

    // MARK: - Sessions running over

    /// Completed sessions of one goal that repeatedly needed more time than planned.
    func sessionOverrun(_ sessions: [GoalSessionFact], now: Date) -> RoutineObservation? {
        sessionOverrunCandidates(sessions, now: now).first
    }

    /// One observation per goal that qualifies, clearest first.
    func sessionOverrunCandidates(_ sessions: [GoalSessionFact], now: Date) -> [RoutineObservation] {
        let start = lookbackStart(now: now, days: SuggestionPolicy.lookbackDays)
        let completed = sessions.filter { $0.completedAt != nil && $0.startAt >= start && $0.startAt <= now }
        var found: [(observation: RoutineObservation, ratio: Double, supporting: Int)] = []
        for (_, group) in Dictionary(grouping: completed, by: \.goalID) {
            guard let first = group.first, group.count >= SuggestionPolicy.minGoalSessions,
                  isFresh(group.map(\.startAt), now: now) else { continue }
            let overruns = group.map(overrunMinutes)
            let over = overruns.filter { $0 >= SuggestionPolicy.overrunMinutes }.sorted()
            let supporting = over.count
            let sample = group.count
            guard supporting >= 3, supporting * 4 >= sample * 3 else { continue }
            let typical = over[over.count / 2]
            let current = first.goalSessionMinutes
            let cap = min(SuggestionPolicy.maxSessionMinutes, current * 2)
            let proposed = min(cap, roundedUpToQuarterHour(current + typical))
            guard proposed > current else { continue }

            let contrary = sample - supporting
            let confidence: ConfidenceBand
            if sample >= 6, contrary == 0 {
                confidence = .high
            } else if sample >= 5 || contrary == 0 {
                confidence = .moderate
            } else {
                confidence = .low
            }
            let observation = RoutineObservation(
                kind: .sessionOverrun,
                evidence: evidence(supporting: supporting, contrary: contrary, sample: sample,
                                   dates: group.map(\.startAt), windowDays: SuggestionPolicy.lookbackDays),
                confidence: confidence,
                reason: SuggestionCopy.overrunReason(goal: first.goalTitle, supporting: supporting,
                                                     sample: sample, typicalMinutes: typical),
                confidenceCopy: SuggestionCopy.sessionsConfidence(supporting: supporting, sample: sample, weeks: 2),
                subject: .goalSessionMinutes(goalID: first.goalID, goalTitle: first.goalTitle, from: current, to: proposed)
            )
            found.append((observation, Double(supporting) / Double(sample), supporting))
        }
        return found
            .sorted { ($0.ratio, $0.supporting, $0.observation.reason) > ($1.ratio, $1.supporting, $1.observation.reason) }
            .map(\.observation)
    }

    /// Add time, plus a Done tapped well after the (extended) end. A Done hours later is
    /// probably logged late, so it doesn't count.
    func overrunMinutes(_ session: GoalSessionFact) -> Int {
        var minutes = max(0, session.extendedMinutes)
        if let done = session.completedAt {
            let late = Int(done.timeIntervalSince(session.endAt) / 60)
            if late >= SuggestionPolicy.overrunMinutes, late <= SuggestionPolicy.maxLateDoneMinutes {
                minutes += late
            }
        }
        return minutes
    }

    // MARK: - Best time of day

    /// One goal's sessions get done far more often in one part of the day than in another.
    func timeOfDayFit(_ sessions: [GoalSessionFact], now: Date) -> RoutineObservation? {
        timeOfDayFitCandidates(sessions, now: now).first
    }

    /// One observation per goal that qualifies, widest gap first.
    func timeOfDayFitCandidates(_ sessions: [GoalSessionFact], now: Date) -> [RoutineObservation] {
        let window = SuggestionPolicy.timeOfDayLookbackDays
        let start = lookbackStart(now: now, days: window)
        // Only sessions whose time has passed: an upcoming one isn't missed yet.
        let past = sessions.filter { $0.startAt >= start && $0.endAt <= now }
        var found: [(observation: RoutineObservation, gap: Double)] = []
        for (_, group) in Dictionary(grouping: past, by: \.goalID) {
            guard let first = group.first, isFresh(group.map(\.startAt), now: now) else { continue }
            var buckets: [GoalPreferredTime: (count: Int, done: Int)] = [:]
            for session in group {
                let part = partOfDay(session.startAt)
                let entry = buckets[part] ?? (0, 0)
                buckets[part] = (entry.count + 1, entry.done + (session.completedAt == nil ? 0 : 1))
            }
            let rated = buckets
                .filter { $0.value.count >= SuggestionPolicy.minTimeOfDaySessions }
                .map { (part: $0.key, count: $0.value.count, done: $0.value.done,
                        rate: Double($0.value.done) / Double($0.value.count)) }
            guard let strong = rated.filter({ $0.rate >= 0.75 }).max(by: { ($0.rate, $0.count) < ($1.rate, $1.count) }),
                  let weak = rated.filter({ $0.rate <= 0.4 && $0.part != strong.part }).min(by: { $0.rate < $1.rate }),
                  first.goalPreferredTime != strong.part else { continue }

            let confidence: ConfidenceBand
            if strong.count >= 5, strong.rate >= 0.8, weak.rate <= 0.25 {
                confidence = .high
            } else if strong.count >= 4 {
                confidence = .moderate
            } else {
                confidence = .low
            }
            let observation = RoutineObservation(
                kind: .timeOfDayFit,
                evidence: evidence(supporting: strong.done, contrary: weak.count - weak.done,
                                   sample: strong.count + weak.count, dates: group.map(\.startAt), windowDays: window),
                confidence: confidence,
                reason: SuggestionCopy.timeOfDayReason(goal: first.goalTitle, best: strong.part, doneBest: strong.done,
                                                       countBest: strong.count, weak: weak.part,
                                                       doneWeak: weak.done, countWeak: weak.count),
                confidenceCopy: SuggestionCopy.sessionsConfidence(supporting: strong.done + weak.done,
                                                                  sample: strong.count + weak.count, weeks: window / 7),
                subject: .goalPreferredTime(goalID: first.goalID, goalTitle: first.goalTitle,
                                            from: first.goalPreferredTime, to: strong.part)
            )
            found.append((observation, strong.rate - weak.rate))
        }
        return found
            .sorted { ($0.gap, $0.observation.reason) > ($1.gap, $1.observation.reason) }
            .map(\.observation)
    }

    /// Morning before 12, afternoon before 17, evening after; the same split the goal editor offers.
    func partOfDay(_ date: Date) -> GoalPreferredTime {
        let hour = calendar.component(.hour, from: date)
        if hour < SuggestionPolicy.morningHourExclusive { return .morning }
        if hour < SuggestionPolicy.eveningPressureHour { return .afternoon }
        return .evening
    }

    // MARK: - Workouts after late work

    /// Evening workouts that didn't happen on days when work ran past their start.
    func workoutAfterLateWork(_ workouts: [EveningWorkoutFact], fitness: FitnessGoalFact?, now: Date) -> RoutineObservation? {
        guard let fitness, fitness.preferredTime != .morning else { return nil }
        let start = lookbackStart(now: now, days: SuggestionPolicy.lookbackDays)
        let late = workouts.filter { $0.lateWork && $0.startAt >= start && $0.endAt <= now }
        let missed = late.filter { !$0.isDone }
        guard missed.count >= SuggestionPolicy.minLateWorkouts,
              missed.count * 4 >= late.count * 3,
              isFresh(missed.map(\.startAt), now: now) else { return nil }
        let contrary = late.count - missed.count
        let confidence: ConfidenceBand
        if missed.count >= 5, contrary == 0 {
            confidence = .high
        } else if missed.count >= 4 {
            confidence = .moderate
        } else {
            confidence = .low
        }
        return RoutineObservation(
            kind: .workoutAfterLateWork,
            evidence: evidence(supporting: missed.count, contrary: contrary, sample: late.count,
                               dates: missed.map(\.startAt), windowDays: SuggestionPolicy.lookbackDays),
            confidence: confidence,
            reason: SuggestionCopy.lateWorkoutReason(missed: missed.count),
            confidenceCopy: SuggestionCopy.sessionsConfidence(supporting: missed.count, sample: late.count, weeks: 2),
            subject: .goalPreferredTime(goalID: fitness.goalID, goalTitle: fitness.title,
                                        from: fitness.preferredTime, to: .morning)
        )
    }

    // MARK: - Ignored reminders

    /// One reminder type that is delivered often and almost never followed by anything.
    func ignoredReminders(_ reminders: [ReminderFact], on: Set<NotificationKind>, now: Date) -> RoutineObservation? {
        ignoredRemindersCandidates(reminders, on: on, now: now).first
    }

    /// One observation per reminder type that qualifies, most ignored first.
    func ignoredRemindersCandidates(_ reminders: [ReminderFact], on: Set<NotificationKind>, now: Date) -> [RoutineObservation] {
        let start = lookbackStart(now: now, days: SuggestionPolicy.lookbackDays)
        // A reminder needs its response window to have passed before it can count as ignored.
        let settled = now.addingTimeInterval(-Double(SuggestionPolicy.reminderResponseMinutes * 60))
        let candidates = reminders
            .map { reminder -> ReminderFact in
                var copy = reminder
                if copy.kind == .periodicTaskBatch { copy.kind = .periodicTask }
                return copy
            }
            .filter { $0.deliveredAt >= start && $0.deliveredAt <= settled && on.contains($0.kind) }
        var found: [(observation: RoutineObservation, ratio: Double, delivered: Int)] = []
        for (kind, group) in Dictionary(grouping: candidates, by: \.kind) {
            let ignored = group.filter { !$0.answered }
            guard group.count >= SuggestionPolicy.minReminderDeliveries,
                  ignored.count * 5 >= group.count * 4,
                  isFresh(ignored.map(\.deliveredAt), now: now) else { continue }
            let contrary = group.count - ignored.count
            let confidence: ConfidenceBand
            if group.count >= 10, contrary == 0 {
                confidence = .high
            } else if group.count >= 8 {
                confidence = .moderate
            } else {
                confidence = .low
            }
            let observation = RoutineObservation(
                kind: .ignoredReminders,
                evidence: evidence(supporting: ignored.count, contrary: contrary, sample: group.count,
                                   dates: group.map(\.deliveredAt), windowDays: SuggestionPolicy.lookbackDays),
                confidence: confidence,
                reason: SuggestionCopy.ignoredReason(kind, ignored: ignored.count, delivered: group.count),
                confidenceCopy: SuggestionCopy.remindersConfidence(delivered: group.count),
                subject: .reminderKind(kind)
            )
            found.append((observation, Double(ignored.count) / Double(group.count), group.count))
        }
        return found
            .sorted { ($0.ratio, $0.delivered, $0.observation.reason) > ($1.ratio, $1.delivered, $1.observation.reason) }
            .map(\.observation)
    }

    // MARK: - Helpers

    private func lookbackStart(now: Date, days: Int) -> Date {
        let startOfToday = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday) ?? startOfToday
    }

    /// The pattern still holds this week: its latest sample is within `recentDays`.
    private func isFresh(_ dates: [Date], now: Date) -> Bool {
        guard let last = dates.max() else { return false }
        return last >= lookbackStart(now: now, days: SuggestionPolicy.recentDays)
    }

    private func evidence(supporting: Int, contrary: Int, sample: Int, dates: [Date], windowDays: Int) -> SuggestionEvidence {
        SuggestionEvidence(
            supportingCount: supporting,
            contraryCount: contrary,
            sampleCount: sample,
            windowDays: windowDays,
            lastSeenAt: dates.max(),
            firstSeenAt: dates.min()
        )
    }

    private func roundedUpToQuarterHour(_ minutes: Int) -> Int {
        ((minutes + 14) / 15) * 15
    }
}
