import Foundation

/// Plans local reminders as one-shot requests over a rolling horizon (PLAN-003 step 3).
///
/// Identifiers are stable per occurrence, `anchor.<kind>.<key>.<yyyyMMdd>`, so reconciling the
/// same plan twice changes nothing, and anything the plan no longer wants (including the weekly
/// repeating identifiers of earlier builds) is removed.
struct NotificationPlanner {
    static let identifierPrefix = "anchor."
    static let snoozePrefix = "anchor.snooze."
    /// Days ahead planned for gym, bedtime, block and task reminders.
    static let horizonDays = 7
    /// Days ahead planned for movement breaks, which are the most numerous and least important.
    static let movementHorizonDays = 2
    /// How long before a block starts its reminder fires (gym included, when it follows a block).
    static let blockLeadMinutes = 10
    /// PLAN-012: an ignored gym or block reminder is asked once more this long after, within this horizon.
    static let followUpGapMinutes = 20
    static let followUpHorizonHours = 24
    /// What a follow-up's identifier adds to its original's.
    static let followUpSuffix = ".again"
    /// PLAN-012: the wake check comes this long after the alarm (the stored delay is clamped to it),
    /// the backup alarm this much after the wake check, and "10 more minutes" adds 10, twice at most.
    static let wakeCheckDelayRange = 5...30
    static let backupAlarmGapMinutes = 5
    static let moreTimeMinutes = 10
    static let maxMoreTimes = 2
    /// "I'm up" from Shortcuts or the Action button counts only from this long before that morning's alarm.
    static let imUpEarliestHoursBeforeAlarm = 2
    /// The sleep question comes this long after the wake check it follows.
    static let sleepQuestionGapMinutes = 10
    /// Only the first mornings get a backup alarm.
    static let backupAlarmMornings = 2
    /// PLAN-016: Later brings a walk nudge back this much later, once; a nudge moved past a busy
    /// block more than `walkMaxShiftMinutes` after its time is dropped for the day.
    static let walkLaterMinutes = 30
    static let walkMaxShiftMinutes = 90
    /// What the nudge Later brought back adds to its original's identifier.
    static let walkLaterSuffix = ".later"
    /// A movement break this close to a planned walk nudge is dropped.
    static let walkMovementGapMinutes = 30
    /// Planner-owned pending requests. iOS keeps at most 64 per app; the rest is room for snoozes.
    static let pendingCap = 48

    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func plan(
        now: Date,
        mode: AppMode,
        lateNight: Bool,
        preferences: NotificationPreferenceSnapshot,
        gymDays: [GymReminderDay],
        tasks: [TaskReminder],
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
        limit: Int = NotificationPlanner.pendingCap
    ) -> [PlannedNotification] {
        guard preferences.anyEnabled else { return [] }

        var planned: [PlannedNotification] = []
        let away = mode == .away

        func gym(at date: Date) -> [PlannedNotification] {
            gymNotifications(
                now: date, preferences: preferences, gymDays: gymDays, blocks: blocks, suppressedDays: gymSuppressedDays
            )
        }
        // Reminders that fired within the gap still count, so their follow-up stays pending.
        let gap = TimeInterval(Self.followUpGapMinutes * 60)
        var reminders: [PlannedNotification] = []
        if preferences.gymEnabled, !away {
            planned.append(contentsOf: gym(at: now))
            if preferences.followUpEnabled { reminders += gym(at: now.addingTimeInterval(-gap)) }
        }
        // Blocks are times the user planned, so they are reminded in every mode and aren't moved
        // by quiet hours. They can be turned off on their own (TD-014).
        if preferences.blockRemindersEnabled {
            planned.append(contentsOf: blockNotifications(now: now, blocks: blocks))
            if preferences.followUpEnabled {
                reminders += blockNotifications(now: now.addingTimeInterval(-gap), blocks: blocks)
            }
        }
        planned.append(contentsOf: reminders.compactMap {
            followUp(of: $0, now: now, blocks: blocks, answered: answeredIdentifiers)
        })
        if preferences.bedtimeEnabled {
            planned.append(contentsOf: bedtimeNotifications(
                now: now, lateNight: lateNight, preferences: preferences, answeredDays: bedtimeAnsweredDays
            ))
        }
        if preferences.periodicTasksEnabled, !away {
            planned.append(contentsOf: taskNotifications(now: now, mode: mode, preferences: preferences, tasks: tasks))
        }
        let walks = preferences.walkEnabled && !away ? walkNotifications(
            now: now, preferences: preferences, blocks: blocks, answeredDays: walkAnsweredDays, laters: walkLaters,
            fired: walkFired, stepsToday: stepsToday
        ) : []
        if preferences.movementEnabled, !away {
            // Walks win: a movement break within 30 minutes of a walk nudge would be a second ping.
            let walkGap = TimeInterval(Self.walkMovementGapMinutes * 60)
            planned.append(contentsOf: movementNotifications(now: now, preferences: preferences, blocks: blocks).filter { move in
                !walks.contains { abs($0.fireAt.timeIntervalSince(move.fireAt)) < walkGap }
            })
        }
        planned.append(contentsOf: walks)
        // The briefing comes in every mode, Away included (PLAN-007 P5-F).
        if preferences.briefingEnabled {
            planned.append(contentsOf: briefingNotifications(now: now, preferences: preferences, briefings: briefings))
            planned.append(contentsOf: followUpNotifications(
                now: now, mode: mode, preferences: preferences, mornings: mornings, backupAlarmsAuthorized: backupAlarmsAuthorized
            ))
        }
        // In bed after a night up (P19-A): what's due before that sleep ends waits; ending it
        // refreshes, and what's still ahead comes back. Bedtime and the morning ones are kept.
        if let asleepUntil {
            let waits: Set<NotificationKind> = [.gym, .movement, .periodicTask, .periodicTaskBatch, .timeBlock, .walk]
            planned.removeAll { waits.contains($0.kind) && $0.fireAt < asleepUntil }
        }

        return cap(planned, limit: limit)
    }

