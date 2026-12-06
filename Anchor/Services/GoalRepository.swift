import Foundation
import SwiftData

/// What you enter when creating or editing a goal (PLAN-006).
struct GoalDraft: Equatable, Sendable {
    var title: String
    var kind: GoalKind
    var weeklySessions: Int
    var sessionMinutes: Int
    var preferredTime: GoalPreferredTime = .any
    /// A set start time in minutes after midnight, or nil.
    var preferredStartMinute: Int?
    var fixedWeekdays: [Int] = []
    var targetDate: Date?
    var notes: String?
    /// Topics to create with a new goal, in order. Ignored on edit.
    var topicTitles: [String] = []

    static let sessionRange = 1...14
    static let minutesRange = 10...240

    /// The interview-preparation preset (Proposed in PLAN-006; every topic can be edited or removed).
    static func interviewPreparation(targetDate: Date? = nil) -> GoalDraft {
        GoalDraft(
            title: "Interview preparation",
            kind: .interviewPrep,
            weeklySessions: 4,
            sessionMinutes: 60,
            preferredTime: .morning,
            targetDate: targetDate,
            topicTitles: [
                "Arrays and strings",
                "Linked lists",
                "Trees and graphs",
                "Dynamic programming",
                "System design basics",
                "System design practice",
                "Behavioural stories",
            ]
        )
    }
}

enum GoalRepositoryError: Error, Equatable {
    case emptyTitle
    case invalidTarget
    case notFound
}

extension LocalSwiftDataStore {
    // MARK: - Goals

    // Soft deletes are read from the sync status, as elsewhere in the store: `isDeleted` is
    // shadowed by SwiftData's own `PersistentModel.isDeleted` when read in code.

