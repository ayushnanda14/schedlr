import Foundation

/// The morning briefing settings as plain values (PLAN-007; stored in `NotificationPreferences`, V4).
struct BriefingSettings: Equatable, Sendable {
    static let maxOffsetMinutes = 60

    var enabled: Bool = true
    /// Minutes after wake, clamped to 0…60 (P5-C).
    var offsetMinutes: Int = 0
    var alarmEnabled: Bool = true
    var alarmCardAnswered: Bool = false
    /// PLAN-012: "Are you up?" after the alarm, and the backup alarm behind it.
    var wakeCheckEnabled: Bool = true
    var wakeCheckDelayMinutes: Int = 10

    static let `default` = BriefingSettings()

    var clampedOffset: Int { min(max(offsetMinutes, 0), Self.maxOffsetMinutes) }

    /// When the morning's wake check asks, or nil when there is none: it needs the briefing and
    /// the wake alarm on, not Away mode, and "I'm up" not yet tapped. Alarm permission isn't
    /// needed. Delay D (clamped) plus 10 minutes for each "10 more minutes".
    func wakeCheck(for morning: MorningFollowUp, mode: AppMode) -> Date? {
        guard enabled, alarmEnabled, wakeCheckEnabled, mode != .away, morning.wakeAnsweredAt == nil else { return nil }
        let delay = min(max(wakeCheckDelayMinutes, NotificationPlanner.wakeCheckDelayRange.lowerBound), NotificationPlanner.wakeCheckDelayRange.upperBound)
        let more = min(max(morning.moreTimes, 0), NotificationPlanner.maxMoreTimes) * NotificationPlanner.moreTimeMinutes
        return morning.alarmAt.addingTimeInterval(TimeInterval((delay + more) * 60))
    }

    /// The backup alarm times: just after the wake check, for the first mornings that have one.
    /// Not filtered by time; the caller keeps the future ones.
    func backupAlarmTimes(for mornings: [MorningFollowUp], mode: AppMode) -> [Date] {
        mornings.sorted { $0.alarmAt < $1.alarmAt }
            .compactMap { wakeCheck(for: $0, mode: mode) }
            .prefix(NotificationPlanner.backupAlarmMornings)
            .map { $0.addingTimeInterval(TimeInterval(NotificationPlanner.backupAlarmGapMinutes * 60)) }
    }
}

/// One morning's briefing time.
struct BriefingSlot: Equatable, Sendable {
    /// Start of the morning's day.
    var day: Date
    var fireAt: Date
    /// Late work the night before moved the wake time.
    var wakeMoved: Bool
}

/// Decides when each morning's briefing comes and which alarms should exist (PLAN-007 P5-B,
/// P5-C, P5-F). Pure: the caller supplies the nights, the mode and the alarm permission.
struct BriefingAlarmPlanner {
    /// Mornings ahead that get a briefing notification and an alarm, as for other reminders.
    static let horizonDays = NotificationPlanner.horizonDays

    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    /// The mornings to plan: today and the next days, each with the evening before it. The caller
    /// turns each evening into that night's sleep window (late work included).
    func mornings(from now: Date) -> [(morning: Date, evening: Date)] {
        let today = calendar.startOfDay(for: now)
        return (0..<Self.horizonDays).compactMap { offset in
            guard let morning = calendar.date(byAdding: .day, value: offset, to: today),
                  let evening = calendar.date(byAdding: .day, value: -1, to: morning) else { return nil }
            return (morning, evening)
        }
    }

    /// The briefing follows wake, which late work moves later and never earlier, plus the offset.
    /// Only future times count.
    func slots(now: Date, nights: [(morning: Date, night: SleepWindow)], settings: BriefingSettings) -> [BriefingSlot] {
        allSlots(nights: nights, settings: settings).filter { $0.fireAt > now }
    }

    /// Every morning's slot, including ones whose time has passed: the follow-ups of a morning
    /// outlive its alarm (PLAN-012).
    func allSlots(nights: [(morning: Date, night: SleepWindow)], settings: BriefingSettings) -> [BriefingSlot] {
        guard settings.enabled else { return [] }
        let offset = TimeInterval(settings.clampedOffset * 60)
        return nights
            .map { BriefingSlot(day: calendar.startOfDay(for: $0.morning), fireAt: $0.night.wake.addingTimeInterval(offset), wakeMoved: $0.night.wakeMoved) }
            .sorted { $0.fireAt < $1.fireAt }
    }

    /// Alarm times: one per briefing, only with the alarm on, permission given, and not in Away
    /// mode (P5-F: the notification still comes, the alarm doesn't). Plus a backup alarm for the
    /// first mornings with a wake check (PLAN-012), while it is still ahead.
    func alarmTimes(
        slots: [BriefingSlot],
        settings: BriefingSettings,
        mode: AppMode,
        authorization: AlarmAuthorization,
        mornings: [MorningFollowUp] = [],
        now: Date = .distantPast
    ) -> [Date] {
        guard settings.enabled, settings.alarmEnabled, mode != .away, authorization == .authorized else { return [] }
        return slots.map(\.fireAt) + settings.backupAlarmTimes(for: mornings, mode: mode).filter { $0 > now }
    }

    /// What to change so the scheduled alarms match `planned`: alarms at a planned minute are
    /// kept, the rest are cancelled, and missing times are added.
    func reconcile(scheduled: [UUID: Date], planned: [Date]) -> (cancel: [UUID], add: [Date]) {
        var unmatched = planned.map(minute)
        var cancel: [UUID] = []
        for (id, date) in scheduled.sorted(by: { $0.value < $1.value }) {
            if let index = unmatched.firstIndex(of: minute(date)) {
                unmatched.remove(at: index)
            } else {
                cancel.append(id)
            }
        }
        let add = planned.filter { date in unmatched.contains(minute(date)) }
        return (cancel, add)
    }

    private func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }
}
