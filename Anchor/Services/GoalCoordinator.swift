import Foundation

/// Builds goal-session proposals from the store and applies or undoes them (PLAN-006 step 4).
/// Nothing is added until you accept a plan (P4-C).
@MainActor
struct GoalCoordinator {
    let store: LocalSwiftDataStore
    private let planner: GoalPlanner

    init(store: LocalSwiftDataStore) {
        self.store = store
        self.planner = GoalPlanner(calendar: store.clock.calendar)
    }

    /// Sessions for the rest of this week, for the given goals (all live, unfinished goals when
    /// nil), in goal order, around everything already taken.
    func weekPlan(goalIDs: [UUID]? = nil, now: Date) -> GoalWeekPlan {
        let calendar = store.clock.calendar
        let today = calendar.startOfDay(for: now)
        let goals = store.fetchGoals().filter { goal in
            if let goalIDs, !goalIDs.contains(goal.id) { return false }
            if store.isRestingFitnessGoal(goal) { return false }
            if let target = goal.targetDate, calendar.startOfDay(for: target) < today { return false }
            return true
        }
        let requests = goals.map { request(for: $0, now: now) }
        return planner.plan(goals: requests, days: days(from: now))
    }

    /// Creates the plan's sessions as time blocks owned by each goal's activity. Returns the
    /// created block IDs, for Undo. All or nothing: if one fails, those already made are removed.
    func apply(_ plan: GoalWeekPlan) throws -> [UUID] {
        var created: [UUID] = []
        do {
            for session in plan.sessions {
                guard let goal = store.goal(id: session.goalID) else { continue }
                let block = try store.createTimeBlock(TimeBlockDraft(
                    startAt: session.startAt,
                    endAt: session.endAt,
                    kind: .task,
                    activityID: store.ensureActivity(for: goal),
                    provenance: .acceptedProposal,
                    goalID: goal.id,
                    goalTopicID: session.topicID,
                    goalSessionKind: session.kind
                ))
                created.append(block.id)
            }
        } catch {
            undo(createdBlockIDs: created)
            throw error
        }
        return created
    }

    /// One session Today can offer (P4-C/P4-D): for the first goal, in your order, that is
    /// behind this week, has no session today yet, allows Today offers and isn't in `excluded`
    /// (dismissed today), the first free slot today. A session missed earlier in the week is
    /// recovered this way, once a day at most; nothing piles up.
    func todayOffer(now: Date, excluding excluded: Set<UUID> = []) -> ProposedGoalSession? {
        let calendar = store.clock.calendar
        let today = calendar.startOfDay(for: now)
        guard let day = days(from: now).first(where: { $0.day == today }) else { return nil }
        // An overloaded day gets the pressure notice, not more work (your decision 2026-12-06).
        guard ProposalCoordinator(repository: store, clock: store.clock).currentPressure(now: now).summary == nil else {
            return nil
        }
        for request in todayRequests(now: now, excluding: excluded) {
            if let session = planner.plan(goals: [request], days: [day]).sessions.first {
                return session
            }
        }
        return nil
    }

    /// One session's request for each goal, in your order, that Today may offer: behind this
    /// week, no session today yet, Today offers on, not in `excluded`. The suggested day uses
    /// these too (PLAN-019 task 7).
    func todayRequests(now: Date, excluding excluded: Set<UUID> = []) -> [GoalPlanningRequest] {
        let calendar = store.clock.calendar
        let today = calendar.startOfDay(for: now)
        return store.fetchGoals().compactMap { goal in
            guard goal.todayOffersEnabled, !excluded.contains(goal.id), !store.isRestingFitnessGoal(goal) else { return nil }
            if let target = goal.targetDate, calendar.startOfDay(for: target) < today { return nil }
            var request = request(for: goal, now: now)
            guard request.sessionsToPlan > 0, !request.daysWithSession.contains(today) else { return nil }
            request.sessionsToPlan = 1
            return request
        }
    }

