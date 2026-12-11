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
        /// Rows already past, in sleep or overlapping; the message names the row.
        case refused(String)
    }

    var hasUsualDays: Bool {
        store.fetch(UsualDay.self).contains { !$0.isSoftDeleted }
    }

    func usualDay(on date: Date) -> UsualDay? {
        let weekday = store.clock.calendar.component(.weekday, from: date)
        return store.fetch(UsualDay.self).first { !$0.isSoftDeleted && $0.weekday == weekday }
    }

    /// The suggestion for the rest of today from `now`; nil when Away, before your usual day is
    /// set up, or once today's suggestion was accepted. `excludingGoals`: goals whose offer you
    /// dismissed today stay out.
    func proposal(now: Date, excludingGoals excluded: Set<UUID> = []) -> DayProposal? {
        let window = window(now: now)
        let start = calendar.startOfDay(for: now)
        let end = max(calendar.date(byAdding: .day, value: 1, to: start) ?? start, window.end)
        return proposal(now: now, window: window, sources: sources(in: DateInterval(start: start, end: end), now: now, excludingGoals: excluded))
    }

    /// The suggestion for the day of `now` from inputs read once (the briefing reads them once
    /// for all its mornings).
    func proposal(now: Date, window: DateInterval, sources: DayPlanSources) -> DayProposal? {
        let day = calendar.startOfDay(for: now)
        guard !sources.routineDays.contains(day) else { return nil }
        let weekday = calendar.component(.weekday, from: day)
        let usual = sources.usualDays.first { $0.weekday == weekday }
        let split = sources.splits[weekday] ?? .rest
        let workout = usual?.includesWorkout == true && split != .rest
            ? ProposedWorkout(title: sources.place == .home ? LocalSwiftDataStore.routineHomeWorkoutTitle : "Gym: \(split.displayName)", startMinute: sources.workoutStartMinute)
            : nil
        // One request per goal as of the read; a day that already holds its session gets none.
        // The workout row stands for the Fitness goal's session.
        let goals = sources.goals.filter { request in
            !request.daysWithSession.contains(day) && !(workout != nil && request.goalID == sources.fitnessGoalID)
        }
        return DayProposer(calendar: calendar).propose(DayProposalInputs(
            now: now,
            mode: sources.mode,
            usualDay: usual,
            window: window,
            occupied: sources.occupied.filter { $0.end > window.start && $0.start < window.end },
            workout: workout,
            goals: goals
        ))
    }

    /// Everything a suggestion reads, for the days in `interval`, as of `now`.
    func sources(in interval: DateInterval, now: Date, excludingGoals excluded: Set<UUID> = []) -> DayPlanSources {
        let prefs = store.fetch(NotificationPreferences.self).first { !$0.isSoftDeleted }
        let profile = store.fetchProfile()
        return DayPlanSources(
            mode: profile?.currentMode ?? .normal,
            usualDays: store.fetch(UsualDay.self).filter { !$0.isSoftDeleted },
            occupied: GoalCoordinator(store: store).occupied(on: interval.start, through: interval.end, now: now),
            routineDays: Set(store.fetchTimeBlocks(overlapping: interval).filter { $0.provenance == .routine }
                .map { calendar.startOfDay(for: $0.startAt) }),
            // shortcut: requests as of `now` stand for later mornings too; the briefing only counts blocks.
            goals: GoalCoordinator(store: store).todayRequests(now: now, excluding: excluded),
            fitnessGoalID: store.fitnessGoal()?.id,
            splits: Dictionary(store.fetch(GymScheduleDay.self).filter { !$0.isSoftDeleted }.map { ($0.weekday, $0.splitDay) },
                               uniquingKeysWith: { first, _ in first }),
            place: profile?.trainingPlace ?? .gym,
            workoutStartMinute: (prefs?.gymHour ?? 7) * 60 + (prefs?.gymMinute ?? 0)
        )
    }

    func hasRoutineBlocks(on date: Date) -> Bool {
        store.fetchTimeBlocks(overlapping: dayInterval(date)).contains { $0.provenance == .routine }
    }

    /// Creates `rows` as `.routine` blocks in one save. Work is a commitment; Lunch, Dinner and
    /// the workout are movable tasks with an activity each, so late work moves them (gallery 8).
    /// The workout's exercise activity makes its reminder the workout one; with a Fitness goal
    /// it is that goal's session. A goal session is a task owned by its goal, exactly like an
    /// accepted goal offer. Refuses rows already past, in sleep or overlapping.
    func accept(_ rows: [ProposedDayRow], now: Date) throws -> [UUID] {
        guard !hasRoutineBlocks(on: now) else { throw AcceptError.dayChanged }
        if let message = DayProposer.refusal(of: rows, now: now, window: window(now: now), occupied: occupied(now: now)) {
            throw AcceptError.refused(message)
        }
        let items = rows.map { row -> (activity: ActivityDraft?, block: TimeBlockDraft) in
            switch row.role {
            case .work:
                return (ActivityDraft(title: row.title, kind: .work), TimeBlockDraft(startAt: row.startAt, endAt: row.endAt, kind: .commitment, provenance: .routine))
            case .meal:
                return movable(row, kind: .meal)
            case .workout:
                // A session of the Fitness goal when there is one, like an accepted goal offer.
                guard let fitness = store.fitnessGoal(), !store.isPaused(fitness) else { return movable(row, kind: .exercise) }
                return (nil, TimeBlockDraft(
                    startAt: row.startAt, endAt: row.endAt, kind: .task, activityID: store.ensureActivity(for: fitness),
                    provenance: .routine, goalID: fitness.id, goalSessionKind: .workout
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
        store.removeTimeBlocks(ids: createdBlockIDs)
    }

    /// Today's last accepted Work block, ended within the hour and not marked done: Now keeps it,
    /// with Still working, while nothing but routine blocks is current. Work before a lunch
    /// break isn't: more Work follows it. Nor is Work you were asleep during.
    func overrunWork(now: Date, currentBlockID: UUID?) -> TimeBlock? {
        let blocks = store.fetchTimeBlocks(overlapping: dayInterval(now))
        if let currentBlockID, blocks.first(where: { $0.id == currentBlockID })?.provenance != .routine { return nil }
        let work = blocks.filter { $0.provenance == .routine && $0.activityID.flatMap { store.activity(id: $0) }?.kind == .work }
        guard let last = work.max(by: { $0.endAt < $1.endAt }), last.endAt <= now,
              last.endAt > now.addingTimeInterval(-3600), !store.completedTimeBlockIDs(on: now).contains(last.id),
              // Asleep through any of it: you weren't working late.
              !store.fetchStatuses(overlapping: DateInterval(start: last.startAt, end: last.endAt)).contains(where: { $0.kind == .asleep })
        else { return nil }
        return last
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

    private func movable(_ row: ProposedDayRow, kind: ActivityKind) -> (activity: ActivityDraft?, block: TimeBlockDraft) {
        (ActivityDraft(title: row.title, kind: kind, isFixed: false), TimeBlockDraft(startAt: row.startAt, endAt: row.endAt, kind: .task, provenance: .routine))
    }

    private var calendar: Calendar { store.clock.calendar }

    private func dayInterval(_ date: Date) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start)
    }
}

/// What suggestions read from the store, once (PLAN-019 task 7 fix 1).
struct DayPlanSources {
    var mode: AppMode
    var usualDays: [UsualDay]
    var occupied: [DateInterval]
    /// Days that already have accepted suggested blocks.
    var routineDays: Set<Date>
    var goals: [GoalPlanningRequest]
    var fitnessGoalID: UUID?
    var splits: [Int: SplitDay]
    var place: TrainingPlace
    var workoutStartMinute: Int
}

/// The day Not today (or Not now) was tapped, `yyyy-MM-dd`, shared by Today's card and the
/// briefing. UI tests use their own key, cleared at each launch.
enum DayPlanDismissal {
    static let key: String = {
        let uiKey = "uiTest.dayPlan.dismissed"
        guard LaunchMode.isUITesting else { return "dayPlan.dismissed" }
        UserDefaults.standard.removeObject(forKey: uiKey)
        return uiKey
    }()

    static var day: String { UserDefaults.standard.string(forKey: key) ?? "" }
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
