import Foundation

/// What one status action changed, so it can be undone exactly (PLAN-005 step 5).
struct StatusChange: Equatable, Sendable {
    /// The status this action started.
    var startedID: UUID?
    /// The status this action ended (the previous one, or the current one on End).
    var endedID: UUID?
    /// The status whose estimate this action changed, and the estimate before it.
    var extendedID: UUID?
    var previousExpectedEndAt: Date?
    /// A completion this action logged (Exercising against an exercise block).
    var completionEventID: UUID?

    var isEmpty: Bool {
        startedID == nil && endedID == nil && extendedID == nil && completionEventID == nil
    }
}

/// "Not sure" is an hour; the status is checked in on when it runs out (P3-C).
enum StatusEstimate {
    static let notSureMinutes = 60
}

extension LocalSwiftDataStore {
    /// The open status, if any: started, not ended, not deleted.
    func currentStatus() -> StatusEvent? {
        activeStatuses()
            .filter { $0.endedAt == nil && $0.startedAt <= clock.now }
            .max { $0.startedAt < $1.startedAt }
    }

    func fetchStatuses(overlapping interval: DateInterval) -> [StatusEvent] {
        activeStatuses()
            .filter { status in
                let end = status.endedAt ?? .distantFuture
                return status.startedAt < interval.end && end > interval.start
            }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// True when the open status occupies time and its estimate has run out: Now asks whether
    /// it is still going. This is how "Not sure" is re-asked after its hour.
    func currentStatusNeedsCheckIn() -> Bool {
        guard let status = currentStatus(), status.kind.occupiesTime, let end = status.expectedEndAt else {
            return false
        }
        return end <= clock.now
    }

    /// Starts a status now and ends any open one.
    ///
    /// - Parameters:
    ///   - expectedMinutes: the "until about?" answer; `nil` means not sure (one hour). Ignored
    ///     for statuses that don't occupy time.
    ///   - item: the timeline item it was reported against, if any. Exercising against an
    ///     exercise block marks that block done.
    @discardableResult
    func startStatus(
        _ kind: StatusKind,
        customTitle: String = "",
        expectedMinutes: Int?,
        item: TodayTimelineItem? = nil
    ) -> StatusChange {
        let now = clock.now
        var change = StatusChange()
        if let open = currentStatus() {
            open.endedAt = now
            open.updatedAt = now
            open.syncStatusRaw = SyncStatus.notSynced.rawValue
            change.endedID = open.id
        }
        let minutes = kind.occupiesTime ? (expectedMinutes ?? StatusEstimate.notSureMinutes) : nil
        let status = StatusEvent(
            kind: kind,
            customTitle: kind == .custom ? customTitle.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            startedAt: now,
            expectedEndAt: minutes.map { now.addingTimeInterval(TimeInterval($0 * 60)) },
            timeBlockID: item?.timeBlockID
        )
        context.insert(status)
        change.startedID = status.id

        if kind == .exercising, let item, isExerciseBlock(item) {
            if case .completed = logActivityCompletion(item: item) {
                change.completionEventID = latestActivityEvent(kind: .completed, matching: item)?.id
            }
        }
        save()
        NotificationScheduler.refreshSoon(context: context)
        return change
    }

    /// Ends the open status now.
    @discardableResult
    func endCurrentStatus() -> StatusChange {
        guard let open = currentStatus() else { return StatusChange() }
        open.endedAt = clock.now
        open.updatedAt = clock.now
        open.syncStatusRaw = SyncStatus.notSynced.rawValue
        save()
        NotificationScheduler.refreshSoon(context: context)
        return StatusChange(endedID: open.id)
    }

    /// "Still going": moves the open status's estimate to `minutes` from now (or from its
    /// current estimate, if that is still ahead).
    @discardableResult
    func extendCurrentStatus(byMinutes minutes: Int) -> StatusChange {
        guard let open = currentStatus(), open.kind.occupiesTime else { return StatusChange() }
        let previous = open.expectedEndAt
        let base = max(previous ?? clock.now, clock.now)
        open.expectedEndAt = base.addingTimeInterval(TimeInterval(minutes * 60))
        open.updatedAt = clock.now
        open.syncStatusRaw = SyncStatus.notSynced.rawValue
        save()
        NotificationScheduler.refreshSoon(context: context)
        return StatusChange(extendedID: open.id, previousExpectedEndAt: previous)
    }

    func undoStatusChange(_ change: StatusChange, defaults: UserDefaults = .standard) {
        let statuses = fetch(StatusEvent.self)
        if let id = change.startedID, let started = statuses.first(where: { $0.id == id }) {
            started.isDeleted = true
            started.syncStatusRaw = SyncStatus.pendingDelete.rawValue
            started.updatedAt = clock.now
        }
        if let id = change.endedID, let ended = statuses.first(where: { $0.id == id }) {
            ended.endedAt = nil
            // Reopened on purpose: not ended again at wind-down (TD-018).
            recordKept(id, defaults: defaults)
            ended.updatedAt = clock.now
            ended.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
        if let id = change.extendedID, let extended = statuses.first(where: { $0.id == id }) {
            extended.expectedEndAt = change.previousExpectedEndAt
            extended.updatedAt = clock.now
            extended.syncStatusRaw = SyncStatus.notSynced.rawValue
        }
        save()
        if let eventID = change.completionEventID {
            undoActivityEvent(id: eventID)
        } else {
            NotificationScheduler.refreshSoon(context: context)
        }
    }

    /// TD-018: ends the open status at the later of its estimate and the usual wind-down, once that
    /// has passed, and leaves it for Today to offer Undo. A status you've reopened with Undo is left
    /// alone (the "Still going?" check-in still applies). Doesn't refresh reminders: callers do.
    @discardableResult
    func endForgottenStatusIfNeeded(defaults: UserDefaults = .standard) -> StatusEvent? {
        guard let open = currentStatus() else { return nil }
        if open.kind == .asleep {
            endSleepAtWakeIfNeeded(open)
            return nil
        }
        guard !Self.keptStatusIDs(defaults).contains(open.id.uuidString) else { return nil }
        let windDown = usualNight(containing: open.startedAt).windDownStart
        guard let end = ForgottenStatus.endAt(
            startedAt: open.startedAt,
            expectedEndAt: open.expectedEndAt,
            occupiesTime: open.kind.occupiesTime,
            usualWindDownStart: windDown,
            now: clock.now
        ) else { return nil }
        open.endedAt = end
        open.updatedAt = clock.now
        open.syncStatusRaw = SyncStatus.notSynced.rawValue
        guard context.saveLogged("endForgottenStatus") else { return nil }
        defaults.set(open.id.uuidString, forKey: Self.autoEndedPendingKey)
        return open
    }

    /// The status ended on its own that Today hasn't shown yet; clears it once read.
    func takeAutoEndedStatusNotice(defaults: UserDefaults = .standard) -> StatusEvent? {
        guard let raw = defaults.string(forKey: Self.autoEndedPendingKey) else { return nil }
        defaults.removeObject(forKey: Self.autoEndedPendingKey)
        guard let id = UUID(uuidString: raw) else { return nil }
        return activeStatuses().first { $0.id == id && $0.endedAt != nil }
    }

    /// Undo of an automatic end: reopens the status and leaves it open from now on.
    func keepAutoEndedStatus(id: UUID, defaults: UserDefaults = .standard) {
        guard let status = activeStatuses().first(where: { $0.id == id }) else { return }
        status.endedAt = nil
        status.updatedAt = clock.now
        status.syncStatusRaw = SyncStatus.notSynced.rawValue
        recordKept(id, defaults: defaults)
        save()
        NotificationScheduler.refreshSoon(context: context)
    }

    /// The usual (unshifted) night a time belongs to: before this morning's usual wake, that's
    /// last night, so a status started at 00:30 counts toward the evening before.
    func usualNight(containing date: Date) -> SleepWindow {
        sleepPlan().night(of: usualNightDay(containing: date), calendar: clock.calendar)
    }

    /// The start of the day whose evening that night begins on.
    func usualNightDay(containing date: Date) -> Date {
        let calendar = clock.calendar
        let previousDay = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        let lastNight = sleepPlan().night(of: previousDay, calendar: calendar)
        return calendar.startOfDay(for: date < lastNight.wake ? previousDay : date)
    }

    /// After midnight but before the usual wake, or after a night up (P19-A): going to bed now
    /// counts toward the night that began yesterday, so that is "tonight".
    func isAfterMidnightOfTonight(at date: Date) -> Bool {
        bedNightDay(at: date) < clock.calendar.startOfDay(for: date)
    }

    // MARK: Going to bed after a night up (PLAN-019 P19-A)

    /// The previous day, when `date` is after its morning's usual wake and before 12:00: a
    /// bedtime then may still be last night's. Nil otherwise.
    func lateMorningNightDay(_ date: Date) -> Date? {
        let calendar = clock.calendar
        let day = calendar.startOfDay(for: date)
        guard usualNightDay(containing: date) == day,
              let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day), date < noon else { return nil }
        return calendar.date(byAdding: .day, value: -1, to: day)
    }

    /// The one rule for which night a bedtime counts toward: its usual night, except that one
    /// after the usual wake and before noon is last night's when last night has no other bedtime.
    /// `usualNights` are the usual nights of the bedtimes already logged.
    private func bedNightDay(startedAt start: Date, usualNights: Set<Date>) -> Date {
        guard let lastNight = lateMorningNightDay(start), !usualNights.contains(lastNight) else {
            return usualNightDay(containing: start)
        }
        return lastNight
    }

    /// The night going to bed at `date` would count toward.
    func bedNightDay(at date: Date) -> Date {
        let calendar = clock.calendar
        let since = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: date)) ?? date
        return bedNightDay(startedAt: date, usualNights: Set(bedtimes(since: since).map { usualNightDay(containing: $0.startedAt) }))
    }

    /// Going to bed at `date` counts toward last night: after a night up, before noon, with last
    /// night not logged.
    func countsAsLastNight(_ date: Date) -> Bool {
        bedNightDay(at: date) < usualNightDay(containing: date)
    }

    /// Bedtimes from `start` on, earliest first, each with the night it counts toward.
    func bedNights(since start: Date) -> [(status: StatusEvent, night: Date)] {
        // A day earlier too: last night's own bedtime decides where a late one goes.
        let earlier = start == .distantPast ? start : clock.calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let all = bedtimes(since: earlier)
        let usualNights = Set(all.map { usualNightDay(containing: $0.startedAt) })
        return all.filter { $0.startedAt >= start }.map { ($0, bedNightDay(startedAt: $0.startedAt, usualNights: usualNights)) }
    }

    /// shortcut: a sleep started after the usual wake and before noon ends 10 hours after it began
    /// if you don't end it; upgrade if real daytime sleeps run longer.
    static let daytimeSleepHours = 10

    /// While you're in bed after a night up, when that sleep ends on its own: reminders before it
    /// wait (P19-A). Nil otherwise.
    func daytimeSleepEnd() -> Date? {
        guard let open = currentStatus(), open.kind == .asleep, lateMorningNightDay(open.startedAt) != nil else { return nil }
        return open.startedAt.addingTimeInterval(TimeInterval(Self.daytimeSleepHours * 3600))
    }

    // MARK: Going to bed (PLAN-010)

    /// Logs going to bed now: ends any open status (Undo restores it) and stops tonight's
    /// bedtime cue. Does nothing if you're already in bed.
    @discardableResult
    func goToBed() -> StatusChange {
        if currentStatus()?.kind == .asleep { return StatusChange() }
        return startStatus(.asleep, expectedMinutes: nil)
    }

    /// Logs a bedtime for a night that is already over (a "when did you get to sleep?" answer),
    /// stored like going to bed: ended at that night's usual wake. Leaves the open status alone.
    /// Does nothing if that night already has a bedtime or `bedtime` is in the future.
    @discardableResult
    func logBedtime(at bedtime: Date) -> StatusChange {
        let night = bedNightDay(at: bedtime)
        let window = sleepPlan().night(of: night, calendar: clock.calendar)
        // After noon is a nap, not a night's sleep (P19-A): it lands before the night's window.
        guard bedtime <= clock.now, bedtime >= Self.earliestBedtime(usualBedtime: window.bedtime),
              !bedLoggedNights(since: night).contains(night) else { return StatusChange() }
        let wake = window.wake
        let status = StatusEvent(kind: .asleep, startedAt: bedtime, expectedEndAt: nil)
        // Always ended: at the usual wake, or now if you're answering before it (you're awake).
        status.endedAt = max(min(wake, clock.now), bedtime)
        context.insert(status)
        save()
        NotificationScheduler.refreshSoon(context: context)
        return StatusChange(startedID: status.id)
    }

    /// The bedtime a clock answer means for the night before `morning`: before noon is after
    /// midnight on the morning's own day, noon or later is the previous day.
    static func bedtimeDate(hour: Int, minute: Int, morning: Date, calendar: Calendar) -> Date? {
        let day = calendar.startOfDay(for: morning)
        guard let base = hour < 12 ? day : calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)
    }

    /// The bedtime a typed clock answer means for the night before `morning`, or nil if it can't be
    /// a bedtime of that night that has already happened. A time with no am/pm that lands after
    /// that morning's usual wake, or after now, means the evening before ("10:30" typed at 11:00).
    /// `twelveMayBeMidnight`: an unmarked "12:30" that isn't a valid noon bedtime is 00:30.
    func typedBedtime(hour: Int, minute: Int, morning: Date, now: Date, twelveMayBeMidnight: Bool = false) -> Date? {
        if let noon = resolvedBedtime(hour: hour, minute: minute, morning: morning, now: now) { return noon }
        return twelveMayBeMidnight && hour == 12 ? resolvedBedtime(hour: 0, minute: minute, morning: morning, now: now) : nil
    }

    private func resolvedBedtime(hour: Int, minute: Int, morning: Date, now: Date) -> Date? {
        let calendar = clock.calendar
        guard var bedtime = Self.bedtimeDate(hour: hour, minute: minute, morning: morning, calendar: calendar),
              let evening = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: morning)) else { return nil }
        let night = sleepPlan().night(of: evening, calendar: calendar)
        if bedtime > night.wake || bedtime > now {
            bedtime = bedtime.addingTimeInterval(-12 * 3600)
        }
        // shortcut: a typed time is accepted only until the usual wake, not after a night up as the
        // picker is (P19-A): an unmarked "7:30" is ambiguous. Upgrade with am/pm-aware reading.
        guard bedtime <= now, bedtime >= Self.earliestBedtime(usualBedtime: night.bedtime), bedtime <= night.wake else { return nil }
        return bedtime
    }

    /// shortcut: "within that night" starts 6 hours before the usual bedtime.
    static func earliestBedtime(usualBedtime: Date) -> Date {
        usualBedtime.addingTimeInterval(-6 * 3600)
    }

    /// Whether `date` is bedtime: from half an hour before the usual wind-down to the usual wake.
    /// A bedtime reminder acted on outside it (say, the next morning from Notification Center)
    /// doesn't log going to bed.
    func isBedtime(_ date: Date) -> Bool {
        let night = usualNight(containing: date)
        return date >= night.windDownStart.addingTimeInterval(-30 * 60) && date < night.wake || countsAsLastNight(date)
    }

    /// When you went to bed on the night `now` belongs to, if you've said so.
    func inBedSince(now: Date) -> Date? {
        let night = bedNightDay(at: now)
        return bedNights(since: night).first { $0.night == night }?.status.startedAt
    }

    /// The usual bedtime of the night that ends on `morning`'s day.
    func usualBedtime(before morning: Date) -> Date {
        let calendar = clock.calendar
        let evening = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: morning)) ?? morning
        return sleepPlan().night(of: evening, calendar: calendar).bedtime
    }

    /// Whether Today should ask "When did you get to sleep?": the question is on, and the night
    /// that ended this morning has no bedtime logged.
    func needsSleepAnswer(now: Date) -> Bool {
        let enabled = fetch(NotificationPreferences.self).first { !$0.isDeleted }?.sleepQuestionEnabled ?? true
        let calendar = clock.calendar
        guard enabled, let night = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return false }
        return !bedLoggedNights(since: night).contains(night)
    }

    /// The nights (start of their evening's day) you logged going to bed, from `start` on.
    func bedLoggedNights(since start: Date) -> Set<Date> {
        Set(bedNights(since: start).map(\.night))
    }

    /// The days whose bedtime cue (fired at the usual wind-down) is no longer needed, because
    /// you've already gone to bed that night.
    func bedtimeCueDaysAnswered(since start: Date) -> Set<Date> {
        Set(bedNights(since: start).map {
            clock.calendar.startOfDay(for: sleepPlan().night(of: $0.night, calendar: clock.calendar).windDownStart)
        })
    }

    /// Going-to-bed statuses that started from `start` on, earliest first.
    func bedtimes(since start: Date) -> [StatusEvent] {
        activeStatuses()
            .filter { $0.kind == .asleep && $0.startedAt >= start }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// Ends a night's sleep at its usual wake, and one started after a night up (P19-A) after
    /// `daytimeSleepHours` if that is earlier, once that has passed.
    private func endSleepAtWakeIfNeeded(_ status: StatusEvent) {
        let daytimeEnd = lateMorningNightDay(status.startedAt).map { _ in
            status.startedAt.addingTimeInterval(TimeInterval(Self.daytimeSleepHours * 3600))
        }
        let wake = min(daytimeEnd ?? .distantFuture, usualNight(containing: status.startedAt).wake)
        guard wake <= clock.now else { return }
        status.endedAt = max(wake, status.startedAt)
        status.updatedAt = clock.now
        status.syncStatusRaw = SyncStatus.notSynced.rawValue
        context.saveLogged("endSleepAtWake")
    }

    private func recordKept(_ id: UUID, defaults: UserDefaults) {
        let kept = (Self.keptStatusIDs(defaults).filter { $0 != id.uuidString } + [id.uuidString]).suffix(20)
        defaults.set(Array(kept), forKey: Self.keptStatusIDsKey)
    }

    static let autoEndedPendingKey = "anchor.status.autoEndedPending"
    static let keptStatusIDsKey = "anchor.status.autoEndKept"

    private static func keptStatusIDs(_ defaults: UserDefaults) -> [String] {
        defaults.stringArray(forKey: keptStatusIDsKey) ?? []
    }

    private func activeStatuses() -> [StatusEvent] {
        fetch(StatusEvent.self).filter { !$0.isDeleted && $0.syncStatusRaw != SyncStatus.pendingDelete.rawValue }
    }

    private func isExerciseBlock(_ item: TodayTimelineItem) -> Bool {
        guard let activityID = item.activityID else { return false }
        return activity(id: activityID)?.kind == .exercise
    }
}

extension StatusEvent {
    /// What the status is called on screen and in plans.
    var title: String {
        kind == .custom && !customTitle.isEmpty ? customTitle : kind.displayName
    }

    /// The time the status takes up for planning: from its start to its end, or to its estimate
    /// (at least until now) while it is open. `nil` for statuses that don't occupy time.
    func busyInterval(now: Date) -> DateInterval? {
        guard kind.occupiesTime else { return nil }
        let end = endedAt ?? max(expectedEndAt ?? now, now)
        guard end > startedAt else { return nil }
        return DateInterval(start: startedAt, end: end)
    }
}