    /// Removes the blocks `apply` created.
    func undo(createdBlockIDs: [UUID]) {
        for id in createdBlockIDs {
            if let block = store.timeBlock(id: id) {
                store.softDeleteScheduleRecord(block)
            }
        }
    }

    // MARK: - Inputs

    private func request(for goal: Goal, now: Date) -> GoalPlanningRequest {
        let calendar = store.clock.calendar
        let week = GoalWeek.interval(containing: now, calendar: calendar)
        let records = store.goalSessionRecords(for: goal, in: week)
        let progress = GoalWeekProgress(target: goal.weeklyTarget, sessions: records, now: now)
        // Days with a session done or still ahead. A day whose session lapsed is free again.
        let daysWithSession = Set(records.filter { $0.isCompleted || $0.endAt > now }.map { calendar.startOfDay(for: $0.startAt) })
        // A topic already on an upcoming session isn't given to another one.
        let upcomingIDs = Set(records.filter { !$0.isCompleted && $0.endAt > now }.map(\.blockID))
        let scheduledTopics = Set(store.goalBlocks(goalID: goal.id).filter { upcomingIDs.contains($0.id) }.compactMap(\.goalTopicID))
        let topics = goal.kind.usesTopics
            ? RevisionSchedule.nextTopics(
                store.topicSnapshots(goalID: goal.id).filter { !scheduledTopics.contains($0.id) },
                count: progress.sessionsToPlan,
                now: now,
                calendar: calendar
            )
            : []
        return GoalPlanningRequest(
            goalID: goal.id,
            title: goal.title,
            kind: goal.kind,
            sessionMinutes: goal.sessionMinutes,
            sessionsToPlan: progress.sessionsToPlan,
            preferredTime: goal.preferredTime,
            preferredStartMinute: goal.preferredStartMinute,
            fixedWeekdays: Set(goal.fixedWeekdays),
            daysWithSession: daysWithSession,
            topics: topics
        )
    }

    /// The rest of the week, each day from wake to wind-down (today from now; tonight's and
    /// tomorrow morning's times move with late work, as in Phase 3), with its taken time.
    private func days(from now: Date) -> [GoalPlanningDay] {
        let calendar = store.clock.calendar
        let sleep = store.sleepPlan()
        let tonight = ProposalCoordinator(repository: store, clock: store.clock).tonight(now: now)
        let today = calendar.startOfDay(for: now)
        return GoalWeek.remainingDays(from: now, calendar: calendar).map { day in
            var window = sleep.plannableDay(on: day, calendar: calendar)
            if day == today {
                window = DateInterval(start: max(window.start, now), end: max(window.start, now, tonight.windDownStart))
            } else if calendar.date(byAdding: .day, value: 1, to: today) == day {
                let start = max(window.start, tonight.wake)
                window = DateInterval(start: start, end: max(start, window.end))
            }
            return GoalPlanningDay(day: day, window: window, occupied: occupied(on: day, through: window.end, now: now))
        }
    }

    /// Taken time on `day`, through the window's end when wind-down runs past midnight.
    func occupied(on day: Date, through windowEnd: Date, now: Date) -> [DateInterval] {
        let calendar = store.clock.calendar
        let end = max(calendar.date(byAdding: .day, value: 1, to: day) ?? day, windowEnd)
        let interval = DateInterval(start: day, end: end)
        let blocks = store.fetchTimeBlocks(overlapping: interval).map { DateInterval(start: $0.startAt, end: $0.endAt) }
        let exceptions = store.fetchExceptions(overlapping: interval).map { DateInterval(start: $0.startAt, end: $0.endAt) }
        let constraints = store.fetchConstraints(overlapping: interval).filter(\.isHard).map { DateInterval(start: $0.startAt, end: $0.endAt) }
        let statuses = store.fetchStatuses(overlapping: interval).compactMap { $0.busyInterval(now: now) }
        return blocks + exceptions + constraints + statuses
    }
}
