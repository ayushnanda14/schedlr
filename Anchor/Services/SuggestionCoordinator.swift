import Foundation
import SwiftData

@MainActor
struct SuggestionCoordinator {
    let store: LocalSwiftDataStore
    private let observationEngine: ObservationEngine
    private let suggestionEngine = SuggestionEngine()

    init(store: LocalSwiftDataStore) {
        self.store = store
        self.observationEngine = ObservationEngine(calendar: store.clock.calendar)
    }

    var clock: any AnchorClock { store.clock }
    var calendar: Calendar { clock.calendar }
    var now: Date { clock.now }

    func evaluate() -> RoutineSuggestion? {
        let observations = currentObservations()
        let context = decisionContext()
        guard var suggestion = suggestionEngine.suggest(observations: observations, context: context) else {
            expireStalePending(context: context, qualifying: Set(observations.map(\.targetKey)))
            return nil
        }
        let subject = suggestion.subject
        suggestion = upsertPending(suggestion, observations: observations)
        // The record doesn't store the subject; it comes from the evidence each time.
        suggestion.subject = subject
        expireStalePending(context: context, qualifying: Set(observations.map(\.targetKey)))
        return suggestion
    }

    func currentObservations() -> [RoutineObservation] {
        observationEngine.observe(facts: gatherFacts(), now: now)
    }

    func accept(
        _ suggestion: RoutineSuggestion,
        editedGymHour: Int? = nil,
        editedGymMinute: Int? = nil,
        editedSnoozeMinutes: Int? = nil,
        editedSubject: ObservationSubject? = nil
    ) -> UndoToken {
        let observations = currentObservations()
        let record = upsertPending(suggestion, observations: observations)
        let proposed = suggestion.subject ?? observations.first { $0.kind == suggestion.observationKind }?.subject
        let target = suggestion.observationKind.targetKey(proposed)
        // An edit may change the value, never which goal or reminder type it is about.
        let edited = editedSubject.flatMap { Self.sameTarget($0, proposed) ? $0 : nil }
        let subject = edited ?? proposed
        guard let stored = suggestionRecord(id: record.id) else {
            return UndoToken(message: "Saved.", kind: .learnedPreference(record.id))
        }

        let prefs = notificationPreferences()
        var rollback = PreferenceRollback()
        switch suggestion.observationKind {
        case .morningGymConsistency:
            let targetHour = editedGymHour ?? (prefs.gymHour > 9 ? SuggestionPolicy.defaultMorningGymHour : prefs.gymHour)
            let targetMinute = editedGymMinute ?? (editedGymHour == nil ? prefs.gymMinute : 0)
            if targetHour != prefs.gymHour || targetMinute != prefs.gymMinute {
                rollback.gymHour = prefs.gymHour
                rollback.gymMinute = prefs.gymMinute
                prefs.gymHour = targetHour
                prefs.gymMinute = targetMinute
                prefs.markDirty(at: now)
            }
        case .eveningSchedulePressure:
            break
        case .repeatedSnooze:
            let targetSnooze = editedSnoozeMinutes ?? max(prefs.snoozeMinutes, SuggestionPolicy.defaultSnoozeMinutes)
            if prefs.batchLowPriority != true || prefs.snoozeMinutes != targetSnooze {
                rollback.batchLowPriority = prefs.batchLowPriority
                rollback.snoozeMinutes = prefs.snoozeMinutes
                prefs.batchLowPriority = true
                prefs.snoozeMinutes = targetSnooze
                prefs.markDirty(at: now)
            }
        case .sessionOverrun, .timeOfDayFit, .workoutAfterLateWork, .ignoredReminders:
            if let proposed, goalChangedSince(proposed) {
                // You changed the goal after this was shown: apply nothing and leave the
                // suggestion pending, so Today re-checks it against the new value.
                return UndoToken(message: SuggestionCopy.goalChanged, kind: .learnedPreference(stored.id))
            }
            rollback = applyExecutionChange(subject)
            if rollback.isEmpty {
                // The goal is gone or already set this way: nothing to learn or undo. Set the
                // suggestion aside like Not now, without saying anything was saved.
                stored.status = .dismissed
                stored.suppressedUntil = calendar.date(byAdding: .day, value: SuggestionPolicy.suppressionDays, to: now)
                stored.markDirty(at: now)
                logResponse(suggestionID: stored.id, kind: .dismissed)
                store.save()
                return UndoToken(message: SuggestionCopy.nothingToChange, kind: .learnedPreference(stored.id))
            }
        }

        if proposed != nil { rollback.targetKey = target }
        stored.status = .accepted
        stored.rollbackJSON = rollback.json
        stored.suppressedUntil = nil
        stored.markDirty(at: now)

        upsertPreference(
            key: suggestion.preferenceKey,
            target: target,
            explanation: suggestion.reason,
            rollbackJSON: rollback.json,
            sourceSuggestionID: stored.id
        )
        let wasEdited = editedGymHour != nil || editedSnoozeMinutes != nil || (edited != nil && edited != proposed)
        logResponse(suggestionID: stored.id, kind: wasEdited ? .edited : .accepted)
        store.save()
        NotificationScheduler.refreshSoon(context: store.context)

        return UndoToken(
            message: "Saved. You can undo this.",
            kind: .learnedPreference(stored.id)
        )
    }

