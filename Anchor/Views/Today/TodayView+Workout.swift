import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Workout

    /// Today's lifts, logged in place; the full Workout screen is under Plan.
    var workoutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Workout")
            DisclosureGroup(isExpanded: $gymExpanded) {
                CompactGymLogger(
                    split: todaySplit,
                    exercises: exercises,
                    sessions: sessions,
                    onEnsureSession: {
                        store.ensureWorkoutSession(splitDay: todaySplit, notes: nil)
                    }
                )
                .padding(.top, AnchorSpacing.sm)
            } label: {
                AnchorRow(systemImage: "dumbbell", title: "Log today's lifts", detail: todaySplit.displayName)
            }
            .tint(AnchorColor.textSecondary)
            .accessibilityIdentifier("today.logLifts")
        }
    }

    func todaySnapshot(at now: Date, profile: UserProfile) -> TodaySnapshot {
        let calendar = store.clock.calendar
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? now
        let dayInterval = DateInterval(start: start, end: end)

        // Away mode intentionally suppresses timeline interpretation.
        if profile.currentMode == .away {
            return TodaySnapshot(now: now, current: nil, next: nil, later: [])
        }

        let activities = store.fetchActivities()
        let planTasks = store.fetchPlanTasks(includeClosed: false)
        let blocks = store.fetchTimeBlocks(overlapping: dayInterval)
        let exceptions = store.fetchExceptions(overlapping: dayInterval)

        return todayComposer.compose(
            now: now,
            activities: activities,
            planTasks: planTasks,
            timeBlocks: blocks,
            exceptions: exceptions,
            completedTimeBlockIDs: store.completedTimeBlockIDs(on: now),
            currentOverride: store.currentActivityOverride(for: nil),
            goalTopicTitles: store.goalTopicTitles()
        )
    }

    func pressureSummary(at now: Date) -> String? {
        ProposalCoordinator(repository: store, clock: store.clock)
            .currentPressure(now: now)
            .summary
    }

    func handleScheduleMutation(_ confirmation: CaptureConfirmation) {
        captureNotice = confirmation.conflictWarning ?? confirmation.summary
        undoCoordinator.clear()
        refreshProposal()
    }

    func completeChecklist(_ item: DailyChecklistItem, mode: AppMode) {
        let completing = !item.isCompletedToday()
        store.toggleChecklistItem(itemID: item.id, mode: mode)
        captureNotice = nil
        if completing {
            undoCoordinator.register(UndoToken(message: "Marked \(item.title) done", kind: .checklist(item.id)))
        } else {
            undoCoordinator.clear()
            captureNotice = "Undone"
        }
    }

    func completePeriodicTask(_ task: PeriodicTask) {
        let result = store.logPeriodicTaskCompletion(taskID: task.id)
        captureNotice = nil
        if result == .completed {
            undoCoordinator.register(UndoToken(message: "Marked \(task.title) done", kind: .periodicTask(task.id)))
        }
    }

    func completeTimelineItem(_ item: TodayTimelineItem) {
        let result = store.logActivityCompletion(item: item)
        captureNotice = nil
        if result == .completed, let event = store.latestActivityEvent(kind: .completed, matching: item) {
            undoCoordinator.register(UndoToken(message: "Marked \(item.title) done", kind: .activityEvent(event.id)))
            if item.goalSessionKind == .mockInterview {
                noteTarget = SessionNoteTarget(id: event.id, title: item.title)
            }
        }
        refreshGoalOffer()
    }

    func correctCurrent(_ item: TodayTimelineItem, _ actual: CurrentActivityKind) {
        let result = store.logActivityCorrection(item: item, actual: actual)
        captureNotice = nil
        if result == .completed, let event = store.latestActivityEvent(kind: .corrected, matching: item) {
            undoCoordinator.register(UndoToken(
                message: "\(actual.displayName) since \(store.clock.now.formatted(date: .omitted, time: .shortened))",
                kind: .activityEvent(event.id)
            ))
        }
    }

    func shift(_ item: TodayTimelineItem, _ kind: ScheduleShift) {
        let beforeStart = item.startAt
        let beforeEnd = item.endAt
        do {
            _ = try CaptureCoordinator(repository: store, clock: store.clock).shift(item, kind)
            let message: String
            switch kind {
            case .snooze: message = "Moved \(item.title) 30 minutes later"
            case .tonight: message = "Moved \(item.title) to tonight"
            case .tomorrow: message = "Moved \(item.title) to tomorrow"
            }
            undoCoordinator.register(UndoToken(
                message: message,
                kind: .scheduleShift(item: item, beforeStart: beforeStart, beforeEnd: beforeEnd)
            ))
            captureNotice = nil
            refreshProposal()
            Haptics.light()
        } catch {
            captureNotice = error.localizedDescription
        }
    }
}
