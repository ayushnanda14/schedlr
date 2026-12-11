import Foundation
import Observation
import SwiftData

@Observable
@MainActor
final class LocalSwiftDataStore: DataStore {
    let context: ModelContext
    let clock: any AnchorClock

    init(context: ModelContext, clock: any AnchorClock = SystemAnchorClock()) {
        self.context = context
        self.clock = clock
    }

    func fetchChecklistItems(mode: AppMode) -> [DailyChecklistItem] {
        DailyChecklistItem.today((try? context.fetch(FetchDescriptor<DailyChecklistItem>())) ?? [], mode: mode)
    }

    // MARK: - Checklist settings (PLAN-019)

    /// Adds your own item, in Normal and Living alone like most seeded items. Nil for a blank name.
    @discardableResult
    func addChecklistItem(title: String) -> DailyChecklistItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let item = DailyChecklistItem(title: trimmed, category: .custom, applicableModes: [.normal, .livingAlone])
        context.insert(item)
        save()
        return item
    }

    /// A blank or unchanged name is ignored.
    func renameChecklistItem(_ item: DailyChecklistItem, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != item.title else { return }
        item.title = trimmed
        persist(item)
    }

    func setChecklistItem(_ item: DailyChecklistItem, active: Bool) {
        item.isActive = active
        persist(item)
    }

    /// Soft-deletes your own item; seeded items can only be turned off. Completions are kept.
    @discardableResult
    func deleteChecklistItem(_ item: DailyChecklistItem) -> Bool {
        guard item.category == .custom else { return false }
        item.markDeleted(at: clock.now)
        save()
        return true
    }

    /// At home, a set logged in today's session ticks the workout item, unless you already
    /// ticked or unticked it today (an unticked completion stays as a soft-deleted event).
    private func tickWorkoutItemIfHome(session: WorkoutSession) {
        guard clock.calendar.isDate(session.date, inSameDayAs: clock.now),
              let profile = fetch(UserProfile.self).first(where: { !$0.isSoftDeleted }),
              profile.trainingPlace == .home,
              let item = DailyChecklistItem.today(fetch(DailyChecklistItem.self), mode: profile.currentMode)
                .first(where: \.isWorkoutItem),
              !checklistEvents(itemID: item.id).contains(where: { clock.calendar.isDate($0.completedAt, inSameDayAs: clock.now) })
        else { return }
        logChecklistCompletion(itemID: item.id, mode: profile.currentMode)
    }

    func logChecklistCompletion(itemID: UUID, mode: AppMode) {
        guard let item = checklist(id: itemID) else { return }
        let key = CompletionIdempotency.key(
            kind: "checklist",
            recordID: itemID,
            day: clock.now,
            calendar: clock.calendar
        )
        let already = checklistEvents(itemID: itemID).contains {
            $0.syncStatus != .pendingDelete &&
            ($0.idempotencyKey == key || clock.calendar.isDate($0.completedAt, inSameDayAs: clock.now))
        }
        guard !already else { return }
        let event = ChecklistCompletionEvent(
            checklistItemID: itemID,
            completedAt: clock.now,
            modeAtCompletion: mode,
            idempotencyKey: key
        )
        context.insert(event)
        recomputeChecklist(item)
        save()
    }

    func undoChecklistCompletion(itemID: UUID) {
        var events = checklistEvents(itemID: itemID).filter {
            clock.calendar.isDate($0.completedAt, inSameDayAs: clock.now) && $0.syncStatus != .pendingDelete
        }
        if events.isEmpty, let latest = checklistEvents(itemID: itemID)
            .filter({ $0.syncStatus != .pendingDelete })
            .sorted(by: { $0.completedAt > $1.completedAt })
            .first {
            events = [latest]
        }
        for event in events {
            markDeleted(event)
        }
        context.saveLogged()
        if let item = checklist(id: itemID) {
            recomputeChecklist(item)
        }
        save()
    }

    func toggleChecklistItem(itemID: UUID, mode: AppMode) {
        let completedToday = checklistEvents(itemID: itemID).contains {
            $0.syncStatus != .pendingDelete && clock.calendar.isDate($0.completedAt, inSameDayAs: clock.now)
        }
        if completedToday {
            undoChecklistCompletion(itemID: itemID)
        } else {
            logChecklistCompletion(itemID: itemID, mode: mode)
        }
    }

    func fetchPeriodicTasks(mode: AppMode) -> [PeriodicTask] {
        let tasks = (try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []
        return tasks.filter { !$0.isDeleted && $0.activeInModes.contains(mode) }
    }

    @discardableResult
    func logPeriodicTaskCompletion(taskID: UUID) -> CompletionWriteResult {
        guard let task = periodicTask(id: taskID) else { return .notFound }
        let key = CompletionIdempotency.key(
            kind: "periodic",
            recordID: taskID,
            day: clock.now,
            calendar: clock.calendar
        )
        let already = taskEvents(taskID: taskID).contains {
            $0.syncStatus != .pendingDelete && $0.idempotencyKey == key
        }
        if already { return .alreadyCompleted }
        context.insert(PeriodicTaskCompletionEvent(
            periodicTaskID: taskID,
            completedAt: clock.now,
            idempotencyKey: key
        ))
        recomputeTask(task)
        save()
        NotificationScheduler.refreshSoon(context: context)
        return .completed
    }

    func undoPeriodicTaskCompletion(taskID: UUID) {
        let key = CompletionIdempotency.key(
            kind: "periodic",
            recordID: taskID,
            day: clock.now,
            calendar: clock.calendar
        )
        let activeEvents = taskEvents(taskID: taskID).filter { $0.syncStatus != .pendingDelete }
        let target = activeEvents.first(where: { $0.idempotencyKey == key })
            ?? activeEvents.sorted { $0.completedAt > $1.completedAt }.first
        guard let target else { return }
        markDeleted(target)
        context.saveLogged()
        if let task = periodicTask(id: taskID) {
            recomputeTask(task)
        }
        save()
        NotificationScheduler.refreshSoon(context: context)
    }

    func recordNotificationOutcome(
        requestIdentifier: String,
        kind: NotificationKind,
        title: String,
        body: String,
        plannedFireAt: Date,
        relatedRecordID: UUID?,
        outcome: NotificationOutcome,
        source: ActionEventSource,
        snoozeMinutes: Int,
        at date: Date
    ) {
        context.insert(NotificationEvent(
            requestIdentifier: requestIdentifier,
            kind: kind,
            title: title,
            body: body,
            plannedFireAt: plannedFireAt,
            relatedRecordID: relatedRecordID,
            outcome: outcome,
            createdAt: date
        ))
        context.insert(ActionEvent(
            kind: outcome,
            source: source,
            relatedRecordID: relatedRecordID,
            relatedRecordType: kind.rawValue,
            occurredAt: date,
            snoozeMinutes: snoozeMinutes
        ))
        save()
    }

    func saveWeight(kg: Double, on date: Date, profile: UserProfile) {
        let entries = ((try? context.fetch(FetchDescriptor<WeightEntry>())) ?? []).filter { !$0.isDeleted }
        if let today = entries.first(where: { clock.calendar.isDate($0.date, inSameDayAs: date) }) {
            today.weightKg = kg
            today.markDirty(at: clock.now)
        } else {
            context.insert(WeightEntry(date: date, weightKg: kg))
        }
        profile.weightKg = kg
        profile.markDirty(at: clock.now)
        save()
    }

    @discardableResult
    func upsertSkincareNightLog(_ mutate: (SkincareNightLog) -> Void) -> SkincareNightLog {
        let logs = ((try? context.fetch(FetchDescriptor<SkincareNightLog>())) ?? []).filter { !$0.isDeleted }
        let log: SkincareNightLog
        if let existing = logs.first(where: { clock.calendar.isDate($0.date, inSameDayAs: clock.now) }) {
            log = existing
        } else {
            log = SkincareNightLog(date: clock.now)
            context.insert(log)
        }
        mutate(log)
        log.markDirty()
        save()
        return log
    }

    func ensureWorkoutSession(splitDay: SplitDay, notes: String?) -> WorkoutSession {
        let sessions = ((try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []).filter { !$0.isDeleted }
        if let existing = WorkoutProgression.todaySession(
            splitDay: splitDay, sessions: sessions, now: clock.now, calendar: clock.calendar
        ) {
            return existing
        }
        let session = WorkoutSession(date: clock.now, splitDay: splitDay, notes: notes)
        context.insert(session)
        save()
        return session
    }

    func logSet(session: WorkoutSession, exerciseName: String, weightKg: Double, reps: Int, setNumber: Int) {
        if let existing = session.setLogs.first(where: {
            !$0.isDeleted && $0.exerciseName == exerciseName && $0.setNumber == setNumber
        }) {
            existing.weightKg = weightKg
            existing.reps = reps
            existing.markDirty()
        } else {
            let setLog = SetLog(
                exerciseName: exerciseName,
                weightKg: weightKg,
                reps: reps,
                setNumber: setNumber,
                session: session
            )
            context.insert(setLog)
            session.setLogs.append(setLog)
        }
        session.markDirty()
        save()
        tickWorkoutItemIfHome(session: session)
        // A logged set means today's gym reminder is no longer needed.
        NotificationScheduler.refreshSoon(context: context)
    }

    /// "Same as last time" (PLAN-019 P19-D): each home exercise with a logged set, its last
    /// session's sets, most recent first. PLAN-016's seeded home rows stay out until logged.
    func rememberedHomeExercises() -> [LoggedExercise] {
        let sessions = fetch(WorkoutSession.self).filter { !$0.isSoftDeleted }
        var seen = Set<String>()
        let remembered: [(date: Date, exercise: LoggedExercise)] = fetch(Exercise.self)
            .filter { !$0.isSoftDeleted && $0.place == .home && seen.insert($0.name).inserted }
            .compactMap { exercise in
                let sets = WorkoutProgression.lastSets(for: exercise.name, in: sessions, excludingToday: false)
                guard let date = sets.first?.session?.date else { return nil }
                return (date, LoggedExercise(name: exercise.name, reps: sets.map(\.reps), isTimed: exercise.isTimedHold))
            }
        return remembered
            .sorted { $0.date != $1.date ? $0.date > $1.date : $0.exercise.name < $1.exercise.name }
            .map(\.exercise)
    }

    /// Names whose home sets are seconds, for History.
    func timedHomeExerciseNames() -> Set<String> {
        Set(fetch(Exercise.self).filter { !$0.isSoftDeleted && $0.isTimedHold }.map(\.name))
    }

    /// Gym names and home exercises, for saving and for checking a typed name's unit.
    func homeExerciseNames() -> HomeExerciseNames {
        let live = fetch(Exercise.self).filter { !$0.isSoftDeleted }
        return HomeExerciseNames(
            gymNames: Set(live.filter { $0.place == .gym }.map { $0.name.lowercased() }),
            home: Dictionary(
                live.filter { $0.place == .home }.map { ($0.name.lowercased(), .init(name: $0.name, isTimed: $0.isTimedHold)) },
                uniquingKeysWith: { first, _ in first }
            )
        )
    }

    /// Saves a home workout into today's session without weighted sets (any split; a new one is
    /// `.rest`, since home has no program), so a gym session of the same day stays the gym's.
    /// Sets weigh 0 and follow any already logged today. Names go through
    /// `HomeExerciseNames.savedName` (a gym name becomes "<name> at home"); a new one becomes a
    /// home exercise so it is offered next time; it sits on `.rest`, outside every split's list.
    @discardableResult
    func logHomeWorkout(_ exercises: [LoggedExercise]) -> HomeWorkoutSave {
        let now = clock.now
        let workoutItem = fetch(UserProfile.self).first(where: { !$0.isSoftDeleted }).flatMap { profile in
            DailyChecklistItem.today(fetch(DailyChecklistItem.self), mode: profile.currentMode).first(where: \.isWorkoutItem)
        }
        let wasTicked = workoutItem?.isCompletedToday(now: now, calendar: clock.calendar) ?? false
        var createdSessionID: UUID?
        let session = fetch(WorkoutSession.self).first { session in
            !session.isSoftDeleted && clock.calendar.isDate(session.date, inSameDayAs: now)
                && !session.setLogs.contains { !$0.isSoftDeleted && $0.weightKg > 0 }
        } ?? {
            let session = WorkoutSession(date: now, splitDay: .rest)
            context.insert(session)
            createdSessionID = session.id
            return session
        }()
        var names = homeExerciseNames()
        var setIDs: [UUID] = []
        for logged in exercises where !logged.reps.isEmpty {
            let name = names.savedName(for: logged.name)
            if names.home[name.lowercased()] == nil {
                let top = logged.reps.max() ?? 0
                let exercise = Exercise(
                    name: name, splitDay: .rest, targetSetCount: logged.reps.count,
                    repRangeLow: top, repRangeHigh: logged.isTimed ? 0 : top, orderIndex: names.home.count
                )
                exercise.place = .home
                context.insert(exercise)
                names.home[name.lowercased()] = .init(name: name, isTimed: logged.isTimed)
            }
            let after = session.setLogs.filter { !$0.isSoftDeleted && $0.exerciseName == name }.map(\.setNumber).max() ?? 0
            for (offset, reps) in logged.reps.enumerated() {
                let set = SetLog(exerciseName: name, weightKg: 0, reps: reps, setNumber: after + offset + 1, session: session)
                context.insert(set)
                session.setLogs.append(set)
                setIDs.append(set.id)
            }
        }
        // Today's open "Home workout" from your usual day is done too, so Now doesn't keep it.
        let completedBlock = setIDs.isEmpty ? nil : openRoutineHomeWorkout(on: now).map { block in
            insertCompletion(
                timeBlockID: block.id, activityID: block.activityID, planTaskID: block.planTaskID, exceptionID: nil,
                plannedTitle: Self.routineHomeWorkoutTitle, startAt: block.startAt, endAt: block.endAt
            )
        }
        session.markDirty()
        save()
        tickWorkoutItemIfHome(session: session)
        NotificationScheduler.refreshSoon(context: context)
        let ticked = !wasTicked && (workoutItem?.isCompletedToday(now: now, calendar: clock.calendar) ?? false)
        let tickEvent = ticked ? workoutItem.flatMap { item in
            checklistEvents(itemID: item.id).first {
                $0.syncStatus != .pendingDelete && clock.calendar.isDate($0.completedAt, inSameDayAs: now)
            }
        } : nil
        return HomeWorkoutSave(
            setIDs: setIDs, createdSessionID: createdSessionID,
            tickedItemID: tickEvent == nil ? nil : workoutItem?.id, tickEventID: tickEvent?.id,
            blockCompletionID: completedBlock?.id
        )
    }

    static let routineHomeWorkoutTitle = "Home workout"

    /// Today's accepted "Home workout" block (a routine block with an exercise activity of that
    /// title) not yet marked done.
    private func openRoutineHomeWorkout(on day: Date) -> TimeBlock? {
        let start = clock.calendar.startOfDay(for: day)
        let end = clock.calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let done = completedTimeBlockIDs(on: day)
        return fetchTimeBlocks(overlapping: DateInterval(start: start, end: end)).first { block in
            guard block.provenance == .routine, !done.contains(block.id),
                  let activity = block.activityID.flatMap({ self.activity(id: $0) }) else { return false }
            return activity.kind == .exercise && activity.title == Self.routineHomeWorkoutTitle
        }
    }

    /// Undo for `logHomeWorkout`: its sets go, the Workout tick it made goes, and so does the
    /// session it started. Exercises it created stay; with no sets they aren't offered.
    /// The tick's event is deleted too, not soft-deleted: a soft-deleted event today reads as your
    /// own untick and would stop the next log from ticking (fix 1).
    /// The sets and session are deleted, not soft-deleted: they were made seconds ago by the save
    /// being undone, and the workout reads filter `setLogs` on `isDeleted` in Swift, which misses
    /// soft deletes (TD-019), so soft-deleted sets would still count everywhere.
    func undoHomeWorkout(_ saved: HomeWorkoutSave) {
        let ids = Set(saved.setIDs)
        for set in fetch(SetLog.self) where ids.contains(set.id) {
            set.session?.setLogs.removeAll { $0.id == set.id }
            context.delete(set)
        }
        if let sessionID = saved.createdSessionID,
           let session = fetch(WorkoutSession.self).first(where: { $0.id == sessionID }),
           session.setLogs.isEmpty {
            context.delete(session)
        }
        if let eventID = saved.tickEventID,
           let event = fetch(ChecklistCompletionEvent.self).first(where: { $0.id == eventID }) {
            context.delete(event)
        }
        save()
        if let blockCompletionID = saved.blockCompletionID {
            undoActivityEvent(id: blockCompletionID)
        }
        if let itemID = saved.tickedItemID, let item = checklist(id: itemID) {
            recomputeChecklist(item)
            save()
        }
        NotificationScheduler.refreshSoon(context: context)
    }

    func updateWorkoutNotes(_ session: WorkoutSession, notes: String?) {
        session.notes = notes
        session.markDirty()
        save()
    }

    func markSessionDeload(_ session: WorkoutSession) {
        session.isDeload = true
        if session.notes == nil || session.notes?.isEmpty == true {
            session.notes = "Deload"
        }
        session.markDirty()
        save()
    }

    func persist(_ record: any SyncableRecord) {
        record.markDirty()
        save()
    }

    func fetchHistory(filter: HistoryFilter) -> [HistoryEntry] {
        let composer = HistoryComposer()
        var facts: [HistoryEntry] = []

        // Deleted and turned-off items keep their history (PLAN-019).
        let items = fetch(DailyChecklistItem.self)
        let itemByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for event in fetch(ChecklistCompletionEvent.self).filter({ $0.syncStatus != .pendingDelete }) {
            guard let item = itemByID[event.checklistItemID] else { continue }
            let filterKind: HistoryFilter
            switch item.category {
            case .gym: filterKind = .gym
            case .skincareAM, .skincarePM: filterKind = .skincare
            default: filterKind = .all
            }
            facts.append(HistoryEntry(
                id: event.id,
                filter: filterKind,
                date: event.completedAt,
                title: item.title,
                detail: composer.detail(context: .completed, supporting: event.modeAtCompletion.displayName),
                systemImage: item.category == .gym ? "dumbbell" : (item.category == .skincareAM || item.category == .skincarePM ? "drop" : "checkmark.circle"),
                context: .completed
            ))
        }

        let timedNames = timedHomeExerciseNames()
        for session in fetch(WorkoutSession.self).filter({ !$0.isDeleted }) {
            let sets = session.setLogs.filter { !$0.isDeleted }
            let top = sets.max(by: { $0.weightKg < $1.weightKg })
            // A home log has no split (`.rest`) and no weight: "Plank · 30 s, Squats · 12 reps".
            let split = session.splitDay == .rest && !sets.isEmpty ? [] : [session.splitDay.displayName]
            let lifts: [String]
            if let top, top.weightKg > 0 {
                lifts = ["\(top.exerciseName) \(Int(top.weightKg)) kg × \(top.reps)"]
            } else {
                let firsts = Dictionary(grouping: sets, by: \.exerciseName).compactMap { $0.value.min { $0.setNumber < $1.setNumber } }
                lifts = firsts.sorted { $0.exerciseName < $1.exerciseName }.map {
                    "\($0.exerciseName) · \(ParsedEntry.amount($0.reps, isTimed: timedNames.contains($0.exerciseName)))"
                }
            }
            let supporting = (split + (lifts.isEmpty ? [] : [lifts.joined(separator: ", ")])).joined(separator: " · ")
            facts.append(HistoryEntry(
                id: session.id,
                filter: .gym,
                date: session.date,
                title: "Workout",
                detail: composer.detail(context: .logged, supporting: supporting),
                systemImage: "figure.strengthtraining.traditional",
                context: .logged,
                workoutSessionID: session.id
            ))
        }

        for log in fetch(SkincareNightLog.self).filter({ !$0.isDeleted }) {
            facts.append(HistoryEntry(
                id: log.id,
                filter: .skincare,
                date: log.date,
                title: "PM active",
                detail: composer.detail(context: .logged, supporting: log.activeUsed ?? "No active"),
                systemImage: "drop.fill",
                context: .logged
            ))
        }

        let tasks = fetch(PeriodicTask.self).filter { !$0.isDeleted }
        let taskByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for event in fetch(PeriodicTaskCompletionEvent.self).filter({ $0.syncStatus != .pendingDelete }) {
            facts.append(HistoryEntry(
                id: event.id,
                filter: .periodicTasks,
                date: event.completedAt,
                title: taskByID[event.periodicTaskID]?.title ?? "Task",
                detail: composer.detail(context: .completed, supporting: ""),
                systemImage: "house",
                context: .completed,
                periodicTaskID: event.periodicTaskID
            ))
        }

        for entry in fetch(WeightEntry.self).filter({ !$0.isDeleted }) {
            facts.append(HistoryEntry(
                id: entry.id,
                filter: .weight,
                date: entry.date,
                title: "Weight",
                detail: composer.detail(context: .logged, supporting: String(format: "%.1f kg", entry.weightKg)),
                systemImage: "scalemass",
                context: .logged
            ))
        }

        let steps = Dictionary(
            fetch(RoutineStep.self).filter { !$0.isDeleted }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for event in fetch(RoutineCompletionEvent.self).filter({ $0.syncStatus != .pendingDelete }) {
            guard let step = steps[event.routineStepID] else { continue }
            facts.append(HistoryEntry(
                id: event.id,
                filter: .skincare,
                date: event.completedAt,
                title: step.title,
                detail: composer.detail(context: .completed, supporting: step.category == .skincarePM ? "Evening" : "Morning"),
                systemImage: "drop",
                context: .completed
            ))
        }

        for event in activeActivityEvents() {
            let context: HistoryEventContext = event.kind == .corrected ? .corrected : .completed
            let supporting: String
            if event.kind == .corrected {
                supporting = "Planned: \(event.plannedTitle) · Actual: \(event.actualTitle)"
            } else {
                supporting = event.plannedTitle
            }
            facts.append(HistoryEntry(
                id: event.id,
                filter: .schedule,
                date: event.occurredAt,
                title: event.kind == .corrected ? event.actualTitle : event.plannedTitle,
                detail: composer.detail(context: context, supporting: supporting),
                systemImage: event.kind == .corrected ? "arrow.triangle.2.circlepath" : "checkmark.circle",
                context: context
            ))
        }

        let completedBlockIDs = Set(
            activeActivityEvents().filter { $0.kind == .completed }.compactMap(\.timeBlockID)
        )
        let blocks = Dictionary(
            fetch(TimeBlock.self).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let activities = Dictionary(
            fetch(Activity.self).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let planTasks = Dictionary(
            fetch(PlanTask.self).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for change in fetch(ScheduleChangeEvent.self).filter({ $0.syncStatus != .pendingDelete }) {
            if change.kind == .completed, completedBlockIDs.contains(change.timeBlockID) {
                continue
            }
            guard let context = composer.context(
                for: change.kind,
                beforeStart: change.beforeStartAt,
                afterStart: change.afterStartAt,
                calendar: clock.calendar
            ) else { continue }
            let block = blocks[change.timeBlockID]
            let title = scheduleTitle(for: block, activities: activities, planTasks: planTasks)
            facts.append(HistoryEntry(
                id: change.id,
                filter: .schedule,
                date: change.createdAt,
                title: title,
                detail: composer.detail(context: context, supporting: change.reason ?? ""),
                systemImage: "calendar",
                context: context
            ))
        }

        // Going to bed (PLAN-010), against the usual bedtime of that night.
        for (status, nightDay) in bedNights(since: .distantPast) {
            let night = sleepPlan().night(of: nightDay, calendar: clock.calendar)
            facts.append(HistoryEntry(
                id: status.id,
                filter: .all,
                date: status.startedAt,
                title: "Went to bed",
                detail: "\(BedtimeLog.comparison(wentToBed: status.startedAt, usualBedtime: night.bedtime)) · usual \(night.bedtime.formatted(date: .omitted, time: .shortened))",
                systemImage: "bed.double"
            ))
        }

        return composer.compose(facts, filter: filter)
    }

    func historySnapshot(range: HistoryRange, filter: HistoryFilter) -> HistoryInsightSnapshot {
        let facts = fetchHistory(filter: .all)
        let interval = range.interval(now: clock.now, calendar: clock.calendar)
        let cadence = fetch(PeriodicTask.self)
            .filter { !$0.isDeleted }
            .map { task in
                HistoryCadenceInput(
                    id: task.id,
                    title: task.title,
                    cadenceDays: task.cadenceDays,
                    lastCompleted: task.lastCompletedDate,
                    datesInRange: completionDates(forTaskID: task.id).filter { interval.contains($0) }
                )
            }
        let timedNames = timedHomeExerciseNames()
        let workouts = fetch(WorkoutSession.self)
            .filter { !$0.isDeleted }
            .flatMap { session in
                session.setLogs.filter { !$0.isDeleted }.map { set in
                    HistoryWorkoutSample(
                        exerciseName: set.exerciseName,
                        date: session.date,
                        weightKg: set.weightKg,
                        reps: set.reps,
                        isTimed: set.weightKg == 0 && timedNames.contains(set.exerciseName)
                    )
                }
            }
        let weights = fetch(WeightEntry.self)
            .filter { !$0.isDeleted }
            .map { HistoryWeightSample(date: $0.date, weightKg: $0.weightKg) }
        let observations = SuggestionCoordinator(store: self).currentObservations()
        return HistoryInsightQuery(calendar: clock.calendar).snapshot(
            facts: facts,
            range: range,
            filter: filter,
            now: clock.now,
            cadence: cadence,
            workouts: workouts,
            weights: weights,
            observations: observations
        )
    }

    private func scheduleTitle(
        for block: TimeBlock?,
        activities: [UUID: Activity],
        planTasks: [UUID: PlanTask]
    ) -> String {
        if let activityID = block?.activityID, let activity = activities[activityID] {
            return activity.title
        }
        if let taskID = block?.planTaskID, let task = planTasks[taskID] {
            return task.title
        }
        return "Schedule"
    }

    func heatmapCounts(weeks: Int) -> [Date: Int] {
        let calendar = clock.calendar
        var counts: [Date: Int] = [:]
        let checklist = fetch(ChecklistCompletionEvent.self).filter { $0.syncStatus != .pendingDelete }
        let routine = fetch(RoutineCompletionEvent.self).filter { $0.syncStatus != .pendingDelete }
        let activity = activeActivityEvents().filter { $0.kind == .completed }
        for date in checklist.map(\.completedAt) + routine.map(\.completedAt) + activity.map(\.occurredAt) {
            let day = calendar.startOfDay(for: date)
            counts[day, default: 0] += 1
        }
        _ = weeks
        return counts
    }

    func workoutSession(id: UUID) -> WorkoutSession? {
        ((try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []).first { $0.id == id && !$0.isDeleted }
    }

    func periodicTask(id: UUID) -> PeriodicTask? {
        ((try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []).first { $0.id == id && !$0.isDeleted }
    }

    func completionDates(forTaskID id: UUID) -> [Date] {
        ((try? context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>())) ?? [])
            .filter { $0.syncStatus != .pendingDelete && $0.periodicTaskID == id }
            .map(\.completedAt)
            .sorted(by: >)
    }

    // MARK: - Private

    private func checklist(id: UUID) -> DailyChecklistItem? {
        ((try? context.fetch(FetchDescriptor<DailyChecklistItem>())) ?? []).first { $0.id == id && !$0.isSoftDeleted }
    }

    private func checklistEvents(itemID: UUID) -> [ChecklistCompletionEvent] {
        ((try? context.fetch(FetchDescriptor<ChecklistCompletionEvent>())) ?? [])
            .filter { $0.checklistItemID == itemID }
    }

    private func taskEvents(taskID: UUID) -> [PeriodicTaskCompletionEvent] {
        ((try? context.fetch(FetchDescriptor<PeriodicTaskCompletionEvent>())) ?? [])
            .filter { $0.periodicTaskID == taskID }
    }

    private func recomputeChecklist(_ item: DailyChecklistItem) {
        StreakMath.recompute(item: item, events: checklistEvents(itemID: item.id))
    }

    private func recomputeTask(_ task: PeriodicTask) {
        StreakMath.recompute(task: task, events: taskEvents(taskID: task.id))
    }

    func save(_ operation: String = #function) {
        context.saveLogged(operation)
    }

    private func markDeleted(_ event: ChecklistCompletionEvent) {
        event.isDeleted = true
        event.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        event.updatedAt = clock.now
    }

    private func markDeleted(_ event: PeriodicTaskCompletionEvent) {
        event.isDeleted = true
        event.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        event.updatedAt = clock.now
    }
}
