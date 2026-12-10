import Foundation

struct TodayComposer {
    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func compose(
        now: Date,
        activities: [Activity],
        planTasks: [PlanTask],
        timeBlocks: [TimeBlock],
        exceptions: [DayException] = [],
        completedTimeBlockIDs: Set<UUID> = [],
        currentOverride: CurrentActivityOverride? = nil,
        goalTopicTitles: [UUID: String] = [:]
    ) -> TodaySnapshot {
        let activityByID = Dictionary(activities.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let taskByID = Dictionary(planTasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let timeline = (
            timeBlocks
                .filter { $0.startAt < $0.endAt && !completedTimeBlockIDs.contains($0.id) }
                .map { block in
                    mapTimelineItem(block: block, activityByID: activityByID, taskByID: taskByID, topicTitles: goalTopicTitles)
                }
            + exceptions.filter { $0.startAt < $0.endAt }.map(mapException)
        ).sorted { lhs, rhs in
            (lhs.startAt ?? .distantFuture) < (rhs.startAt ?? .distantFuture)
        }

        var current = timeline.first { item in
            guard let start = item.startAt, let end = item.endAt else { return false }
            return now >= start && now < end
        }
        if let existing = current, let currentOverride {
            current = apply(currentOverride, to: existing)
        }
        let next = timeline.first { item in
            guard let start = item.startAt else { return false }
            return start > now
        }
        let laterTimed = timeline.filter { item in
            guard let start = item.startAt else { return false }
            if let next, let nextStart = next.startAt { return start > nextStart }
            return start > now
        }
        let scheduledTaskIDs = Set(timeBlocks.compactMap(\.planTaskID))
        let unscheduled = planTasks
            .filter { !scheduledTaskIDs.contains($0.id) }
            .prefix(6)
            .map(mapUnscheduledTask)

        return TodaySnapshot(
            now: now,
            current: current,
            next: next,
            later: Array(laterTimed.prefix(6)) + Array(unscheduled)
        )
    }

    private func apply(_ override: CurrentActivityOverride, to item: TodayTimelineItem) -> TodayTimelineItem {
        let matchesBlock = override.timeBlockID != nil && override.timeBlockID == item.timeBlockID
        let matchesException = override.exceptionID != nil && override.exceptionID == item.exceptionID
        guard matchesBlock || matchesException else { return item }
        var updated = item
        updated.plannedTitle = override.plannedTitle
        updated.title = override.actualTitle
        updated.isCorrected = true
        updated.detail = "Planned: \(override.plannedTitle) · \(item.detail)"
        return updated
    }

    private func mapTimelineItem(
        block: TimeBlock,
        activityByID: [UUID: Activity],
        taskByID: [UUID: PlanTask],
        topicTitles: [UUID: String] = [:]
    ) -> TodayTimelineItem {
        let itemKind: TodayTimelineItem.Kind
        let title: String
        let typeLabel: String

        switch block.kind {
        case .commitment:
            itemKind = .fixedCommitment
            typeLabel = "Fixed"
            title = activityByID[block.activityID ?? UUID()]?.title ?? "Commitment"
        case .task:
            itemKind = .taskBlock
            typeLabel = "Task"
            // A goal session is owned by its goal's activity rather than a plan task (PLAN-006).
            title = taskByID[block.planTaskID ?? UUID()]?.title
                ?? activityByID[block.activityID ?? UUID()]?.title
                ?? "Scheduled task"
        case .buffer:
            itemKind = .buffer
            typeLabel = "Buffer"
            title = "Buffer"
        }

        let lockLabel = block.isLocked ? "Locked" : nil
        let range = "\(formatTime(block.startAt)) - \(formatTime(block.endAt))"
        let detailParts = [typeLabel, lockLabel, range].compactMap { $0 }

        return TodayTimelineItem(
            id: block.id,
            title: title,
            detail: detailParts.joined(separator: " · "),
            startAt: block.startAt,
            endAt: block.endAt,
            kind: itemKind,
            isLocked: block.isLocked,
            timeBlockID: block.id,
            activityID: block.activityID,
            planTaskID: block.planTaskID,
            goalContext: goalContext(block, topicTitles: topicTitles),
            goalSessionKind: block.goalID == nil ? nil : block.goalSessionKind,
            goalID: block.goalID
        )
    }

    /// "Study · Trees and graphs", "Mock interview", or nil for a block that isn't a goal session.
    private func goalContext(_ block: TimeBlock, topicTitles: [UUID: String]) -> String? {
        guard block.goalID != nil else { return nil }
        let parts = [block.goalSessionKind?.displayName, block.goalTopicID.flatMap { topicTitles[$0] }]
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }

    private func mapException(_ exception: DayException) -> TodayTimelineItem {
        TodayTimelineItem(
            id: exception.id,
            title: exception.title,
            detail: "Exception · \(exception.kind.displayName) · \(formatTime(exception.startAt)) - \(formatTime(exception.endAt))",
            startAt: exception.startAt,
            endAt: exception.endAt,
            kind: .dayException,
            isLocked: true,
            exceptionID: exception.id
        )
    }

    private func mapUnscheduledTask(_ task: PlanTask) -> TodayTimelineItem {
        TodayTimelineItem(
            id: task.id,
            title: task.title,
            detail: "Task · Unscheduled · \(task.estimatedDurationMinutes) min",
            startAt: nil,
            endAt: nil,
            kind: .taskBlock,
            isLocked: false,
            planTaskID: task.id
        )
    }

    private func formatTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

extension LocalSwiftDataStore {
    /// Today's Now, Next and Later at `now`: what Today shows and what the widgets get (PLAN-018 step 11).
    func todaySnapshot(at now: Date, profile: UserProfile) -> TodaySnapshot {
        let calendar = clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayInterval = DateInterval(start: start, end: end)

        // Away mode intentionally suppresses timeline interpretation.
        if profile.currentMode == .away {
            return TodaySnapshot(now: now, current: nil, next: nil, later: [])
        }

        let activities = fetchActivities()
        let planTasks = fetchPlanTasks(includeClosed: false)
        let blocks = fetchTimeBlocks(overlapping: dayInterval)
        let exceptions = fetchExceptions(overlapping: dayInterval)

        return TodayComposer(calendar: clock.calendar).compose(
            now: now,
            activities: activities,
            planTasks: planTasks,
            timeBlocks: blocks,
            exceptions: exceptions,
            completedTimeBlockIDs: completedTimeBlockIDs(on: now),
            currentOverride: currentActivityOverride(for: nil),
            goalTopicTitles: goalTopicTitles()
        )
    }
}
