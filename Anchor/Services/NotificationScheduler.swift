import Foundation
import UserNotifications
import SwiftData

@MainActor
enum NotificationScheduler {
    static let identifierPrefix = NotificationPlanner.identifierPrefix

    static func categories() -> Set<UNNotificationCategory> {
        Set(NotificationCategoryID.allCases.map { category in
            UNNotificationCategory(
                identifier: category.rawValue,
                actions: actions(for: category).map(action),
                intentIdentifiers: [],
                options: [.customDismissAction]
            )
        })
    }

    private static func actions(for category: NotificationCategoryID) -> [NotificationActionID] {
        switch category {
        case .actionable: return NotificationActionID.forKind(.periodicTask)
        case .viewable: return NotificationActionID.forKind(.movement)
        case .gym: return NotificationActionID.forKind(.gym)
        case .gymHome: return [.logWorkout]
        case .block: return NotificationActionID.forKind(.timeBlock)
        case .bedtime: return NotificationActionID.forKind(.bedtime)
        case .briefing: return NotificationActionID.forKind(.morningBriefing)
        case .wakeCheck: return NotificationActionID.forKind(.wakeCheck)
        case .sleepCheck: return NotificationActionID.forKind(.sleepCheck)
        case .walk: return NotificationActionID.forKind(.walk)
        case .walkAgain: return [.done, .skipToday]
        }
    }

    /// Only View, Start and Log workout open the app; every other action runs in the background.
    private static func action(_ id: NotificationActionID) -> UNNotificationAction {
        switch id {
        case .done: return UNNotificationAction(identifier: id.rawValue, title: "Done", options: [])
        case .snooze: return UNNotificationAction(identifier: id.rawValue, title: "Snooze", options: [])
        case .view: return UNNotificationAction(identifier: id.rawValue, title: "View", options: [.foreground])
        case .start: return UNNotificationAction(identifier: id.rawValue, title: "Start", options: [.foreground])
        case .logWorkout: return UNNotificationAction(identifier: id.rawValue, title: "Log workout", options: [.foreground])
        case .plus15: return UNNotificationAction(identifier: id.rawValue, title: "+15 min", options: [])
        case .skip: return UNNotificationAction(identifier: id.rawValue, title: "Skip", options: [])
        case .windDown: return UNNotificationAction(identifier: id.rawValue, title: "Winding down", options: [])
        case .imUp: return UNNotificationAction(identifier: id.rawValue, title: "I'm up", options: [])
        case .moreTime: return UNNotificationAction(identifier: id.rawValue, title: "10 more minutes", options: [])
        case .sleptOnTime: return UNNotificationAction(identifier: id.rawValue, title: "On time", options: [])
        case .sleptLate: return UNNotificationAction(identifier: id.rawValue, title: "About an hour late", options: [])
        case .later: return UNNotificationAction(identifier: id.rawValue, title: "Later", options: [])
        case .skipToday: return UNNotificationAction(identifier: id.rawValue, title: "Skip today", options: [])
        case .sleptAt:
            return UNTextInputNotificationAction(
                identifier: id.rawValue,
                title: "Enter time",
                options: [],
                textInputButtonTitle: "Save",
                textInputPlaceholder: "e.g. 1:30"
            )
        }
    }

    static func registerCategories(center: any NotificationCenterClient = SystemNotificationCenter.shared) {
        center.setCategories(categories())
    }

    private static var scheduledRefresh: Task<Void, Never>?
    /// The latest refresh. Each refresh waits for the one before it, so two never interleave their
    /// reads of pending requests with each other's adds and removes.
    private static var lastRefresh: Task<Void, Never>?

    /// Off inside the unit-test host, so store writes in tests never reach the real notification
    /// center. Tests call `refresh` directly with a fake center.
    static let automaticRefreshEnabled = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil

