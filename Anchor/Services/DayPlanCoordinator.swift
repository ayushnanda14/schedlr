import Foundation

/// Today's suggested day from your usual day (PLAN-019 P19-F): reads the store for
/// `DayProposer`, accepts the rows as `.routine` blocks in one save, and undoes them.
/// Nothing is added until you accept (D-04).
@MainActor
struct DayPlanCoordinator {
    let store: LocalSwiftDataStore

    enum AcceptError: Error, Equatable {
        /// Already accepted, or something now takes part of the suggested time.
        case dayChanged
        /// Edited rows overlap each other or what's planned; the message names them.
        case overlap(String)
    }

    var hasUsualDays: Bool {
        store.fetch(UsualDay.self).contains { !$0.isDeleted }
    }

    func usualDay(on date: Date) -> UsualDay? {
        let weekday = store.clock.calendar.component(.weekday, from: date)
        return store.fetch(UsualDay.self).first { !$0.isDeleted && $0.weekday == weekday }
    }

    /// The suggestion for the rest of today from `now`; nil when Away, before your usual day is
    /// set up, or once today's suggestion was accepted.
    func proposal(now: Date) -> DayProposal? {
        guard !hasRoutineBlocks(on: now) else { return nil }
        let usual = usualDay(on: now)
        let workout = usual?.includesWorkout == true ? todaysWorkout(on: now) : nil
        var goals = GoalCoordinator(store: store).todayRequests(now: now)
        // The workout row stands for the Fitness goal's session today.
        if workout != nil, let fitness = store.fitnessGoal() {
            goals.removeAll { $0.goalID == fitness.id }
        }
        return DayProposer(calendar: store.clock.calendar).propose(DayProposalInputs(
            now: now,
            mode: store.fetchProfile()?.currentMode ?? .normal,
            usualDay: usual,
            window: window(now: now),
            occupied: occupied(now: now),
            workout: workout,
            goals: goals
        ))
    }

    func hasRoutineBlocks(on date: Date) -> Bool {
        store.fetchTimeBlocks(overlapping: dayInterval(date)).contains { $0.provenance == .routine }
    }

    /// Creates `rows` as `.routine` blocks in one save. Work and meals are commitments with an
    /// activity each. The workout has an exercise activity of its own, so its reminder is the
    /// workout one and Today names it as the card did; with a Fitness goal it is that goal's
    /// session. A goal session is a task owned by its goal, exactly like an accepted goal offer.
    func accept(_ rows: [ProposedDayRow], now: Date) throws -> [UUID] {
        guard !hasRoutineBlocks(on: now) else { throw AcceptError.dayChanged }
        if let message = DayProposer.overlap(in: rows, occupied: []) { throw AcceptError.overlap(message) }
        if DayProposer.overlap(in: rows, occupied: occupied(now: now)) != nil { throw AcceptError.dayChanged }
        let items = rows.map { row -> (activity: ActivityDraft?, block: TimeBlockDraft) in
            switch row.role {
            case .work: return commitment(row, kind: .work)
            case .meal: return commitment(row, kind: .meal)
            case .workout:
                // A session of the Fitness goal when there is one: it counts, and it can move.
                guard let fitness = store.fitnessGoal(), !store.isPaused(fitness) else { return commitment(row, kind: .exercise) }
                return (ActivityDraft(title: row.title, kind: .exercise, isFixed: false), TimeBlockDraft(
                    startAt: row.startAt, endAt: row.endAt, kind: .task, provenance: .routine,
                    goalID: fitness.id, goalSessionKind: .workout
                ))
            case .goal(let session):
                let activityID = store.goal(id: session.goalID).map { store.ensureActivity(for: $0) }
                return (nil, TimeBlockDraft(
                    startAt: row.startAt, endAt: row.endAt, kind: .task, activityID: activityID,
                    provenance: .routine, goalID: session.goalID, goalTopicID: session.topicID, goalSessionKind: session.kind
                ))
            }
        }
        return try store.createTimeBlocks(items).map(\.id)
    }

    /// Removes what `accept` created, with each block's own activity (a goal's stays).
    func undo(createdBlockIDs: [UUID]) {
        for id in createdBlockIDs {
            store.removeCapturedItem(timeBlockID: id, activityID: nil, planTaskID: nil, exceptionID: nil)
        }
    }

    /// Today's accepted Work block that has just ended and isn't marked done: Now keeps it, with
    /// Still working, for up to an hour after its planned end.
    func overrunWork(now: Date) -> TimeBlock? {
        let done = store.completedTimeBlockIDs(on: now)
        let hourAgo = now.addingTimeInterval(-3600)
        return store.fetchTimeBlocks(overlapping: dayInterval(now))
            .filter { block in
                block.provenance == .routine && block.endAt <= now && block.endAt > hourAgo && !done.contains(block.id)
                    && block.activityID.flatMap { store.activity(id: $0) }?.kind == .work
            }
            .max { $0.endAt < $1.endAt }
    }

    // MARK: - Inputs

    /// This morning's wake to tonight's wind-down, which late work moves.
    func window(now: Date) -> DateInterval {
        let calendar = store.clock.calendar
        let start = store.sleepPlan().plannableDay(on: now, calendar: calendar).start
        let end = ProposalCoordinator(repository: store, clock: store.clock).tonight(now: now).windDownStart
        return DateInterval(start: start, end: max(start, end))
    }

    func occupied(now: Date) -> [DateInterval] {
        let day = calendar.startOfDay(for: now)
        return GoalCoordinator(store: store).occupied(on: day, through: window(now: now).end, now: now)
    }

    /// Today's workout when the split trains today: "Home workout" at home, as Today names it.
    private func todaysWorkout(on date: Date) -> ProposedWorkout? {
        let schedule = store.fetch(GymScheduleDay.self).filter { !$0.isDeleted }
        let split = GymDay.split(for: date, schedule: schedule, calendar: calendar)
        guard split != .rest else { return nil }
        let prefs = store.fetch(NotificationPreferences.self).first { !$0.isDeleted }
        let title = store.fetchProfile()?.trainingPlace == .home ? "Home workout" : "Gym: \(split.displayName)"
        return ProposedWorkout(title: title, startMinute: (prefs?.gymHour ?? 7) * 60 + (prefs?.gymMinute ?? 0))
    }

    private func commitment(_ row: ProposedDayRow, kind: ActivityKind) -> (activity: ActivityDraft?, block: TimeBlockDraft) {
        (ActivityDraft(title: row.title, kind: kind), TimeBlockDraft(startAt: row.startAt, endAt: row.endAt, kind: .commitment, provenance: .routine))
    }

    private var calendar: Calendar { store.clock.calendar }

    private func dayInterval(_ date: Date) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start)
    }
}

extension DayPlanCoordinator {
    /// The card for the top of Today at `now`; `dismissedDay` is the day Not today was tapped.
    func card(now: Date, dismissedDay: String) -> SuggestedDayCard? {
        SuggestedDayCard.card(
            now: now,
            wake: window(now: now).start,
            usualDay: usualDay(on: now),
            hasUsualDays: hasUsualDays,
            isAway: store.fetchProfile()?.currentMode == .away,
            hasRoutineBlocks: hasRoutineBlocks(on: now),
            dismissedDay: dismissedDay,
            calendar: store.clock.calendar
        )
    }
}
