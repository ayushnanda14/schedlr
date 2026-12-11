import SwiftUI
import SwiftData

extension TodayView {

    // MARK: - Workout

    var trainingPlace: TrainingPlace { profile?.trainingPlace ?? .gym }

    /// Today's gym program.
    var todayExercises: [Exercise] {
        WorkoutProgression.program(exercises, split: todaySplit, place: .gym)
    }

    /// What you logged today, by name, for the home row.
    private var loggedToday: String? {
        let names = sessions
            .filter { store.clock.calendar.isDate($0.date, inSameDayAs: store.clock.now) }
            .flatMap { $0.setLogs.filter { !$0.isDeleted }.map(\.exerciseName) }
        return names.isEmpty ? nil : Array(Set(names)).sorted().joined(separator: ", ")
    }

    /// Today's lifts, logged in place; the full Workout screen is under Plan. At home there's no
    /// program: the row opens the workout log (PLAN-019 P19-D).
    var workoutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            AnchorSectionHeader(title: "Workout")
            if trainingPlace == .home {
                Button { showWorkoutLog = true } label: {
                    AnchorRow(systemImage: "figure.strengthtraining.functional", title: "Log workout", detail: loggedToday) {
                        AnchorDisclosure()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today.logWorkout")
            } else {
                DisclosureGroup(isExpanded: $gymExpanded) {
                    workoutLogger
                        .padding(.top, AnchorSpacing.sm)
                } label: {
                    AnchorRow(systemImage: "dumbbell", title: "Log today's lifts", detail: todaySplit.displayName)
                }
                .tint(AnchorColor.textSecondary)
                .accessibilityIdentifier("today.logLifts")
            }
        }
    }

    private var workoutLogger: some View {
        CompactGymLogger(
            split: todaySplit,
            exercises: todayExercises,
            sessions: sessions,
            onEnsureSession: {
                store.ensureWorkoutSession(splitDay: todaySplit, notes: nil)
            }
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
            undoCoordinator.register(UndoToken(message: "Marked \(item.displayTitle(trainingPlace: trainingPlace)) done", kind: .checklist(item.id)))
        } else {
            undoCoordinator.clear()
            captureNotice = "Undone"
        }
    }

    /// Today's walk row, while walk nudges are on (PLAN-016).
    func walkRow(on date: Date) -> WalkTodayRow? {
        guard let prefs = notificationPrefs.first, prefs.walkEnabled else { return nil }
        let day = store.clock.calendar.startOfDay(for: date)
        return WalkTodayRow(
            stepTarget: prefs.walkStepTarget,
            status: walkDays.first { $0.date == day }?.status,
            steps: store.clock.calendar.isDate(day, inSameDayAs: store.clock.now) ? stepsToday : nil,
            onAnswer: { answerWalk($0, on: day) }
        )
    }

    /// Reads today's steps for the walk row; nil while walks or step counting are off.
    /// Never prompts: reads only once Motion & Fitness is allowed.
    func loadSteps() {
        stepsRead?.cancel()
        guard let prefs = notificationPrefs.first, prefs.walkEnabled, prefs.stepCountEnabled,
              let counter = MotionStepCounter.system, counter.access == .authorized
        else {
            stepsToday = nil
            return
        }
        let now = store.clock.now
        let calendar = store.clock.calendar
        stepsRead = Task {
            let steps = await counter.stepsToday(now: now, calendar: calendar)
            // Turned off while reading: keep the row as it is without steps.
            guard !Task.isCancelled, notificationPrefs.first?.stepCountEnabled == true else { return }
            stepsToday = steps
        }
    }

    func answerWalk(_ status: WalkDayStatus, on day: Date) {
        store.setWalk(status, on: day)
        captureNotice = nil
        undoCoordinator.register(UndoToken(
            message: status == .done ? "Marked walk done" : "Skipped today's walk",
            kind: .walk(day)
        ))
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