    func dismiss(_ suggestion: RoutineSuggestion) {
        let stored = upsertPending(suggestion, observations: currentObservations())
        guard let record = suggestionRecord(id: stored.id) else { return }
        record.status = .dismissed
        record.suppressedUntil = calendar.date(byAdding: .day, value: SuggestionPolicy.suppressionDays, to: now)
        record.markDirty(at: now)
        logResponse(suggestionID: record.id, kind: .dismissed)
        store.save()
    }

    func undoAccept(suggestionID: UUID) {
        guard let record = suggestionRecord(id: suggestionID) else { return }
        restoreRollback(PreferenceRollback.parse(record.rollbackJSON))
        if let preference = learnedPreferences().first(where: { $0.sourceSuggestionID == suggestionID }) {
            markDeleted(preference)
        }
        record.status = .undone
        record.suppressedUntil = calendar.date(byAdding: .day, value: SuggestionPolicy.suppressionDays, to: now)
        record.markDirty(at: now)
        logResponse(suggestionID: record.id, kind: .undone)
        store.save()
        NotificationScheduler.refreshSoon(context: store.context)
    }

    /// Resets every accepted change of this kind.
    func resetPreference(_ key: LearnedPreferenceKey) {
        for preference in learnedPreferences() where preference.key == key {
            reset(preference)
        }
    }

    /// Resets one accepted change (Insights lists each separately).
    func reset(_ preference: LearnedPreference) {
        restoreRollback(PreferenceRollback.parse(preference.rollbackJSON))
        markDeleted(preference)
        if let suggestionID = preference.sourceSuggestionID,
           let record = suggestionRecord(id: suggestionID) {
            record.status = .undone
            record.markDirty(at: now)
        }
        store.save()
        NotificationScheduler.refreshSoon(context: store.context)
    }

    func resetAllLearnedAssumptions() {
        for preference in learnedPreferences() {
            restoreRollback(PreferenceRollback.parse(preference.rollbackJSON))
            markDeleted(preference)
        }
        for record in suggestionRecords() where record.status == .accepted {
            record.status = .undone
            record.markDirty(at: now)
        }
        store.save()
        NotificationScheduler.refreshSoon(context: store.context)
    }

