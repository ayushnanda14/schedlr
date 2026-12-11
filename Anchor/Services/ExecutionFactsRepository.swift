import Foundation
import SwiftData

/// Gathers the plain facts the execution-intelligence patterns read (PLAN-008). One pass over
/// the store per evaluation; the patterns themselves are pure (`ObservationEngine`).
extension LocalSwiftDataStore {
    func executionFacts(now: Date) -> ExecutionFacts {
        let calendar = clock.calendar
        let days = max(SuggestionPolicy.lookbackDays, SuggestionPolicy.timeOfDayLookbackDays)
        let startOfToday = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday) ?? startOfToday
        let interval = DateInterval(start: start, end: max(start, now))

        let goals = fetchGoals().filter { !$0.isSoftDeleted }
        let goalsByID = Dictionary(goals.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let activities = Dictionary(fetchActivities().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let blocks = fetchTimeBlocks(overlapping: interval)
        let blockIDs = Set(blocks.map(\.id))

        // Completion per block: the first "completed" event that is still active.
        let completions = activeActivityEvents().filter { $0.kind == .completed && $0.occurredAt >= start }
        var completedAt: [UUID: Date] = [:]
        for event in completions {
            guard let id = event.timeBlockID, blockIDs.contains(id) else { continue }
            completedAt[id] = min(completedAt[id] ?? event.occurredAt, event.occurredAt)
        }
        // Add time, per block.
        var extended: [UUID: Int] = [:]
        let extendedReason = NowActions.extendedReason
        let changes = (try? context.fetch(FetchDescriptor<ScheduleChangeEvent>(
            predicate: #Predicate { $0.createdAt >= start && $0.reason == extendedReason }
        ))) ?? []
        for change in changes where !change.isSoftDeleted && blockIDs.contains(change.timeBlockID) {
            guard let before = change.beforeEndAt, let after = change.afterEndAt, after > before else { continue }
            extended[change.timeBlockID, default: 0] += Int(after.timeIntervalSince(before) / 60)
        }
        // Days with a logged workout count as a workout done.
        let workoutDays = Set(((try? context.fetch(FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.date >= start }
        ))) ?? [])
            .filter { !$0.isSoftDeleted && $0.splitDay != .rest }
            .map { calendar.startOfDay(for: $0.date) })

        var sessions: [GoalSessionFact] = []
        var workouts: [EveningWorkoutFact] = []
        let lateWork = lateWorkIntervals(since: start, now: now)
        for block in blocks where !block.isSoftDeleted {
            let owner = block.activityID.flatMap { activities[$0] }
            let goal = block.goalID.flatMap { goalsByID[$0] }
            if let goal, block.planTaskID == nil {
                sessions.append(GoalSessionFact(
                    goalID: goal.id,
                    goalTitle: goal.title,
                    goalSessionMinutes: goal.sessionMinutes,
                    goalPreferredTime: goal.preferredTime,
                    startAt: block.startAt,
                    endAt: block.endAt,
                    extendedMinutes: extended[block.id] ?? 0,
                    completedAt: completedAt[block.id]
                ))
            }
            let isExercise = owner?.kind == .exercise || goal?.kind == .fitness
            if isExercise, calendar.component(.hour, from: block.startAt) >= SuggestionPolicy.lateWorkoutHour {
                let done = completedAt[block.id] != nil || workoutDays.contains(calendar.startOfDay(for: block.startAt))
                workouts.append(EveningWorkoutFact(
                    startAt: block.startAt,
                    endAt: block.endAt,
                    isDone: done,
                    lateWork: lateWork.contains { $0.start <= block.startAt && $0.end > block.startAt }
                ))
            }
        }