    /// The changes that turn the pending set into the plan. Requests that are already pending and
    /// unchanged are left alone; snoozes and other apps' requests are never touched.
    func reconcile(pending: [ScheduledNotification], planned: [PlannedNotification]) -> NotificationReconciliation {
        let plannedByID = Dictionary(planned.map { ($0.identifier, $0.scheduled) }, uniquingKeysWith: { first, _ in first })
        let pendingByID = Dictionary(
            pending.filter { isPlannerOwned($0.identifier) }.map { ($0.identifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let remove = pendingByID.keys.filter { plannedByID[$0] == nil }.sorted()
        let add = planned.filter { item in
            guard let existing = pendingByID[item.identifier] else { return true }
            return !matches(existing, item.scheduled)
        }
        return NotificationReconciliation(remove: remove, add: add)
    }

    func isPlannerOwned(_ identifier: String) -> Bool {
        identifier.hasPrefix(Self.identifierPrefix) && !identifier.hasPrefix(Self.snoozePrefix)
    }

    func snoozeFireDate(from now: Date, preferences: NotificationPreferenceSnapshot) -> Date {
        snoozeFireDate(from: now, minutes: preferences.snoozeMinutes, kind: .periodicTask, preferences: preferences)
    }

    /// Snoozes of reminders that quiet hours don't move (bedtime, and anything tied to a planned
    /// block) aren't moved either; the rest are delayed out of quiet hours.
    func snoozeFireDate(
        from now: Date,
        minutes: Int,
        kind: NotificationKind,
        relatedIDs: [UUID] = [],
        preferences: NotificationPreferenceSnapshot
    ) -> Date {
        let raw = now.addingTimeInterval(TimeInterval(minutes * 60))
        let followsPlannedTime = kind == .bedtime || kind == .timeBlock || (kind == .gym && !relatedIDs.isEmpty)
        return delayOutOfQuietHours(raw, preferences: preferences, allowingBedtime: followsPlannedTime)
    }

    /// Pending snoozes whose reason has gone: the gym day was trained or skipped, the block was
    /// done or skipped, or the task is no longer due.
    func staleSnoozes(
        pending: [ScheduledNotification],
        blocks: [TimelineBlockReminder],
        gymSuppressedDays: Set<Date>,
        tasks: [TaskReminder],
        bedtimeAnsweredDays: Set<Date> = []
    ) -> [String] {
        let bedtimeAnswered = Set(bedtimeAnsweredDays.map { calendar.startOfDay(for: $0) })
        let suppressed = Set(gymSuppressedDays.map { calendar.startOfDay(for: $0) })
        let doneBlocks = Set(blocks.filter(\.isDone).map(\.id))
        let notDueTasks = Set(tasks.filter { !$0.isDueTodayOrOverdue }.map(\.id))
        return pending.filter { snooze in
            guard snooze.identifier.hasPrefix(Self.snoozePrefix) else { return false }
            let related = snooze.payload.relatedIDs
            switch snooze.payload.kind {
            case .gym:
                let day = snooze.payload.plannedAt.map { calendar.startOfDay(for: $0) }
                return day.map(suppressed.contains) == true || related.contains(where: doneBlocks.contains)
            case .timeBlock:
                return related.contains(where: doneBlocks.contains)
            case .periodicTask:
                return related.contains(where: notDueTasks.contains)
            case .bedtime:
                let day = snooze.payload.plannedAt.map { calendar.startOfDay(for: $0) }
                return day.map(bedtimeAnswered.contains) == true
            case .movement, .periodicTaskBatch, .morningBriefing, .wakeCheck, .sleepCheck, .walk, .unknown:
                return false
            }
        }.map(\.identifier)
    }

    func identifier(kind: String, key: String, day: Date) -> String {
        "\(Self.identifierPrefix)\(kind).\(key).\(dayStamp(day))"
    }

    // MARK: - Gym

    /// One gym reminder per day at most. It follows the day's first open exercise block when there
    /// is one, and otherwise falls back to `gymHour` on gym weekdays. Days already trained or
    /// skipped get nothing.
    private func gymNotifications(
        now: Date,
        preferences: NotificationPreferenceSnapshot,
        gymDays: [GymReminderDay],
        blocks: [TimelineBlockReminder],
        suppressedDays: Set<Date>
    ) -> [PlannedNotification] {
        let suppressed = Set(suppressedDays.map { calendar.startOfDay(for: $0) })
        // At home (PLAN-019 P19-D) there's no program: the reminder asks you to log what you did.
        let atHome = gymDays.contains { $0.place == .home }
        let actions: [NotificationActionID] = atHome ? [.logWorkout] : NotificationActionID.forKind(.gym)
        let category: NotificationCategoryID = atHome ? .gymHome : .forKind(.gym)
        return horizon(from: now, days: Self.horizonDays).compactMap { day in
            guard !suppressed.contains(day) else { return nil }
            let id = identifier(kind: "gym", key: "day", day: day)
            let exerciseToday = blocks.filter { $0.role == .exercise && calendar.isDate($0.startAt, inSameDayAs: day) }
            // A completed or skipped exercise block means the day's training is settled.
            guard !exerciseToday.contains(where: \.isDone) else { return nil }
            if !exerciseToday.isEmpty {
                // The block decides the time. Once its reminder time has passed there is nothing
                // left to send; falling back to `gymHour` would ping mid-workout.
                guard let exercise = exerciseToday
                    .filter({ leadTime(before: $0.startAt) > now })
                    .min(by: { $0.startAt < $1.startAt })
                else { return nil }
                return PlannedNotification(
                    identifier: id,
                    kind: .gym,
                    title: exercise.title,
                    body: "Starts in \(Self.blockLeadMinutes) minutes.",
                    reason: "Your timeline has \(exercise.title) planned.",
                    fireAt: leadTime(before: exercise.startAt),
                    relatedRecordIDs: [exercise.id],
                    actions: actions,
                    threadIdentifier: "gym",
                    categoryID: category
                )
            }

            let weekday = calendar.component(.weekday, from: day)
            guard let gymDay = gymDays.first(where: { $0.weekday == weekday }), !gymDay.isRest else { return nil }
            let fire = delayOutOfQuietHours(
                dateOnDay(day, hour: preferences.gymHour, minute: preferences.gymMinute),
                preferences: preferences,
                allowingBedtime: false
            )
            guard fire > now else { return nil }
            let weekdaySymbols = calendar.weekdaySymbols
            let weekdayName = weekdaySymbols.indices.contains(weekday - 1) ? weekdaySymbols[weekday - 1] : "Today"
            return PlannedNotification(
                identifier: id,
                kind: .gym,
                title: atHome ? "Workout time" : "\(gymDay.title) today",
                body: atHome ? "Log what you did today — tick or type it." : "It's on your plan.",
                reason: atHome
                    ? "\(weekdayName) is a workout day, and there's no exercise block in your timeline."
                    : "\(weekdayName) is \(gymDay.title), and there's no exercise block in your timeline.",
                fireAt: fire,
                relatedRecordIDs: [],
                actions: actions,
                threadIdentifier: "gym",
                categoryID: category
            )
        }
    }

    // MARK: - Morning briefing

    /// One per morning at the briefing time. Quiet hours don't move it: it follows the wake time you
    /// planned, like bedtime, and it must arrive with the alarm, which has no button into the app.
    private func briefingNotifications(
        now: Date,
        preferences: NotificationPreferenceSnapshot,
        briefings: [BriefingReminder]
    ) -> [PlannedNotification] {
        let horizonEnd = calendar.date(byAdding: .day, value: Self.horizonDays, to: calendar.startOfDay(for: now)) ?? now
        return briefings.compactMap { briefing in
            let fire = briefing.fireAt
            guard fire > now, fire < horizonEnd else { return nil }
            return PlannedNotification(
                identifier: identifier(kind: "briefing", key: "morning", day: briefing.day),
                kind: .morningBriefing,
                title: MorningBriefingComposer.notificationTitle,
                body: briefing.summary,
                reason: "Your morning briefing, at your wake time.",
                fireAt: fire,
                relatedRecordIDs: [],
                actions: NotificationActionID.forKind(.morningBriefing),
                threadIdentifier: "briefing",
                categoryID: .forKind(.morningBriefing)
            )
        }
    }

    // MARK: - Wake check and sleep question (PLAN-012)

    /// "Are you up?" after the alarm and "When did you get to sleep?" after waking. Like the
    /// briefing they follow the wake time, so quiet hours don't move them; the question comes in
    /// every mode. Each is planned while its own time is ahead, even after the alarm has rung.
    private func followUpNotifications(
        now: Date,
        mode: AppMode,
        preferences: NotificationPreferenceSnapshot,
        mornings: [MorningFollowUp],
        backupAlarmsAuthorized: Bool
    ) -> [PlannedNotification] {
        let horizonEnd = calendar.date(byAdding: .day, value: Self.horizonDays, to: calendar.startOfDay(for: now)) ?? now
        let settings = BriefingSettings(
            enabled: preferences.briefingEnabled,
            alarmEnabled: preferences.briefingAlarmEnabled,
            wakeCheckEnabled: preferences.wakeCheckEnabled,
            wakeCheckDelayMinutes: preferences.wakeCheckDelayMinutes
        )
        let backups = backupAlarmsAuthorized ? settings.backupAlarmTimes(for: mornings, mode: mode) : []
        let backupGap = TimeInterval(Self.backupAlarmGapMinutes * 60)
        func inRange(_ fire: Date) -> Bool { fire > now && fire < horizonEnd }

        return mornings.flatMap { morning -> [PlannedNotification] in
            var items: [PlannedNotification] = []
            let wakeCheck = settings.wakeCheck(for: morning, mode: mode)
            if let fire = wakeCheck, inRange(fire) {
                let backup = fire.addingTimeInterval(backupGap)
                items.append(PlannedNotification(
                    identifier: identifier(kind: "wake", key: "check", day: morning.day),
                    kind: .wakeCheck,
                    title: "Are you up?",
                    body: backups.contains(backup)
                        ? "Tap I'm up, or the backup alarm rings at \(timeText(backup))."
                        : "Tap I'm up when you're out of bed.",
                    reason: "A check after your wake alarm.",
                    fireAt: fire,
                    relatedRecordIDs: [],
                    actions: NotificationActionID.forKind(.wakeCheck),
                    threadIdentifier: "briefing",
                    categoryID: .forKind(.wakeCheck)
                ))
            }
            if preferences.sleepQuestionEnabled, !morning.bedLogged {
                let fire: Date
                if let answered = morning.wakeAnsweredAt {
                    fire = answered.addingTimeInterval(60)
                } else if let wakeCheck {
                    fire = wakeCheck.addingTimeInterval(TimeInterval(Self.sleepQuestionGapMinutes * 60))
                } else {
                    fire = morning.alarmAt.addingTimeInterval(TimeInterval(Self.sleepQuestionGapMinutes * 60))
                }
                if inRange(fire) {
                    items.append(PlannedNotification(
                        identifier: identifier(kind: "sleep", key: "question", day: morning.day),
                        kind: .sleepCheck,
                        title: "When did you get to sleep?",
                        body: "I'll fix last night's log.",
                        reason: "Last night has no bedtime yet.",
                        fireAt: fire,
                        relatedRecordIDs: [],
                        actions: NotificationActionID.forKind(.sleepCheck),
                        threadIdentifier: "briefing",
                        categoryID: .forKind(.sleepCheck)
                    ))
                }
            }
            return items
        }
    }

    /// In the user's locale, so a 24-hour phone reads "07:15".
    private func timeText(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone))
    }

    // MARK: - Timeline blocks

    private func blockNotifications(now: Date, blocks: [TimelineBlockReminder]) -> [PlannedNotification] {
        let horizonEnd = calendar.date(byAdding: .day, value: Self.horizonDays, to: calendar.startOfDay(for: now)) ?? now
        return blocks
            .filter { $0.role == .busy && !$0.isDone && $0.startAt < horizonEnd }
            .compactMap { block in
                let fire = leadTime(before: block.startAt)
                guard fire > now else { return nil }
                return PlannedNotification(
                    identifier: identifier(kind: "block", key: block.id.uuidString, day: block.startAt),
                    kind: .timeBlock,
                    title: block.title,
                    body: "Starts in \(Self.blockLeadMinutes) minutes.",
                    reason: "\(block.title) is next in your timeline.",
                    fireAt: fire,
                    relatedRecordIDs: [block.id],
                    actions: NotificationActionID.forKind(.timeBlock),
                    threadIdentifier: "timeline",
                    categoryID: .forKind(.timeBlock)
                )
            }
    }

    /// The one follow-up of a gym or block reminder: nothing for a response, a block that has ended
    /// by then, or a time outside the next day. It is never itself followed up.
    private func followUp(
        of original: PlannedNotification,
        now: Date,
        blocks: [TimelineBlockReminder],
        answered: Set<String>
    ) -> PlannedNotification? {
        let id = original.identifier + Self.followUpSuffix
        let fire = original.fireAt.addingTimeInterval(TimeInterval(Self.followUpGapMinutes * 60))
        guard fire > now,
              fire <= now.addingTimeInterval(TimeInterval(Self.followUpHorizonHours * 3600)),
              !answered.contains(original.identifier), !answered.contains(id)
        else { return nil }
        if let blockID = original.relatedRecordIDs.first,
           let block = blocks.first(where: { $0.id == blockID }), fire >= block.endAt || block.isRoutine {
            return nil
        }
        var again = original
        again.identifier = id
        again.title = "Still on for \(original.title)?"
        again.reason = "You didn't respond to the first reminder."
        again.fireAt = fire
        return again
    }

    private func leadTime(before start: Date) -> Date {
        start.addingTimeInterval(TimeInterval(-Self.blockLeadMinutes * 60))
    }

    // MARK: - Bedtime

    private func bedtimeNotifications(
        now: Date,
        lateNight: Bool,
        preferences: NotificationPreferenceSnapshot,
        answeredDays: Set<Date>
    ) -> [PlannedNotification] {
        let answered = Set(answeredDays.map { calendar.startOfDay(for: $0) })
        return horizon(from: now, days: Self.horizonDays).compactMap { day in
            // Bedtime is the wind-down cue and may sit at the quiet-hours boundary.
            let fire = dateOnDay(day, hour: preferences.bedtimeHour, minute: preferences.bedtimeMinute)
            guard fire > now else { return nil }
            // Already in bed that night (PLAN-010).
            guard !answered.contains(calendar.startOfDay(for: fire)) else { return nil }
            // Late-night mode lasts for today only, so later nights get the normal cue.
            let lighter = lateNight && calendar.isDate(day, inSameDayAs: now)
            return PlannedNotification(
                identifier: identifier(kind: "bedtime", key: "night", day: day),
                kind: .bedtime,
                title: "Time to wind down",
                body: lighter
                    ? "Get to bed as soon as you can."
                    : "Bed at \(timeText(fire)).",
                reason: lighter
                    ? "Late-night mode is on, so this is a lighter wind-down cue."
                    : "This is the evening wind-down reminder.",
                fireAt: fire,
                relatedRecordIDs: [],
                actions: NotificationActionID.forKind(.bedtime),
                threadIdentifier: "bedtime",
                categoryID: .forKind(.bedtime)
            )
        }
    }

    // MARK: - Tasks

    /// One reminder per task: the next morning if it is due or overdue, otherwise the morning of its
    /// due day when that falls inside the horizon. Tasks firing on the same morning may be batched.
    private func taskNotifications(
        now: Date,
        mode: AppMode,
        preferences: NotificationPreferenceSnapshot,
        tasks: [TaskReminder]
    ) -> [PlannedNotification] {
        let horizonEnd = calendar.date(byAdding: .day, value: Self.horizonDays, to: calendar.startOfDay(for: now)) ?? now
        let scheduled: [(task: TaskReminder, fire: Date)] = tasks.compactMap { task in
            guard task.activeInModes.contains(mode),
                  !(task.pausesDuringAway && mode == .away),
                  let fire = nextTaskFireDate(for: task, now: now, preferences: preferences),
                  fire < horizonEnd
            else { return nil }
            return (task, fire)
        }
        let byDay = Dictionary(grouping: scheduled) { calendar.startOfDay(for: $0.fire) }

        return byDay.keys.sorted().flatMap { day -> [PlannedNotification] in
            let group = byDay[day] ?? []
            if preferences.batchLowPriority, group.count > 1 {
                return [batchedTasks(group.map(\.task), fire: group.map(\.fire).min() ?? day)]
            }
            return group.map { task, fire in
                let overdue = task.isOverdue
                return PlannedNotification(
                    identifier: identifier(kind: "task", key: task.reminderKey, day: fire),
                    kind: .periodicTask,
                    title: overdue ? "Task overdue" : "Task due",
                    body: overdue ? "\(task.title) is overdue." : "\(task.title) is due today.",
                    reason: overdue
                        ? "\(task.title) passed its due day, so this is the morning reminder."
                        : "\(task.title) is due today.",
                    fireAt: fire,
                    relatedRecordIDs: [task.id],
                    actions: [.done, .snooze, .view],
                    threadIdentifier: "tasks",
                    categoryID: .actionable
                )
            }
        }
    }

    private func batchedTasks(_ tasks: [TaskReminder], fire: Date) -> PlannedNotification {
        let overdueCount = tasks.filter(\.isOverdue).count
        let names = tasks.prefix(2).map(\.title)
        let remainder = tasks.count - names.count
        var list = names.joined(separator: " and ")
        if remainder > 0 { list += ", plus \(remainder) more" }
        let overdue = overdueCount > 0
        return PlannedNotification(
            identifier: identifier(kind: "task", key: "batch", day: fire),
            kind: .periodicTaskBatch,
            title: overdue ? "House tasks overdue" : "House tasks",
            body: overdue
                ? "\(tasks.count) house tasks need attention, including \(names[0])."
                : "\(tasks.count) tasks are due today, including \(names[0]).",
            reason: "Grouped so this morning stays quiet. \(list).",
            fireAt: fire,
            relatedRecordIDs: tasks.map(\.id),
            actions: [.snooze, .view],
            threadIdentifier: "tasks",
            categoryID: .viewable
        )
    }

    func nextTaskFireDate(
        for task: TaskReminder,
        now: Date,
        preferences: NotificationPreferenceSnapshot
    ) -> Date? {
        let preferred = dateOnDay(task.nextDueDate ?? now, hour: preferences.periodicTaskHour, minute: preferences.periodicTaskMinute)
        let todayPreferred = dateOnDay(now, hour: preferences.periodicTaskHour, minute: preferences.periodicTaskMinute)
        let candidate: Date
        if task.isDueTodayOrOverdue {
            candidate = now < todayPreferred ? todayPreferred : calendar.date(byAdding: .day, value: 1, to: todayPreferred) ?? todayPreferred
        } else if preferred > now {
            candidate = preferred
        } else {
            candidate = calendar.date(byAdding: .day, value: 1, to: todayPreferred) ?? todayPreferred
        }
        return delayOutOfQuietHours(candidate, preferences: preferences, allowingBedtime: false)
    }

    // MARK: - Movement

    /// Movement breaks on weekdays, skipped while any planned block is underway (D8).
    private func movementNotifications(
        now: Date,
        preferences: NotificationPreferenceSnapshot,
        blocks: [TimelineBlockReminder]
    ) -> [PlannedNotification] {
        let occupied = blocks.filter(\.isOccupied)
        let weekdays: Set<Int> = [2, 3, 4, 5, 6]
        let times = movementTimes(preferences: preferences)
        return horizon(from: now, days: Self.movementHorizonDays).flatMap { day -> [PlannedNotification] in
            guard weekdays.contains(calendar.component(.weekday, from: day)) else { return [] }
            return times.compactMap { time in
                let fire = delayOutOfQuietHours(
                    dateOnDay(day, hour: time.hour, minute: time.minute),
                    preferences: preferences,
                    allowingBedtime: false
                )
                guard fire > now, !occupied.contains(where: { $0.contains(fire) }) else { return nil }
                let hhmm = String(format: "%02d%02d", time.hour, time.minute)
                return PlannedNotification(
                    identifier: identifier(kind: "movement", key: hhmm, day: day),
                    kind: .movement,
                    title: "Stand up for a minute",
                    body: "Stretch, walk, get some water.",
                    reason: "A short break between work blocks.",
                    fireAt: fire,
                    relatedRecordIDs: [],
                    actions: [.snooze, .view],
                    threadIdentifier: "movement",
                    categoryID: .viewable
                )
            }
        }
    }

    private func movementTimes(preferences: NotificationPreferenceSnapshot) -> [(hour: Int, minute: Int)] {
        let start = preferences.movementStartHour * 60 + preferences.movementStartMinute
        let end = preferences.movementEndHour * 60 + preferences.movementEndMinute
        guard end > start else {
            return [(preferences.movementStartHour, preferences.movementStartMinute)]
        }
        if preferences.batchLowPriority {
            let mid = start + (end - start) / 2
            return [start, mid, end].map { ($0 / 60, $0 % 60) }
        }
        return stride(from: start, through: end, by: 60).map { ($0 / 60, $0 % 60) }
    }

    // MARK: - Walks (PLAN-016)

    /// Two nudges a day, after lunch and in the evening, in free time only. A day whose walk is
    /// done or skipped gets none. Later (a `.snoozed` row, read into `laters` by the original's
    /// identifier) brings that nudge back once, 30 minutes after the tap, under the same rules.
    /// With today's steps known, today gets no nudge at or over the target, and the evening one
    /// says how many steps are left. Other days don't have steps yet.
    private func walkNotifications(
        now: Date,
        preferences: NotificationPreferenceSnapshot,
        blocks: [TimelineBlockReminder],
        answeredDays: Set<Date>,
        laters: [String: Date],
        fired: Set<String>,
        stepsToday: Int?
    ) -> [PlannedNotification] {
        let today = calendar.startOfDay(for: now)
        let answered = Set(answeredDays.map { calendar.startOfDay(for: $0) })
        let occupied = blocks.filter(\.isOccupied)
        let target = preferences.walkStepTarget.formatted(.number.locale(calendar.locale ?? .current))
        let nudges = [
            (hour: preferences.walkFirstHour, minute: preferences.walkFirstMinute, title: "Time for a walk",
             body: "A 20-minute walk now covers a good part of today's \(target) steps."),
            (hour: preferences.walkSecondHour, minute: preferences.walkSecondMinute, title: "Evening walk",
             body: "A 30-minute walk before wind-down gets you most of the way to \(target) steps.")
        ]
        func free(_ wanted: Date, day: Date) -> Date? {
            walkTime(wanted, day: day, preferences: preferences, occupied: occupied).flatMap { $0 > now ? $0 : nil }
        }
        var planned: [PlannedNotification] = []
        for day in horizon(from: now, days: Self.horizonDays) where !answered.contains(day) {
            let steps = day == today ? stepsToday : nil
            if let steps, steps >= preferences.walkStepTarget { continue }
            for (index, nudge) in nudges.enumerated() {
                // Keyed by slot, not time: a changed walk time can't re-fire today, equal times can't collide.
                let id = identifier(kind: "walk", key: index == 0 ? "first" : "second", day: day)
                var title = nudge.title
                var body = nudge.body
                if index == 1, let steps {
                    let left = Self.walkStepsLeft(steps: steps, target: preferences.walkStepTarget)
                    title = "About \(left.steps.formatted(.number.locale(calendar.locale ?? .current))) steps to go"
                    body = "A \(left.minutes)-minute walk does it."
                }
                let item = PlannedNotification(
                    identifier: id,
                    kind: .walk,
                    title: title,
                    body: body,
                    reason: "Your daily walk, in free time.",
                    fireAt: day,
                    relatedRecordIDs: [],
                    actions: NotificationActionID.forKind(.walk),
                    threadIdentifier: "walk",
                    categoryID: .forKind(.walk)
                )
                // A nudge that already reached its time (`fired`) or got a Later has had its turn:
                // a block added over its set time afterwards must not make it fire again. One moved
                // past a block and still waiting stays planned.
                if !fired.contains(id), laters[id] == nil,
                   let fire = free(dateOnDay(day, hour: nudge.hour, minute: nudge.minute), day: day) {
                    var first = item
                    first.fireAt = fire
                    planned.append(first)
                }
                if let tapped = laters[id],
                   let fire = free(tapped.addingTimeInterval(TimeInterval(Self.walkLaterMinutes * 60)), day: day) {
                    var again = item
                    again.identifier = id + Self.walkLaterSuffix
                    again.reason = "You asked to be reminded later."
                    again.fireAt = fire
                    again.actions = [.done, .skipToday]
                    again.categoryID = .walkAgain
                    planned.append(again)
                }
            }
        }
        return planned
    }

    /// Steps under `target`, rounded up to the nearest 100, and the minutes of walking that covers
    /// them: 100 steps a minute, rounded up to the nearest 5, at least 10.
    static func walkStepsLeft(steps: Int, target: Int) -> (steps: Int, minutes: Int) {
        let left = (max(0, target - steps) + 99) / 100 * 100
        return (left, max(10, (left / 100 + 4) / 5 * 5))
    }

    /// `wanted`, or the end of the busy block it falls in (and of any block that follows on).
    /// Nil when that is more than 90 minutes late, in quiet hours, or at or after the wind-down
    /// of the nudge's `day`.
    private func walkTime(
        _ wanted: Date,
        day: Date,
        preferences: NotificationPreferenceSnapshot,
        occupied: [TimelineBlockReminder]
    ) -> Date? {
        var fire = wanted
        while let block = occupied.first(where: { $0.contains(fire) }) {
            fire = block.endAt
        }
        guard fire.timeIntervalSince(wanted) <= TimeInterval(Self.walkMaxShiftMinutes * 60),
              !isInQuietHours(fire, preferences: preferences)
        else { return nil }
        // The bedtime fields hold the wind-down start (the scheduler sets them from the sleep plan),
        // or bedtime when there is none (then `walkWindDownLeadMinutes` comes off). Built on the
        // nudge's own day, so a Later after midnight is still past that night's wind-down.
        // shortcut: a wind-down before noon is read as after midnight; fine for real sleep plans.
        var windDown = dateOnDay(calendar.startOfDay(for: day), hour: preferences.bedtimeHour, minute: preferences.bedtimeMinute)
        if preferences.bedtimeHour < 12 {
            windDown = calendar.date(byAdding: .day, value: 1, to: windDown) ?? windDown
        }
        windDown.addTimeInterval(TimeInterval(-preferences.walkWindDownLeadMinutes * 60))
        return fire < windDown ? fire : nil
    }

    // MARK: - Quiet hours

    func isInQuietHours(_ date: Date, preferences: NotificationPreferenceSnapshot) -> Bool {
        guard preferences.quietHoursEnabled else { return false }
        let minutes = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        let start = preferences.quietHoursStartHour * 60 + preferences.quietHoursStartMinute
        let end = preferences.quietHoursEndHour * 60 + preferences.quietHoursEndMinute
        if start == end { return false }
        if start < end {
            return minutes >= start && minutes < end
        }
        return minutes >= start || minutes < end
    }

    func delayOutOfQuietHours(
        _ date: Date,
        preferences: NotificationPreferenceSnapshot,
        allowingBedtime: Bool
    ) -> Date {
        if allowingBedtime || !isInQuietHours(date, preferences: preferences) {
            return date
        }
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = preferences.quietHoursEndHour
        components.minute = preferences.quietHoursEndMinute
        components.second = 0
        let endToday = calendar.date(from: components) ?? date
        if endToday > date { return endToday }
        return calendar.date(byAdding: .day, value: 1, to: endToday) ?? date
    }

    // MARK: - Caps and dates

    /// Keeps the soonest reminders, dropping movement breaks and walk nudges (the low-priority
    /// kinds) before anything else.
    private func cap(_ planned: [PlannedNotification], limit: Int) -> [PlannedNotification] {
        let lowPriority: Set<NotificationKind> = [.movement, .walk]
        let ranked = planned.sorted { lhs, rhs in
            let lhsMovement = lowPriority.contains(lhs.kind)
            let rhsMovement = lowPriority.contains(rhs.kind)
            if lhsMovement != rhsMovement { return !lhsMovement }
            if lhs.fireAt != rhs.fireAt { return lhs.fireAt < rhs.fireAt }
            return lhs.identifier < rhs.identifier
        }
        return Array(ranked.prefix(max(1, limit)))
    }

    private func matches(_ pending: ScheduledNotification, _ planned: ScheduledNotification) -> Bool {
        guard let pendingFire = pending.fireAt, let plannedFire = planned.fireAt else { return false }
        return minuteStamp(pendingFire) == minuteStamp(plannedFire)
            && pending.title == planned.title
            && pending.body == planned.body
            && pending.threadIdentifier == planned.threadIdentifier
            && pending.payload == planned.payload
    }

    private func minuteStamp(_ date: Date) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    /// Start of each day from today, for `days` days.
    private func horizon(from now: Date, days: Int) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// The morning a wake-check or sleep-question request is about: the day stamp its identifier
    /// ends with, so a wake check that fires after midnight still belongs to its morning. Without a
    /// stamp (a snooze of something else), the day of `fallback`.
    func morning(ofIdentifier identifier: String, fallback: Date) -> Date {
        let stamp = identifier.suffix(8)
        if stamp.count == 8, stamp.allSatisfy(\.isASCII), let value = Int(stamp),
           let day = calendar.date(from: DateComponents(year: value / 10000, month: value / 100 % 100, day: value % 100)) {
            return calendar.startOfDay(for: day)
        }
        return calendar.startOfDay(for: fallback)
    }

    private func dayStamp(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func dateOnDay(_ day: Date, hour: Int, minute: Int) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }
}

private extension NotificationPreferenceSnapshot {
    var anyEnabled: Bool {
        gymEnabled || movementEnabled || bedtimeEnabled || periodicTasksEnabled || briefingEnabled || walkEnabled
    }
}