    func learnedPreferences() -> [LearnedPreference] {
        suggestionFetch(LearnedPreference.self)
            .filter { isActive($0) && $0.isEnabled }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func suggestionPreferences() -> SuggestionPreferences {
        if let existing = suggestionFetch(SuggestionPreferences.self).first(where: { isActive($0) }) {
            return existing
        }
        let prefs = SuggestionPreferences(createdAt: now)
        store.context.insert(prefs)
        store.save()
        return prefs
    }

    func notificationPreferences() -> NotificationPreferences {
        NotificationScheduler.ensurePreferences(in: store.context)
    }

    func persistSuggestionPreferences() {
        let prefs = suggestionPreferences()
        prefs.markDirty(at: now)
        store.save()
    }

    private func gatherFacts() -> ObservationFacts {
        ObservationFacts(
            gymCompletions: gymCompletionDates(),
            eveningPressureAt: eveningPressureDates(),
            snoozesAt: snoozeDates(),
            lowPriorityCompletionsAt: lowPriorityCompletionDates(),
            execution: store.executionFacts(now: now)
        )
    }

    private func gymCompletionDates() -> [Date] {
        var dates: [Date] = []
        for session in suggestionFetch(WorkoutSession.self) where isActive(session) && session.splitDay != .rest {
            dates.append(session.date)
        }

        let gymItemIDs = Set(
            suggestionFetch(DailyChecklistItem.self)
                .filter { isActive($0) && $0.category == .gym && $0.title.localizedCaseInsensitiveContains("gym session") }
                .map(\.id)
        )
        for event in suggestionFetch(ChecklistCompletionEvent.self) where isActive(event) && gymItemIDs.contains(event.checklistItemID) {
            dates.append(event.completedAt)
        }

        for event in suggestionFetch(ActivityCompletionEvent.self)
            where isActive(event) && event.kind == .completed
                && (event.plannedTitle.localizedCaseInsensitiveContains("gym") || event.plannedTitle.localizedCaseInsensitiveContains("workout")) {
            dates.append(event.occurredAt)
        }
        return dates
    }

    private func eveningPressureDates() -> [Date] {
        var dates: [Date] = []
        for change in suggestionFetch(ScheduleChangeEvent.self) where isActive(change) {
            let hour = calendar.component(.hour, from: change.createdAt)
            guard hour >= SuggestionPolicy.eveningPressureHour else { continue }
            let deferred: Bool
            if change.kind == .moved, let before = change.beforeStartAt, let after = change.afterStartAt {
                deferred = !calendar.isDate(before, inSameDayAs: after) && after > before
            } else {
                deferred = false
            }
            if deferred || change.kind == .cancelled {
                dates.append(change.createdAt)
            }
        }
        for exception in suggestionFetch(DayException.self) where isActive(exception) && exception.kind == .workRanLate {
            let startHour = calendar.component(.hour, from: exception.startAt)
            let endHour = calendar.component(.hour, from: exception.endAt)
            if startHour >= SuggestionPolicy.eveningPressureHour || endHour >= SuggestionPolicy.eveningPressureHour {
                dates.append(exception.startAt)
            }
        }
        return dates
    }

    private func snoozeDates() -> [Date] {
        suggestionFetch(ActionEvent.self)
            .filter { isActive($0) && $0.kind == .snoozed && isLowPriorityReminder($0.relatedRecordType) }
            .map(\.occurredAt)
    }

    private func lowPriorityCompletionDates() -> [Date] {
        suggestionFetch(ActionEvent.self)
            .filter { isActive($0) && $0.kind == .completed && isLowPriorityReminder($0.relatedRecordType) }
            .map(\.occurredAt)
    }

    private func isLowPriorityReminder(_ type: String) -> Bool {
        if type.isEmpty { return true }
        return type == NotificationKind.movement.rawValue
            || type == NotificationKind.periodicTask.rawValue
            || type == NotificationKind.periodicTaskBatch.rawValue
    }

    private func decisionContext() -> SuggestionContext {
        let prefs = notificationPreferences()
        let types = suggestionPreferences()
        var suppressed: [String: Date] = [:]
        for record in suggestionRecords() {
            if let until = record.suppressedUntil, until > now {
                let key = targetKey(of: record)
                suppressed[key] = max(suppressed[key] ?? until, until)
            }
        }
        return SuggestionContext(
            now: now,
            acceptedTargets: Set(learnedPreferences().map(targetKey(of:))),
            suppressedUntilByTarget: suppressed,
            enabledKinds: types.enabledKinds,
            gymHour: prefs.gymHour,
            gymMinute: prefs.gymMinute,
            batchLowPriority: prefs.batchLowPriority,
            snoozeMinutes: prefs.snoozeMinutes
        )
    }

    @discardableResult
    private func upsertPending(_ suggestion: RoutineSuggestion, observations: [RoutineObservation]) -> RoutineSuggestion {
        let target = suggestion.targetKey
        // Only this target's evidence: another goal's would be the wrong counts.
        let evidence = observations.first(where: { $0.targetKey == target })?.evidence
            ?? (suggestion.subject == nil ? observations.first(where: { $0.kind == suggestion.observationKind })?.evidence : nil)
        if let existing = suggestionRecords().first(where: {
            $0.observationKind == suggestion.observationKind && $0.status == .pending && targetKey(of: $0) == target
        }) {
            existing.title = suggestion.title
            existing.reason = suggestion.reason
            existing.confidence = suggestion.confidence
            existing.confidenceCopy = suggestion.confidenceCopy
            existing.proposedAction = suggestion.proposedAction
            existing.supportingCount = evidence?.supportingCount ?? existing.supportingCount
            existing.contraryCount = evidence?.contraryCount ?? existing.contraryCount
            existing.sampleCount = evidence?.sampleCount ?? existing.sampleCount
            existing.markDirty(at: now)
            store.save()
            return existing.asSuggestion()
        }

        let record = RoutineSuggestionRecord(
            id: suggestion.id,
            observationKind: suggestion.observationKind,
            title: suggestion.title,
            reason: suggestion.reason,
            confidence: suggestion.confidence,
            confidenceCopy: suggestion.confidenceCopy,
            proposedAction: suggestion.proposedAction,
            preferenceKey: suggestion.preferenceKey,
            supportingCount: evidence?.supportingCount ?? 0,
            contraryCount: evidence?.contraryCount ?? 0,
            sampleCount: evidence?.sampleCount ?? 0,
            createdAt: now
        )
        if suggestion.subject != nil {
            var payload = PreferenceRollback()
            payload.targetKey = target
            record.rollbackJSON = payload.json
        }
        store.context.insert(record)
        store.save()
        return record.asSuggestion()
    }

    private func expireStalePending(context: SuggestionContext, qualifying: Set<String>) {
        for record in suggestionRecords() where record.status == .pending {
            let kind = record.observationKind
            let target = targetKey(of: record)
            let stillEligible = qualifying.contains(target)
                && context.enabledKinds.contains(kind)
                && !context.acceptedTargets.contains(target)
                && !context.acceptedTargets.contains(kind.wholePatternKey)
            if !stillEligible {
                record.status = .dismissed
                record.markDirty(at: now)
            }
        }
        store.save()
    }

    private func upsertPreference(
        key: LearnedPreferenceKey,
        target: String,
        explanation: String,
        rollbackJSON: String,
        sourceSuggestionID: UUID
    ) {
        if let existing = learnedPreferences().first(where: { $0.key == key && targetKey(of: $0) == target }) {
            existing.isEnabled = true
            existing.explanation = explanation
            existing.rollbackJSON = rollbackJSON
            existing.sourceSuggestionID = sourceSuggestionID
            existing.markDirty(at: now)
            return
        }
        let preference = LearnedPreference(
            key: key,
            rollbackJSON: rollbackJSON,
            sourceSuggestionID: sourceSuggestionID,
            explanation: explanation,
            createdAt: now
        )
        store.context.insert(preference)
    }

    private func restoreRollback(_ rollback: PreferenceRollback) {
        guard !rollback.isEmpty else { return }
        if let goalID = rollback.goalID, let goal = activeGoal(goalID) {
            // Only while the goal still has what accept set: an edit you made since is kept.
            if let minutes = rollback.goalSessionMinutes, goal.sessionMinutes == rollback.appliedSessionMinutes {
                goal.sessionMinutes = minutes
            }
            if let raw = rollback.goalPreferredTimeRaw, let time = GoalPreferredTime(rawValue: raw),
               goal.preferredTime.rawValue == rollback.appliedPreferredTimeRaw {
                goal.preferredTime = time
            }
            goal.markDirty(at: now)
        }
        let prefs = notificationPreferences()
        if let hour = rollback.gymHour { prefs.gymHour = hour }
        if let minute = rollback.gymMinute { prefs.gymMinute = minute }
        if let batch = rollback.batchLowPriority { prefs.batchLowPriority = batch }
        if let snooze = rollback.snoozeMinutes { prefs.snoozeMinutes = snooze }
        if let raw = rollback.reminderKindRaw, let kind = NotificationKind(rawValue: raw), let enabled = rollback.reminderEnabled,
           reminderEnabled(kind, in: prefs) != enabled {
            setReminder(kind, enabled: enabled, in: prefs)
        }
        prefs.markDirty(at: now)
    }

    /// PLAN-008: applies what an execution suggestion proposes and returns how to undo it. A goal
    /// that is gone, or already changed to the proposed value, changes nothing.
    private func applyExecutionChange(_ subject: ObservationSubject?) -> PreferenceRollback {
        var rollback = PreferenceRollback()
        switch subject {
        case let .goalSessionMinutes(goalID, _, _, to):
            guard let goal = activeGoal(goalID), goal.sessionMinutes != to else { break }
            rollback.goalID = goalID
            rollback.goalSessionMinutes = goal.sessionMinutes
            rollback.appliedSessionMinutes = to
            goal.sessionMinutes = to
            goal.markDirty(at: now)
        case let .goalPreferredTime(goalID, _, _, to):
            guard let goal = activeGoal(goalID), goal.preferredTime != to else { break }
            rollback.goalID = goalID
            rollback.goalPreferredTimeRaw = goal.preferredTime.rawValue
            rollback.appliedPreferredTimeRaw = to.rawValue
            goal.preferredTime = to
            goal.markDirty(at: now)
        case let .reminderKind(kind):
            let prefs = notificationPreferences()
            guard reminderEnabled(kind, in: prefs) else { break }
            rollback.reminderKindRaw = kind.rawValue
            rollback.reminderEnabled = true
            setReminder(kind, enabled: false, in: prefs)
            prefs.markDirty(at: now)
        case nil:
            break
        }
        return rollback
    }

    static func sameTarget(_ lhs: ObservationSubject, _ rhs: ObservationSubject?) -> Bool {
        switch (lhs, rhs) {
        case let (.goalSessionMinutes(a, _, _, _), .goalSessionMinutes(b, _, _, _)?): return a == b
        case let (.goalPreferredTime(a, _, _, _), .goalPreferredTime(b, _, _, _)?): return a == b
        case let (.reminderKind(a), .reminderKind(b)?): return a == b
        default: return false
        }
    }

    /// The token `accept` returns when nothing changed: Today shows it as a note, without Undo.
    static func changedNothing(_ token: UndoToken) -> Bool {
        token.message == SuggestionCopy.nothingToChange || token.message == SuggestionCopy.goalChanged
    }

    static func goalChanged(_ token: UndoToken) -> Bool {
        token.message == SuggestionCopy.goalChanged
    }

    /// The goal no longer has the value the suggestion showed as "now", nor the proposed one.
    /// A goal that's gone is left to `applyExecutionChange`, which then changes nothing.
    private func goalChangedSince(_ subject: ObservationSubject) -> Bool {
        switch subject {
        case let .goalSessionMinutes(goalID, _, from, to):
            guard let goal = activeGoal(goalID) else { return false }
            return goal.sessionMinutes != from && goal.sessionMinutes != to
        case let .goalPreferredTime(goalID, _, from, to):
            guard let goal = activeGoal(goalID) else { return false }
            return goal.preferredTime != from && goal.preferredTime != to
        case .reminderKind:
            return false
        }
    }

    private func activeGoal(_ id: UUID) -> Goal? {
        suggestionFetch(Goal.self).first { $0.id == id && isActive($0) }
    }

    private func reminderEnabled(_ kind: NotificationKind, in prefs: NotificationPreferences) -> Bool {
        switch kind {
        case .gym: return prefs.gymEnabled
        case .movement: return prefs.movementEnabled
        case .periodicTask, .periodicTaskBatch: return prefs.periodicTasksEnabled
        case .timeBlock: return prefs.blockRemindersEnabled
        case .morningBriefing: return prefs.briefingEnabled
        default: return false
        }
    }

    private func setReminder(_ kind: NotificationKind, enabled: Bool, in prefs: NotificationPreferences) {
        switch kind {
        case .gym: prefs.gymEnabled = enabled
        case .movement: prefs.movementEnabled = enabled
        case .periodicTask, .periodicTaskBatch: prefs.periodicTasksEnabled = enabled
        case .timeBlock: prefs.blockRemindersEnabled = enabled
        case .morningBriefing: prefs.briefingEnabled = enabled
        default: break
        }
    }

    private func logResponse(suggestionID: UUID, kind: SuggestionResponseKind) {
        store.context.insert(SuggestionResponseEvent(
            suggestionID: suggestionID,
            kind: kind,
            occurredAt: now
        ))
    }

    /// A record's pattern and target; a record from before targets stands for the whole pattern.
    private func targetKey(of record: RoutineSuggestionRecord) -> String {
        PreferenceRollback.parse(record.rollbackJSON).targetKey ?? record.observationKind.wholePatternKey
    }

    /// An accepted change's pattern and target; one from before targets silences the whole pattern.
    private func targetKey(of preference: LearnedPreference) -> String {
        if let target = PreferenceRollback.parse(preference.rollbackJSON).targetKey { return target }
        return ObservationKind.allCases.first { $0.preferenceKey == preference.key }?.wholePatternKey
            ?? preference.key.rawValue
    }

    private func suggestionRecord(id: UUID) -> RoutineSuggestionRecord? {
        suggestionRecords().first(where: { $0.id == id })
    }

    private func suggestionRecords() -> [RoutineSuggestionRecord] {
        suggestionFetch(RoutineSuggestionRecord.self).filter { isActive($0) }
    }

    private func suggestionFetch<T: PersistentModel>(_ type: T.Type) -> [T] {
        store.fetch(type)
    }

    private func isActive(_ record: any SyncableRecord) -> Bool {
        !record.isDeleted && record.syncStatus != .pendingDelete
    }

    private func markDeleted(_ record: any SyncableRecord) {
        record.isDeleted = true
        record.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        record.updatedAt = now
    }
}