    /// Live goals in your order. Archived ones only when asked.
    func fetchGoals(includeArchived: Bool = false) -> [Goal] {
        fetch(Goal.self)
            .filter { $0.syncStatus != .pendingDelete && (includeArchived || !$0.isArchived) }
            .sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    func goal(id: UUID) -> Goal? {
        fetch(Goal.self).first { $0.id == id && $0.syncStatus != .pendingDelete }
    }

    /// Creates the goal, its activity (which owns its sessions' time blocks) and its topics.
    @discardableResult
    func createGoal(_ draft: GoalDraft) throws -> Goal {
        let title = try validated(draft)
        let activity = Activity(title: title, kind: draft.kind.activityKind, isFixed: false, createdAt: clock.now)
        context.insert(activity)
        let goal = Goal(
            title: title,
            kind: draft.kind,
            weeklySessions: draft.weeklySessions,
            sessionMinutes: draft.sessionMinutes,
            preferredTime: draft.preferredTime,
            fixedWeekdays: normalizedWeekdays(draft.fixedWeekdays),
            targetDate: draft.targetDate,
            notes: draft.notes,
            sortOrder: (fetchGoals(includeArchived: true).map(\.sortOrder).max() ?? -1) + 1,
            createdAt: clock.now
        )
        goal.activityID = activity.id
        goal.preferredStartMinute = draft.preferredStartMinute
        context.insert(goal)
        for (index, topic) in draft.topicTitles.enumerated() {
            let trimmed = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            context.insert(GoalTopic(goalID: goal.id, title: trimmed, sortOrder: index, createdAt: clock.now))
        }
        context.saveLogged()
        return goal
    }

    /// Updates the goal's settings; its activity's title and kind follow. Planned sessions stay
    /// where they are; the next plan uses the new target.
    func updateGoal(_ goal: Goal, with draft: GoalDraft) throws {
        let title = try validated(draft)
        goal.title = title
        goal.kind = draft.kind
        goal.weeklySessions = draft.weeklySessions
        goal.sessionMinutes = draft.sessionMinutes
        goal.preferredTime = draft.preferredTime
        goal.preferredStartMinute = draft.preferredStartMinute
        goal.fixedWeekdays = normalizedWeekdays(draft.fixedWeekdays)
        goal.targetDate = draft.targetDate
        goal.notes = draft.notes
        touch(goal)
        if let activity = goal.activityID.flatMap({ activity(id: $0) }) {
            activity.title = title
            activity.kind = draft.kind.activityKind
            touch(activity)
        }
        saveGoalChanges()
    }

    func setGoalTodayOffers(_ goal: Goal, _ enabled: Bool) {
        goal.todayOffersEnabled = enabled
        touch(goal)
        context.saveLogged()
    }

    func setGoalArchived(_ goal: Goal, _ archived: Bool) {
        goal.isArchived = archived
        touch(goal)
        saveGoalChanges()
    }

    /// Soft-deletes the goal, its topics, milestones and sessions that haven't started. Past
    /// sessions stay in your history.
    func deleteGoal(_ goal: Goal) {
        let now = clock.now
        softDelete(goal)
        for topic in fetchTopics(goalID: goal.id) { softDelete(topic) }
        for milestone in fetchMilestones(goalID: goal.id) { softDelete(milestone) }
        for block in goalBlocks(goalID: goal.id) where block.startAt > now {
            // Concrete mutation, as the schedule repository does for blocks.
            block.isDeleted = true
            block.syncStatusRaw = SyncStatus.pendingDelete.rawValue
            block.updatedAt = now
        }
        saveGoalChanges()
    }

    // MARK: - Topics and milestones

    func fetchTopics(goalID: UUID) -> [GoalTopic] {
        fetch(GoalTopic.self)
            .filter { $0.goalID == goalID && $0.syncStatus != .pendingDelete }
            .sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    @discardableResult
    func addTopic(to goal: Goal, title: String) throws -> GoalTopic {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GoalRepositoryError.emptyTitle }
        let order = (fetchTopics(goalID: goal.id).map(\.sortOrder).max() ?? -1) + 1
        let topic = GoalTopic(goalID: goal.id, title: trimmed, sortOrder: order, createdAt: clock.now)
        context.insert(topic)
        context.saveLogged()
        return topic
    }

    func setTopicConfident(_ topic: GoalTopic, _ confident: Bool) {
        topic.isConfident = confident
        touch(topic)
        context.saveLogged()
    }

    func deleteTopic(_ topic: GoalTopic) {
        softDelete(topic)
        context.saveLogged()
    }

    /// Topics with what completed sessions say about them: how often and when last studied.
    func topicSnapshots(goalID: UUID) -> [GoalTopicSnapshot] {
        let completed = completedGoalSessions(goalID: goalID)
        return fetchTopics(goalID: goalID).map { topic in
            let studies = completed.filter { $0.block.goalTopicID == topic.id }
            return GoalTopicSnapshot(
                id: topic.id,
                title: topic.title,
                sortOrder: topic.sortOrder,
                lastStudiedAt: studies.map(\.completedAt).max(),
                studyCount: studies.count,
                isConfident: topic.isConfident
            )
        }
    }

    /// Every live topic's title, for showing goal sessions in Today.
    func goalTopicTitles() -> [UUID: String] {
        Dictionary(
            fetch(GoalTopic.self).filter { $0.syncStatus != .pendingDelete }.map { ($0.id, $0.title) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// Saves what you noted after a session, e.g. how a mock interview went (P4-E).
    func setCompletionNote(eventID: UUID, note: String) {
        guard let event = activeActivityEvents().first(where: { $0.id == eventID }) else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        event.note = trimmed.isEmpty ? nil : trimmed
        event.updatedAt = clock.now
        context.saveLogged()
    }

    /// Notes left after this goal's sessions, newest first.
    func sessionNotes(goalID: UUID) -> [(date: Date, kind: GoalSessionKind?, note: String)] {
        let blocks = Dictionary(goalBlocks(goalID: goalID).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return activeActivityEvents()
            .compactMap { event in
                guard let id = event.timeBlockID, let block = blocks[id], let note = event.note else { return nil }
                return (event.occurredAt, block.goalSessionKind, note)
            }
            .sorted { $0.date > $1.date }
    }

    func fetchMilestones(goalID: UUID) -> [GoalMilestone] {
        fetch(GoalMilestone.self)
            .filter { $0.goalID == goalID && $0.syncStatus != .pendingDelete }
            .sorted { ($0.sortOrder, $0.createdAt) < ($1.sortOrder, $1.createdAt) }
    }

    @discardableResult
    func addMilestone(to goal: Goal, title: String, targetDate: Date? = nil) throws -> GoalMilestone {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GoalRepositoryError.emptyTitle }
        let order = (fetchMilestones(goalID: goal.id).map(\.sortOrder).max() ?? -1) + 1
        let milestone = GoalMilestone(goalID: goal.id, title: trimmed, targetDate: targetDate, sortOrder: order, createdAt: clock.now)
        context.insert(milestone)
        context.saveLogged()
        return milestone
    }

    func setMilestoneDone(_ milestone: GoalMilestone, _ done: Bool) {
        milestone.completedAt = done ? clock.now : nil
        touch(milestone)
        context.saveLogged()
    }

    func deleteMilestone(_ milestone: GoalMilestone) {
        softDelete(milestone)
        context.saveLogged()
    }

    // MARK: - Sessions and progress

    /// The goal's live time blocks (sessions), any time.
    func goalBlocks(goalID: UUID) -> [TimeBlock] {
        fetch(TimeBlock.self)
            .filter { $0.goalID == goalID && $0.syncStatus != .pendingDelete }
            .sorted { $0.startAt < $1.startAt }
    }

    /// This week's sessions with whether each was done (P4-D). For the fitness goal, a workout
    /// logged in the Workout screen counts too: it marks that day's session done, and a day
    /// trained without a planned session counts as a session of its own (P4-F).
    func goalSessionRecords(for goal: Goal, in week: DateInterval) -> [GoalSessionRecord] {
        let done = completedBlockIDs()
        let calendar = clock.calendar
        let trained = goal.kind == .fitness ? trainedDays(in: week) : []
        let blocks = goalBlocks(goalID: goal.id).filter { $0.startAt < week.end && $0.endAt > week.start }
        var records = blocks.map { block in
            GoalSessionRecord(
                blockID: block.id,
                startAt: block.startAt,
                endAt: block.endAt,
                isCompleted: done.contains(block.id) || trained.contains(calendar.startOfDay(for: block.startAt))
            )
        }
        let plannedDays = Set(blocks.map { calendar.startOfDay(for: $0.startAt) })
        for day in trained.subtracting(plannedDays) {
            records.append(GoalSessionRecord(
                blockID: UUID(),
                startAt: day,
                endAt: day.addingTimeInterval(TimeInterval(goal.sessionMinutes * 60)),
                isCompleted: true
            ))
        }
        return records.sorted { $0.startAt < $1.startAt }
    }

    func weekProgress(for goal: Goal, now: Date) -> GoalWeekProgress {
        let week = GoalWeek.interval(containing: now, calendar: clock.calendar)
        return GoalWeekProgress(
            target: goal.weeklyTarget,
            sessions: goalSessionRecords(for: goal, in: week),
            now: now
        )
    }

    /// The goal's activity, recreated if it went missing, so its sessions always have an owner.
    func ensureActivity(for goal: Goal) -> UUID {
        if let id = goal.activityID, activity(id: id) != nil { return id }
        let activity = Activity(title: goal.title, kind: goal.kind.activityKind, isFixed: false, createdAt: clock.now)
        context.insert(activity)
        goal.activityID = activity.id
        touch(goal)
        context.saveLogged()
        return activity.id
    }

    // MARK: - Fitness goal (P4-F)

    static let fitnessSeedKey = "fitness.fromGym"

    /// The fitness goal Anchor made from your gym schedule, if it still exists.
    func fitnessGoal() -> Goal? {
        fetchGoals(includeArchived: true).first { $0.seedKey == Self.fitnessSeedKey }
    }

    /// Creates the fitness goal once from the gym weekdays and gym hour, and afterwards keeps
    /// its weekdays and weekly sessions in step with the gym schedule, which stays the source
    /// (P4-F). Never recreated after you delete it. Saves nothing itself; the caller saves.
    /// Weekdays the gym schedule trains on (not Rest), sorted.
    func gymTrainingWeekdays() -> [Int] {
        Set(
            fetch(GymScheduleDay.self)
                .filter { $0.syncStatus != .pendingDelete && $0.splitDay != .rest }
                .map(\.weekday)
        ).sorted()
    }

    /// The Fitness goal rests while every gym day is Rest and comes back when one returns (your
    /// decision 2026-12-06, M1 review L6). Derived, not stored, so a pause you set never gets
    /// undone by the gym schedule.
    func isRestingFitnessGoal(_ goal: Goal) -> Bool {
        goal.seedKey == Self.fitnessSeedKey && gymTrainingWeekdays().isEmpty
    }

    /// Paused by you, or the Fitness goal resting.
    func isPaused(_ goal: Goal) -> Bool {
        goal.isArchived || isRestingFitnessGoal(goal)
    }

    func ensureFitnessGoal() {
        let gymWeekdays = gymTrainingWeekdays()
        let everMade = fetch(Goal.self).contains { $0.seedKey == Self.fitnessSeedKey }
        if let goal = fitnessGoal() {
            guard !gymWeekdays.isEmpty, goal.fixedWeekdays != gymWeekdays else { return }
            goal.fixedWeekdays = gymWeekdays
            goal.weeklySessions = gymWeekdays.count
            touch(goal)
            return
        }
        guard !everMade, !gymWeekdays.isEmpty else { return }
        let gymHour = fetch(NotificationPreferences.self).first { $0.syncStatus != .pendingDelete }?.gymHour ?? 7
        let activity = Activity(title: "Workout", kind: .exercise, isFixed: false, createdAt: clock.now)
        context.insert(activity)
        let goal = Goal(
            title: "Fitness",
            kind: .fitness,
            weeklySessions: gymWeekdays.count,
            sessionMinutes: 60,
            preferredTime: Self.preferredTime(forHour: gymHour),
            fixedWeekdays: gymWeekdays,
            sortOrder: (fetchGoals(includeArchived: true).map(\.sortOrder).max() ?? -1) + 1,
            createdAt: clock.now
        )
        goal.activityID = activity.id
        goal.preferredStartMinute = min(max(gymHour, 0), 23) * 60
        goal.seedKey = Self.fitnessSeedKey
        context.insert(goal)
    }

    static func preferredTime(forHour hour: Int) -> GoalPreferredTime {
        switch hour {
        case ..<12: return .morning
        case ..<17: return .afternoon
        default: return .evening
        }
    }

    // MARK: - Private

    // SwiftData change tracking is reliable when mutating the concrete @Model types, not through
    // the `SyncableRecord` protocol extension (as the schedule repository notes).
    private func touch(_ goal: Goal) {
        goal.updatedAt = clock.now
        goal.syncStatusRaw = SyncStatus.notSynced.rawValue
    }

    private func touch(_ topic: GoalTopic) {
        topic.updatedAt = clock.now
        topic.syncStatusRaw = SyncStatus.notSynced.rawValue
    }

    private func touch(_ milestone: GoalMilestone) {
        milestone.updatedAt = clock.now
        milestone.syncStatusRaw = SyncStatus.notSynced.rawValue
    }

    private func touch(_ activity: Activity) {
        activity.updatedAt = clock.now
        activity.syncStatusRaw = SyncStatus.notSynced.rawValue
    }

    private func softDelete(_ goal: Goal) {
        goal.isDeleted = true
        goal.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        goal.updatedAt = clock.now
    }

    private func softDelete(_ topic: GoalTopic) {
        topic.isDeleted = true
        topic.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        topic.updatedAt = clock.now
    }

    private func softDelete(_ milestone: GoalMilestone) {
        milestone.isDeleted = true
        milestone.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        milestone.updatedAt = clock.now
    }

    private func validated(_ draft: GoalDraft) throws -> String {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw GoalRepositoryError.emptyTitle }
        guard GoalDraft.sessionRange.contains(draft.weeklySessions),
              GoalDraft.minutesRange.contains(draft.sessionMinutes) else {
            throw GoalRepositoryError.invalidTarget
        }
        return title
    }

    private func normalizedWeekdays(_ weekdays: [Int]) -> [Int] {
        Set(weekdays.filter { (1...7).contains($0) }).sorted()
    }

    /// Days with a logged workout (at least one set), as the gym reminder counts them.
    private func trainedDays(in week: DateInterval) -> Set<Date> {
        Set(
            fetch(WorkoutSession.self)
                .filter { session in
                    session.syncStatus != .pendingDelete
                        && week.contains(session.date)
                        && session.setLogs.contains { $0.syncStatus != .pendingDelete }
                }
                .map { clock.calendar.startOfDay(for: $0.date) }
        )
    }

    private func completedBlockIDs() -> Set<UUID> {
        Set(activeActivityEvents().filter { $0.kind == .completed }.compactMap(\.timeBlockID))
    }

    private func completedGoalSessions(goalID: UUID) -> [(block: TimeBlock, completedAt: Date)] {
        let blocks = Dictionary(goalBlocks(goalID: goalID).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return activeActivityEvents()
            .filter { $0.kind == .completed }
            .compactMap { event in
                guard let id = event.timeBlockID, let block = blocks[id] else { return nil }
                return (block, event.occurredAt)
            }
    }

    /// Goal edits change what reminders and Today show, like schedule edits.
    private func saveGoalChanges(_ operation: String = #function) {
        context.saveLogged(operation)
        NotificationScheduler.refreshSoon(context: context)
    }
}