        let fitness = goals.first { $0.kind == .fitness && !$0.isArchived }
        return ExecutionFacts(
            goalSessions: sessions,
            eveningWorkouts: workouts,
            fitnessGoal: fitness.map { FitnessGoalFact(goalID: $0.id, title: $0.title, preferredTime: $0.preferredTime) },
            reminders: reminderFacts(since: start, now: now, workoutDays: workoutDays, blockCompletions: completions,
                                     routineBlockIDs: Set(blocks.filter { $0.provenance == .routine }.map(\.id))),
            remindersOn: remindersOn()
        )
    }

    /// Working, in a meeting or running late, and "work ran late" exceptions. A status you never
    /// ended runs to its expected end, or else to the end of its day (never past now).
    private func lateWorkIntervals(since start: Date, now: Date) -> [DateInterval] {
        let calendar = clock.calendar
        let busy: Set<StatusKind> = [.working, .meeting, .runningLate]
        // A day's margin: a status started the evening before can still cover a workout.
        let from = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let statuses = (try? context.fetch(FetchDescriptor<StatusEvent>(predicate: #Predicate { $0.startedAt >= from }))) ?? []
        var intervals = statuses
            .filter { !$0.isSoftDeleted && busy.contains($0.kind) }
            .compactMap { status -> DateInterval? in
                let dayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: status.startedAt)) ?? status.startedAt
                let end = status.endedAt ?? status.expectedEndAt ?? min(dayEnd, now)
                return end > status.startedAt ? DateInterval(start: status.startedAt, end: end) : nil
            }
        let exceptions = (try? context.fetch(FetchDescriptor<DayException>(predicate: #Predicate { $0.endAt >= from }))) ?? []
        intervals += exceptions
            .filter { !$0.isSoftDeleted && $0.kind == .workRanLate && $0.endAt > $0.startAt }
            .map { DateInterval(start: $0.startAt, end: $0.endAt) }
        return intervals
    }

    /// Delivered reminders, each marked answered when a response to the same request, or the thing
    /// itself (block done, house task done, workout logged), followed within the response window.
    /// A snoozed reminder's second delivery belongs to the first: it is not counted again, and a
    /// response to it answers the original. The same goes for a "Still on?" follow-up. A reminder cleared before the app ran is counted from
    /// the ledger (scheduled, and not taken back before its time; M3).
    private func reminderFacts(
        since start: Date,
        now: Date,
        workoutDays: Set<Date>,
        blockCompletions: [ActivityCompletionEvent],
        routineBlockIDs: Set<UUID>
    ) -> [ReminderFact] {
        let calendar = clock.calendar
        let window = TimeInterval(SuggestionPolicy.reminderResponseMinutes * 60)
        let events = ((try? context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate { $0.createdAt >= start }
        ))) ?? []).filter { !$0.isSoftDeleted }
        let snoozePrefix = NotificationPlanner.snoozePrefix
        let followUpSuffix = NotificationPlanner.followUpSuffix
        let original = { (identifier: String) in
            var id = identifier.hasPrefix(snoozePrefix) ? String(identifier.dropFirst(snoozePrefix.count)) : identifier
            if id.hasSuffix(followUpSuffix) { id = String(id.dropLast(followUpSuffix.count)) }
            return id
        }
        let responses: Set<NotificationOutcome> = [.opened, .completed, .started, .skipped, .snoozed, .rescheduled]
        var responseTimes: [String: [Date]] = [:]
        for event in events where responses.contains(event.outcome) {
            responseTimes[original(event.requestIdentifier), default: []].append(event.createdAt)
        }
        let blockDone = Dictionary(grouping: blockCompletions.compactMap { event in event.timeBlockID.map { ($0, event.occurredAt) } },
                                   by: \.0).mapValues { $0.map(\.1) }
        let taskEvents = (try? context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>(
            predicate: #Predicate { $0.completedAt >= start }
        ))) ?? []
        let taskDone = Dictionary(grouping: taskEvents.filter { !$0.isSoftDeleted }, by: \.periodicTaskID).mapValues { $0.map(\.completedAt) }
        // The briefing is answered by a tap or by opening the Morning sheet any time that day.
        let briefingOpenedDays = Set(events
            .filter { $0.kind == .morningBriefing && $0.outcome == .opened }
            .map { calendar.startOfDay(for: $0.createdAt) })

        // Deliveries the app saw, plus those the ledger shows fired while still scheduled (M3).
        var deliveries = events
            .filter {
                $0.outcome == .delivered && !$0.requestIdentifier.hasPrefix(snoozePrefix)
                    && !$0.requestIdentifier.hasSuffix(followUpSuffix) && $0.plannedFireAt >= start && $0.plannedFireAt <= now
            }
            .map { NotificationLedger.InferredDelivery(identifier: $0.requestIdentifier, kind: $0.kind,
                                                       fireAt: $0.plannedFireAt, relatedRecordID: $0.relatedRecordID) }
        for inferred in inferredDeliveries(since: start, now: now) where inferred.fireAt >= start {
            let seen = deliveries.contains {
                $0.identifier == inferred.identifier && NotificationLedger.sameMinute($0.fireAt, inferred.fireAt)
            }
            if !seen, !inferred.identifier.hasSuffix(followUpSuffix) { deliveries.append(inferred) }
        }
        // A suggested day's block (PLAN-019) gets one reminder; an unticked Lunch isn't "ignored".
        return deliveries
            .filter { !($0.kind == .timeBlock && $0.relatedRecordID.map(routineBlockIDs.contains) == true) }
            .map { delivered in
                let from = delivered.fireAt
                let until = from.addingTimeInterval(window)
                let inWindow = { (date: Date) in date >= from.addingTimeInterval(-60) && date <= until }
                var answered = (responseTimes[delivered.identifier] ?? []).contains(where: inWindow)
                if !answered, let related = delivered.relatedRecordID {
                    switch delivered.kind {
                    case .timeBlock:
                        answered = (blockDone[related] ?? []).contains(where: inWindow)
                    case .periodicTask:
                        answered = (taskDone[related] ?? []).contains(where: inWindow)
                    default:
                        break
                    }
                }
                if !answered, delivered.kind == .gym {
                    answered = workoutDays.contains(calendar.startOfDay(for: from))
                }
                if !answered, delivered.kind == .morningBriefing {
                    answered = briefingOpenedDays.contains(calendar.startOfDay(for: from))
                }
                return ReminderFact(kind: delivered.kind, deliveredAt: from, answered: answered)
            }
    }

    /// The ledger's scheduled reminders whose time passed while still scheduled (PLAN-008 M3).
    private func inferredDeliveries(since start: Date, now: Date) -> [NotificationLedger.InferredDelivery] {
        let from = start.addingTimeInterval(-Double(NotificationLedger.lookbackDays) * 86_400)
        let scheduledRaw = NotificationOutcome.scheduled.rawValue
        let withdrawnRaw = NotificationOutcome.withdrawn.rawValue
        let entries = ((try? context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate {
                $0.createdAt >= from && ($0.outcomeRaw == scheduledRaw || $0.outcomeRaw == withdrawnRaw)
            }
        ))) ?? [])
            .filter { !$0.isSoftDeleted }
            .map { NotificationLedger.Entry(identifier: $0.requestIdentifier, kind: $0.kind, outcome: $0.outcome,
                                            fireAt: $0.plannedFireAt, createdAt: $0.createdAt,
                                            relatedRecordID: $0.relatedRecordID) }
        return NotificationLedger.inferredDeliveries(entries, now: now)
    }

    /// Reminder types that are on now. Bedtime is never offered off (sleep protection). The
    /// briefing is, but only while its wake alarm is off: the alarm rings only with the briefing on.
    private func remindersOn() -> Set<NotificationKind> {
        guard let prefs = fetch(NotificationPreferences.self).first(where: { !$0.isSoftDeleted }) else { return [] }
        var kinds: Set<NotificationKind> = []
        if prefs.gymEnabled { kinds.insert(.gym) }
        if prefs.movementEnabled { kinds.insert(.movement) }
        if prefs.periodicTasksEnabled { kinds.insert(.periodicTask) }
        if prefs.blockRemindersEnabled { kinds.insert(.timeBlock) }
        if prefs.briefingEnabled, !prefs.briefingAlarmEnabled { kinds.insert(.morningBriefing) }
        return kinds
    }
}