    /// Coalesces bursts of writes (a replan saves many blocks) into one refresh shortly after the
    /// last one. The task keeps the context's container alive until it has run.
    static func refreshSoon(context: ModelContext) {
        guard automaticRefreshEnabled else { return }
        scheduledRefresh?.cancel()
        let container = context.container
        scheduledRefresh = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            withExtendedLifetime(container) {}
            await refresh(context: context)
        }
    }

    /// Reconciles reminders with the store. Calls are serialized: each one starts after the previous
    /// has finished. `mayRequestAuthorization` is false in the background, where no prompt can show.
    static func refresh(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date(),
        calendar: Calendar = .current,
        mayRequestAuthorization: Bool = true,
        alarmClient: (any AlarmClient)? = BriefingAlarmScheduler.systemClient,
        stepCounter: (any StepCounting)? = MotionStepCounter.system,
        // Nil in the unit-test host, so tests never touch the simulator's real group file or WidgetCenter.
        widgetSnapshotURL: URL? = automaticRefreshEnabled ? WidgetSnapshot.groupFileURL : nil
    ) async {
        let previous = lastRefresh
        let current = Task {
            await previous?.value
            await performRefresh(
                context: context,
                center: center,
                now: now,
                calendar: calendar,
                mayRequestAuthorization: mayRequestAuthorization,
                alarmClient: alarmClient,
                stepCounter: stepCounter,
                widgetSnapshotURL: widgetSnapshotURL
            )
        }
        lastRefresh = current
        await current.value
    }

    private static func performRefresh(
        context: ModelContext,
        center: any NotificationCenterClient,
        now: Date,
        calendar: Calendar,
        mayRequestAuthorization: Bool,
        alarmClient: (any AlarmClient)?,
        stepCounter: (any StepCounting)?,
        widgetSnapshotURL: URL?
    ) async {
        ensurePreferences(in: context)
        // A background refresh can come before the first launch's seed.
        if let defaults = BriefingUpgrade.markerDefaults {
            BriefingUpgrade.applyOnce(in: context, defaults: defaults)
            WakeCheckUpgrade.applyOnce(in: context, defaults: defaults)
        }
        ensureReminderKeys(in: context)
        // A status forgotten past wind-down ends there first, so it can't move bedtime (TD-018).
        let statusStore = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: calendar))
        statusStore.endForgottenStatusIfNeeded()
        registerCategories(center: center)
        await syncDeliveredHistory(context: context, center: center)

        let profile = fetchFirst(UserProfile.self, context: context)
        let preferences = fetchFirst(NotificationPreferences.self, context: context)
        let sleep = ((try? context.fetch(FetchDescriptor<SleepSchedule>())) ?? []).first { !$0.isDeleted }?.plan
        let schedule = ((try? context.fetch(FetchDescriptor<GymScheduleDay>())) ?? []).filter { !$0.isDeleted }
        let tasks = ((try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []).filter { !$0.isDeleted }
        // Today's steps, while walks and step counting are on (PLAN-016). Read here, before the
        // walk days, so reaching the target counts as today's walk. iOS picks background refresh
        // times, so a nudge planned from these may fire hours after they were read.
        var stepsToday: Int?
        // Only once Motion & Fitness is allowed: a read before that would show the iOS prompt.
        if let stepCounter, stepCounter.access == .authorized,
           let preferences, preferences.walkEnabled, preferences.stepCountEnabled {
            stepsToday = await stepCounter.stepsToday(now: now, calendar: calendar)
            if let stepsToday {
                statusStore.recordSteps(stepsToday, on: now, target: preferences.walkStepTarget)
            }
        }

        // Calendar days, not 24-hour multiples, so a DST change doesn't shorten the horizon.
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: NotificationPlanner.horizonDays, to: start) ?? start
        let horizon = DateInterval(start: start, end: max(start, end))
        let events = ((try? context.fetch(FetchDescriptor<NotificationEvent>())) ?? []).filter { !$0.isDeleted }
        // Summaries are only needed when a notification can be shown; the alarm needs the times only.
        let notificationsDenied = await center.authorizationStatus() == .denied
        let (slots, briefings, mornings) = briefingPlan(context: context, now: now, calendar: calendar, withSummaries: !notificationsDenied)
        let followUps = morningFollowUps(mornings, events: events, statusStore: statusStore, calendar: calendar)

        let recent = calendar.date(byAdding: .day, value: -2, to: now) ?? now
        await refresh(
            profile: profile,
            preferences: preferences,
            sleep: sleep,
            schedule: schedule,
            tasks: tasks,
            blocks: timelineBlocks(in: horizon, context: context, skipEvents: events),
            gymSuppressedDays: gymSuppressedDays(context: context, skipEvents: events, calendar: calendar),
            briefings: briefings,
            // A night you've already gone to bed gets no bedtime cue (PLAN-010).
            bedtimeAnsweredDays: statusStore.bedtimeCueDaysAnswered(since: calendar.date(byAdding: .day, value: -2, to: start) ?? start),
            mornings: followUps,
            // The wake check promises a backup alarm only when the last alarm sync managed to set them.
            backupAlarmsAuthorized: alarmClient?.authorization == .authorized && BriefingAlarmScheduler.lastState != .failed,
            answeredIdentifiers: answeredIdentifiers(events, since: recent),
            walkAnsweredDays: statusStore.walkAnsweredDays(since: start),
            walkLaters: walkLaters(events, since: recent),
            walkFired: walkFired(events, now: now, since: recent),
            stepsToday: stepsToday,
            // In bed after a night up, reminders wait until that sleep ends (P19-A).
            asleepUntil: statusStore.daytimeSleepEnd(),
            center: center,
            now: now,
            calendar: calendar,
            mayRequestAuthorization: mayRequestAuthorization,
            ledger: context
        )

        if let alarmClient {
            // Read after the refresh, which may have just been allowed to ask. The backup alarm
            // only rings for a wake check, so without notifications there are no follow-up mornings.
            let canNotify = await center.authorizationStatus().allowsScheduling
            await BriefingAlarmScheduler.sync(
                slots: profile == nil ? [] : slots,
                mornings: profile == nil || !canNotify ? [] : followUps,
                now: now,
                settings: preferences?.briefing ?? .default,
                mode: profile?.currentMode ?? .normal,
                client: alarmClient,
                calendar: calendar
            )
        }
        // Whether or not reminders are allowed: the widgets read this file (PLAN-018 step 11).
        // Not in UI-test runs, which must not touch the app group.
        if !LaunchMode.isUITesting {
            WidgetSnapshotWriter.write(store: statusStore, to: widgetSnapshotURL)
        }
        // Not in the unit-test host, where tests call `refresh` directly (PLAN-018 step 13).
        if automaticRefreshEnabled, !LaunchMode.isUITesting {
            await LiveActivityController.sync(store: statusStore)
        }
    }

    /// The coming briefing times (PLAN-007 P5-C) and each morning's one-line summary. The store is
    /// read once for all mornings.
    static func briefingPlan(
        context: ModelContext,
        now: Date,
        calendar: Calendar,
        withSummaries: Bool = true
    ) -> (slots: [BriefingSlot], reminders: [BriefingReminder], mornings: [BriefingSlot]) {
        let store = LocalSwiftDataStore(context: context, clock: FixedAnchorClock(now: now, calendar: calendar))
        let settings = store.briefingSettings()
        guard settings.enabled else { return ([], [], []) }
        let planner = BriefingAlarmPlanner(calendar: calendar)
        let nights = planner.mornings(from: now).map { ($0.morning, store.briefingNight(endingOn: $0.morning)) }
        // Today's slot is kept even after its time: the morning's follow-ups outlive the alarm.
        let mornings = planner.allSlots(nights: nights, settings: settings)
        let slots = mornings.filter { $0.fireAt > now }
        guard withSummaries, let first = slots.first, let last = slots.last else { return (slots, [], mornings) }
        let end = calendar.date(byAdding: .day, value: 1, to: last.day) ?? last.day
        let sources = store.briefingSources(in: DateInterval(start: first.day, end: max(first.day, end)))
        let nightByDay = Dictionary(nights.map { (calendar.startOfDay(for: $0.0), $0.1) }, uniquingKeysWith: { first, _ in first })
        let reminders = slots.compactMap { slot -> BriefingReminder? in
            guard let night = nightByDay[slot.day] else { return nil }
            return BriefingReminder(
                day: slot.day,
                fireAt: slot.fireAt,
                summary: store.morningBriefing(for: slot.day, now: slot.fireAt, night: night, sources: sources).summary
            )
        }
        return (slots, reminders, mornings)
    }

    /// Reminders the user responded to in any way, swiping one away included (PLAN-012).
    static func answeredIdentifiers(_ events: [NotificationEvent], since: Date) -> Set<String> {
        let responses: Set<NotificationOutcome> = [.opened, .completed, .snoozed, .dismissed, .skipped, .started]
        return Set(events.filter { $0.createdAt >= since && responses.contains($0.outcome) }.map(\.requestIdentifier))
    }

    /// When Later was tapped on each walk nudge (PLAN-016). Later on the nudge it brought back
    /// doesn't count: it comes once.
    static func walkLaters(_ events: [NotificationEvent], since: Date) -> [String: Date] {
        Dictionary(
            events.filter {
                $0.kind == .walk && $0.outcome == .snoozed && $0.createdAt >= since
                    && !$0.requestIdentifier.hasSuffix(NotificationPlanner.walkLaterSuffix)
            }.map { ($0.requestIdentifier, $0.createdAt) },
            uniquingKeysWith: min
        )
    }

    /// Walk nudges that already reached their time (PLAN-016): delivered or answered, or inferred
    /// delivered from the ledger (scheduled, its time passed, not replaced or withdrawn before it).
    /// The planner doesn't post these again, even when a block added later now covers their time.
    static func walkFired(_ events: [NotificationEvent], now: Date, since: Date) -> Set<String> {
        let walks = events.filter { $0.kind == .walk && $0.createdAt >= since }
        let ledger: Set<NotificationOutcome> = [.scheduled, .withdrawn]
        let entries = walks.filter { ledger.contains($0.outcome) }.map {
            NotificationLedger.Entry(identifier: $0.requestIdentifier, kind: $0.kind, outcome: $0.outcome,
                                     fireAt: $0.plannedFireAt, createdAt: $0.createdAt, relatedRecordID: $0.relatedRecordID)
        }
        let seen = walks.filter { !ledger.contains($0.outcome) }.map(\.requestIdentifier)
        return Set(seen + NotificationLedger.inferredDeliveries(entries, now: now).map(\.identifier))
    }

    /// Each morning's wake-check state from the stored rows (PLAN-012): "I'm up" (or opening the
    /// wake check) is an answer, each "10 more minutes" a snoozed outcome (two count at most), and
    /// the night before is logged when it has a bedtime.
    static func morningFollowUps(
        _ mornings: [BriefingSlot],
        events: [NotificationEvent],
        statusStore: LocalSwiftDataStore,
        calendar: Calendar
    ) -> [MorningFollowUp] {
        guard let first = mornings.map(\.day).min(),
              let firstEvening = calendar.date(byAdding: .day, value: -1, to: first) else { return [] }
        let loggedNights = statusStore.bedLoggedNights(since: firstEvening)
        let wakeEvents = events.filter { $0.kind == .wakeCheck }
        let planner = NotificationPlanner(calendar: calendar)
        return mornings.map { slot in
            let today = wakeEvents.filter { planner.morning(ofIdentifier: $0.requestIdentifier, fallback: $0.plannedFireAt) == slot.day }
            let evening = calendar.date(byAdding: .day, value: -1, to: slot.day) ?? slot.day
            return MorningFollowUp(
                day: slot.day,
                alarmAt: slot.fireAt,
                moreTimes: min(today.filter { $0.outcome == .snoozed }.count, NotificationPlanner.maxMoreTimes),
                wakeAnsweredAt: today.filter { $0.outcome == .completed || $0.outcome == .opened }.map(\.createdAt).min(),
                bedLogged: loggedNights.contains(evening)
            )
        }
    }

    static func refresh(
        profile: UserProfile?,
        preferences: NotificationPreferences?,
        sleep: SleepPlan? = nil,
        schedule: [GymScheduleDay],
        tasks: [PeriodicTask],
        blocks: [TimelineBlockReminder] = [],
        gymSuppressedDays: Set<Date> = [],
        briefings: [BriefingReminder] = [],
        bedtimeAnsweredDays: Set<Date> = [],
        mornings: [MorningFollowUp] = [],
        backupAlarmsAuthorized: Bool = false,
        answeredIdentifiers: Set<String> = [],
        walkAnsweredDays: Set<Date> = [],
        walkLaters: [String: Date] = [:],
        walkFired: Set<String> = [],
        stepsToday: Int? = nil,
        asleepUntil: Date? = nil,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date(),
        calendar: Calendar = .current,
        mayRequestAuthorization: Bool = true,
        ledger: ModelContext? = nil
    ) async {
        // UI tests must not prompt, or add or remove real reminders on the simulator.
        guard !LaunchMode.isUITesting else { return }
        let planner = NotificationPlanner(calendar: calendar)
        let taskReminders = tasks.map { taskReminder($0, now: now, calendar: calendar) }
        var snapshot = preferences?.snapshot ?? .default
        // The sleep schedule is the one source of bedtime (PLAN-005): the wind-down reminder fires
        // at bedtime minus the wind-down.
        if let sleep {
            snapshot.bedtimeHour = sleep.windDownStart.hour
            snapshot.bedtimeMinute = sleep.windDownStart.minute
        } else {
            // Without a sleep plan the bedtime fields are bedtime itself; walk nudges stop at the
            // default wind-down before it (PLAN-016).
            snapshot.walkWindDownLeadMinutes = SleepPlan.default.windDownMinutes
        }
        let planned: [PlannedNotification]
        if let profile, let preferences, preferences.anyEnabled {
            planned = planner.plan(
                now: now,
                mode: profile.currentMode,
                lateNight: profile.lateNightModeActiveToday,
                preferences: snapshot,
                gymDays: schedule.map {
                    GymReminderDay(
                        weekday: $0.weekday, title: $0.splitDay.displayName, isRest: $0.splitDay == .rest,
                        place: profile.trainingPlace
                    )
                },
                tasks: taskReminders,
                blocks: blocks,
                gymSuppressedDays: gymSuppressedDays,
                briefings: briefings,
                bedtimeAnsweredDays: bedtimeAnsweredDays,
                mornings: mornings,
                backupAlarmsAuthorized: backupAlarmsAuthorized,
                answeredIdentifiers: answeredIdentifiers,
                walkAnsweredDays: walkAnsweredDays,
                walkLaters: walkLaters,
                walkFired: walkFired,
                stepsToday: stepsToday,
                asleepUntil: asleepUntil
            )
        } else {
            planned = []
        }

        let pending = await center.pendingNotifications()
        let changes = planner.reconcile(pending: pending, planned: planned)
        let staleSnoozes = planner.staleSnoozes(
            pending: pending,
            blocks: blocks,
            gymSuppressedDays: gymSuppressedDays,
            tasks: taskReminders,
            bedtimeAnsweredDays: bedtimeAnsweredDays
        )
        let remove = changes.remove + staleSnoozes
        if !remove.isEmpty {
            center.removePending(identifiers: remove)
        }
        // The ledger (PLAN-008 M3) lets a reminder cleared before Anchor ran still count as delivered.
        let owned = pending.filter { planner.isPlannerOwned($0.identifier) }
        let removed = Set(changes.remove)
        let taken = owned.filter { removed.contains($0.identifier) }
        func recordLedger(scheduled: [ScheduledNotification], withdrawn: [ScheduledNotification]) {
            guard let ledger else { return }
            NotificationLedger.record(scheduled: scheduled, withdrawn: withdrawn, context: ledger, now: now)
        }

        guard profile != nil, let preferences, preferences.anyEnabled else {
            recordLedger(scheduled: [], withdrawn: taken)
            return
        }
        guard await isAuthorized(center: center, mayRequest: mayRequestAuthorization) else {
            // Not shown while notifications are off: nothing still pending counts as delivered.
            recordLedger(scheduled: [], withdrawn: owned)
            return
        }

        var failed: Set<String> = []
        for item in changes.add {
            do {
                try await center.add(item.scheduled, calendar: calendar)
            } catch {
                failed.insert(item.identifier)
                AnchorLog.notificationFailure("add", kind: item.kind.rawValue, error)
            }
        }
        recordLedger(scheduled: planned.filter { !failed.contains($0.identifier) }.map(\.scheduled), withdrawn: taken)
    }

    static func status(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        now: Date = Date()
    ) async -> NotificationStatus {
        NotificationStatus.make(
            authorization: await center.authorizationStatus(),
            remindersEnabled: fetchFirst(NotificationPreferences.self, context: context)?.anyEnabled ?? false,
            pending: await center.pendingNotifications(),
            now: now
        )
    }

    /// Asks iOS for permission (only shows a prompt when the user hasn't been asked), then reschedules.
    static func requestAuthorization(
        context: ModelContext,
        center: any NotificationCenterClient = SystemNotificationCenter.shared
    ) async {
        do {
            _ = try await center.requestAuthorization()
        } catch {
            AnchorLog.notificationFailure("requestAuthorization", error)
        }
        await refresh(context: context, center: center)
    }

    /// Schedules a snooze. It keeps the original kind, related IDs, category and planned time (D4),
    /// and replaces any earlier snooze of the same reminder because the identifier is reused.
    static func scheduleSnooze(
        _ snooze: ScheduledNotification,
        center: any NotificationCenterClient = SystemNotificationCenter.shared,
        calendar: Calendar = .current
    ) async {
        do {
            try await center.add(snooze, calendar: calendar)
        } catch {
            AnchorLog.notificationFailure("add snooze", kind: snooze.payload.kind.rawValue, error)
        }
    }

    @discardableResult
    static func ensurePreferences(in context: ModelContext) -> NotificationPreferences {
        if let existing = fetchFirst(NotificationPreferences.self, context: context) {
            return existing
        }
        let prefs = NotificationPreferences()
        context.insert(prefs)
        context.saveLogged()
        return prefs
    }

    static func ensureReminderKeys(in context: ModelContext) {
        let tasks = (try? context.fetch(FetchDescriptor<PeriodicTask>())) ?? []
        var changed = false
        for task in tasks where task.reminderKey.isEmpty {
            task.reminderKey = UUID().uuidString
            changed = true
        }
        if changed { context.saveLogged() }
    }

    static func nextEightAM(
        for task: PeriodicTask,
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> Date? {
        NotificationPlanner(calendar: calendar).nextTaskFireDate(
            for: taskReminder(task, now: now, calendar: calendar),
            now: now,
            preferences: .default
        )
    }

    /// Due state is computed from the given `now` and `calendar`, never the real clock (D9).
    static func taskReminder(_ task: PeriodicTask, now: Date, calendar: Calendar) -> TaskReminder {
        TaskReminder(
            id: task.id,
            reminderKey: task.reminderKey,
            title: task.title,
            isDueTodayOrOverdue: task.isDueTodayOrOverdue(now: now, calendar: calendar),
            isOverdue: task.isOverdue(now: now, calendar: calendar),
            pausesDuringAway: task.pausesDuringAway,
            activeInModes: task.activeInModes,
            nextDueDate: task.nextDueDate(now: now, calendar: calendar)
        )
    }

    // MARK: - Delivery history (D6)

    /// Records a `.delivered` outcome for each of Anchor's delivered notifications that has none yet.
    /// iOS keeps delivered notifications in Notification Center until they are cleared, so this
    /// catches deliveries that happened while the app wasn't in the foreground.
    static func syncDeliveredHistory(context: ModelContext, center: any NotificationCenterClient) async {
        for delivered in await center.deliveredNotifications() {
            recordDeliveryIfMissing(delivered, context: context)
        }
    }

    /// De-duplicated by request identifier and planned minute, so the foreground delegate and the
    /// sync can both see the same delivery.
    @discardableResult
    static func recordDeliveryIfMissing(_ delivered: DeliveredNotification, context: ModelContext) -> Bool {
        guard delivered.identifier.hasPrefix(NotificationPlanner.identifierPrefix) else { return false }
        let identifier = delivered.identifier
        let deliveredRaw = NotificationOutcome.delivered.rawValue
        let plannedAt = delivered.payload.plannedAt ?? delivered.deliveredAt
        let existing = (try? context.fetch(FetchDescriptor<NotificationEvent>(
            predicate: #Predicate { $0.requestIdentifier == identifier && $0.outcomeRaw == deliveredRaw }
        ))) ?? []
        let minute = floor(plannedAt.timeIntervalSince1970 / 60)
        guard !existing.contains(where: { floor($0.plannedFireAt.timeIntervalSince1970 / 60) == minute }) else {
            return false
        }
        LocalSwiftDataStore(context: context).recordNotificationOutcome(
            requestIdentifier: identifier,
            kind: delivered.payload.kind,
            title: delivered.title,
            body: delivered.body,
            plannedFireAt: plannedAt,
            relatedRecordID: delivered.payload.relatedIDs.first,
            outcome: .delivered,
            source: .notification,
            snoozeMinutes: 0,
            at: delivered.deliveredAt
        )
        return true
    }

    // MARK: - Plan inputs

    /// Timeline blocks overlapping `interval`, titled the way Today titles them. A block is done when
    /// it was completed, skipped from a reminder, or its task was closed.
    static func timelineBlocks(
        in interval: DateInterval,
        context: ModelContext,
        skipEvents: [NotificationEvent]
    ) -> [TimelineBlockReminder] {
        let store = LocalSwiftDataStore(context: context)
        let completed = Set(store.activeActivityEvents().filter { $0.kind == .completed }.compactMap(\.timeBlockID))
        let skipped = Set(skipEvents.filter { $0.kind == .timeBlock && $0.outcome == .skipped }.compactMap(\.relatedRecordID))
        return store.fetchTimeBlocks(overlapping: interval).map { block in
            var title: String
            var role: TimelineBlockReminder.Role
            var taskClosed = false
            switch block.kind {
            case .commitment:
                let activity = block.activityID.flatMap { store.activity(id: $0) }
                title = activity?.title ?? "Commitment"
                switch activity?.kind {
                case .exercise: role = .exercise
                case .sleep: role = .sleep
                default: role = .busy
                }
            case .task:
                let task = block.planTaskID.flatMap { store.planTask(id: $0) }
                // A goal session is owned by its goal's activity; a fitness goal's is exercise (PLAN-006).
                let goalActivity = task == nil ? block.activityID.flatMap { store.activity(id: $0) } : nil
                title = task?.title ?? goalActivity?.title ?? "Scheduled task"
                role = goalActivity?.kind == .exercise ? .exercise : .busy
                taskClosed = task.map { $0.status != .open } ?? false
            case .buffer:
                title = "Buffer"
                role = .buffer
            }
            return TimelineBlockReminder(
                id: block.id,
                title: title,
                startAt: block.startAt,
                endAt: block.endAt,
                role: role,
                isDone: completed.contains(block.id) || skipped.contains(block.id) || taskClosed,
                isRoutine: block.provenance == .routine
            )
        }
    }

    /// Days with a logged workout (at least one set) or a gym reminder the user skipped.
    static func gymSuppressedDays(
        context: ModelContext,
        skipEvents: [NotificationEvent],
        calendar: Calendar
    ) -> Set<Date> {
        let sessions = ((try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? [])
            .filter { session in !session.isDeleted && session.setLogs.contains { !$0.isDeleted } }
            .map { calendar.startOfDay(for: $0.date) }
        let skips = skipEvents
            .filter { $0.kind == .gym && $0.outcome == .skipped }
            .map { calendar.startOfDay(for: $0.plannedFireAt) }
        return Set(sessions + skips)
    }

    // MARK: - Authorization

    private static func isAuthorized(center: any NotificationCenterClient, mayRequest: Bool) async -> Bool {
        switch await center.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            guard mayRequest else { return false }
            do {
                return try await center.requestAuthorization()
            } catch {
                AnchorLog.notificationFailure("requestAuthorization", error)
                return false
            }
        case .denied:
            AnchorLog.notifications.notice("Skipped scheduling: notifications are denied in iOS Settings")
            return false
        }
    }

    private static func fetchFirst<T: PersistentModel>(_ type: T.Type, context: ModelContext) -> T? {
        let rows = (try? context.fetch(FetchDescriptor<T>())) ?? []
        return rows.first { row in
            if let record = row as? any SyncableRecord {
                return !record.isDeleted
            }
            return true
        }
    }
}
